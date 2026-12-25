"""両 runtime で共通の marketplace 宣言を読む。"""
import json
from pathlib import Path
import re


RUNTIMES = ("codex", "claude")
CATEGORY_CONTRACT = ".agents/rules/plugin-categories.json"
MARKETPLACES = {
    "codex": ".agents/plugins/marketplace.json",
    "claude": ".claude-plugin/marketplace.json",
}


class ContractError(ValueError):
    pass


def fail(message: str) -> None:
    raise ContractError(message)


def load_object(path: Path, label: str) -> dict:
    if path.is_symlink() or not path.is_file():
        fail(f"{label} が regular file ではない: {path}")
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeError, json.JSONDecodeError) as exc:
        fail(f"{label} が有効な JSON ではない: {path}: {exc}")
    if not isinstance(value, dict):
        fail(f"{label} は JSON object でなければならない: {path}")
    return value


def relative(value: object, label: str) -> Path:
    if not isinstance(value, str) or not value.startswith("./"):
        fail(f"{label} は ./ から始まるパスでなければならない: {value!r}")
    path = Path(value[2:])
    if not path.parts or path.is_absolute() or value != f"./{path.as_posix()}" or ".." in path.parts or "\\" in value:
        fail(f"{label} が package の外を指す: {value!r}")
    return path


def plugin_categories(repository: Path) -> set[str]:
    path = repository / CATEGORY_CONTRACT
    categories = load_object(path, "plugin の分類一覧").get("categories")
    if not isinstance(categories, list) or not categories or any(
        not isinstance(name, str) or not re.fullmatch(r"[a-z][a-z0-9-]*", name)
        for name in categories
    ):
        fail(f"plugin の分類一覧に有効なディレクトリ名が必要: {path}")
    if len(set(categories)) != len(categories):
        fail(f"plugin の分類一覧に重複がある: {path}")
    return set(categories)


def catalog(repository: Path, runtime: str) -> tuple[str, list[tuple[str, str, str]]]:
    data, entries = catalog_entries(repository, runtime)
    return data["name"], sorted(identity for identity, _ in entries)


def catalog_entries(repository: Path, runtime: str) -> tuple[dict, list[tuple[tuple[str, str, str], dict]]]:
    categories = plugin_categories(repository)
    path = repository / MARKETPLACES[runtime]
    data = load_object(path, f"{runtime} marketplace")
    name, plugins = data.get("name"), data.get("plugins")
    if not isinstance(name, str) or not name:
        fail(f"{runtime} marketplace の name が空: {path}")
    if not isinstance(plugins, list) or not plugins:
        fail(f"{runtime} marketplace に package が無い: {path}")
    entries = []
    for index, item in enumerate(plugins):
        source = item.get("source") if isinstance(item, dict) else None
        if runtime == "codex":
            if not isinstance(source, dict) or source.get("source") != "local":
                fail(f"Codex marketplace plugins[{index}] の source が local の object ではない")
            source = source.get("path")
        parts = relative(source, f"{runtime} marketplace source").parts
        if len(parts) != 3 or parts[0] != "plugins" or parts[1] not in categories:
            fail(f"{runtime} marketplace の source は ./plugins/<許可された分類>/<package> でなければならない: {source}")
        identity = (item.get("name"), item.get("version"), source)
        if not all(isinstance(value, str) and value for value in identity):
            fail(f"{runtime} marketplace plugins[{index}] の名前か version が空")
        if identity[0] != parts[2]:
            fail(f"{runtime} marketplace の plugin 名と配布ディレクトリ名が違う: {identity[0]}: {source}")
        entries.append((identity, item))
    for index, label in ((0, "名前"), (2, "配布元")):
        values = [identity[index] for identity, _ in entries]
        if len(values) != len(set(values)):
            fail(f"{runtime} marketplace の {label} が重複: {path}")
    return data, entries


def matching_catalogs(repository: Path) -> tuple[str, list[tuple[str, str, str]]]:
    name, entries = catalog(repository, "codex")
    if catalog(repository, "claude") != (name, entries):
        fail("Codex と Claude の marketplace の名前・version・配布元が一致しない")
    return name, entries
