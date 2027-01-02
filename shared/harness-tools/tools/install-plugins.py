#!/usr/bin/env python3
"""marketplace の宣言から両 runtime の plugin を導入・更新する。"""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys

from plugin_catalog import RUNTIMES, catalog, load_object, matching_catalogs

ROOT = Path(__file__).resolve().parents[3]
GITHUB_REPOSITORY = "naaaa0nn/harness-pluginsv2"
GIT_SOURCE = f"https://github.com/{GITHUB_REPOSITORY}.git"


class InstallError(ValueError):
    pass


def config_directory(runtime):
    """CLI と同じ既定を使う。Claude Code は、環境変数を入れるだけで全体設定の置き場が変わるので、環境変数には書かない。"""
    variable, default = {"claude": ("CLAUDE_CONFIG_DIR", ".claude"), "codex": ("CODEX_HOME", ".codex")}[runtime]
    return Path(os.environ.get(variable) or Path.home() / default)


def command(runtime, *arguments, json_output=False):
    args = [runtime, "plugin", *arguments]
    if json_output:
        args.append("--json")
    result = subprocess.run(args, text=True, capture_output=True)
    if result.returncode:
        diagnostic = result.stderr.strip() or result.stdout.strip()
        raise InstallError(f"{' '.join(args)} が終了コード {result.returncode} で失敗: {diagnostic}")
    if json_output:
        try:
            return json.loads(result.stdout)
        except json.JSONDecodeError as error:
            raise InstallError(f"{' '.join(args)} の出力が有効な JSON ではない") from error


def require_rows(value, label, key):
    if not isinstance(value, list) or any(
        not isinstance(item, dict) or not isinstance(item.get(key), str) for item in value
    ):
        raise InstallError(f"{label} の一覧が不正")
    return value


def registry(runtime, name):
    output = command(runtime, "marketplace", "list", json_output=True)
    if runtime == "codex" and isinstance(output, dict):
        output = output.get("marketplaces")
    rows = require_rows(output, f"{runtime} marketplace", "name")
    matches = [row for row in rows if row["name"] == name]
    if len(matches) > 1:
        raise InstallError(f"{name} の marketplace 登録が重複")
    return matches[0] if matches else None


def same_path(value, expected):
    return isinstance(value, str) and bool(value) and Path(value).resolve() == expected.resolve()


def expected_codex_source(value, local):
    if not isinstance(value, dict):
        return False
    if local:
        return value.get("sourceType") == "local" and same_path(value.get("source"), ROOT)
    return value.get("sourceType") == "git" and value.get("source") == GIT_SOURCE


def registry_root(runtime, row, local):
    if not row:
        return None
    if runtime == "claude":
        root = row.get("installLocation")
        if local:
            correct = row.get("source") == "directory" and same_path(row.get("path"), ROOT)
        else:
            correct = row.get("source") == "github" and row.get("repo") == GITHUB_REPOSITORY
    else:
        root = row.get("root")
        correct = expected_codex_source(row.get("marketplaceSource"), local)
    if not correct or not isinstance(root, str) or not Path(root).is_absolute():
        raise InstallError("marketplace の登録元が要求と異なる")
    path = Path(root).resolve()
    if local and path != ROOT:
        raise InstallError("marketplace の登録先が指定したローカル repository と異なる")
    return path


def installed_plugins(runtime, marketplace):
    if runtime == "claude":
        value = command(runtime, "list", json_output=True)
        rows = require_rows(value, "Claude plugin", "id")
        if any(not isinstance(item.get("scope"), str) for item in rows if item["id"].endswith("@" + marketplace)):
            raise InstallError("Claude plugin の scope が不正")
        return {item["id"]: item for item in rows if item.get("scope") == "user"}
    value = command(runtime, "list", "--marketplace", marketplace, json_output=True)
    rows = require_rows(value.get("installed") if isinstance(value, dict) else None, "Codex plugin", "pluginId")
    return {item["pluginId"]: item for item in rows}


def prepare_marketplace(runtime, name, registered, local):
    source = str(ROOT) if local else GITHUB_REPOSITORY
    if registered is None:
        extra = ("--scope", "user") if runtime == "claude" else (() if local else ("--ref", "main"))
        command(runtime, "marketplace", "add", source, *extra)
    elif runtime == "claude":
        command(runtime, "marketplace", "update", name)
    elif not local:
        command(runtime, "marketplace", "upgrade", name)
    root = registry_root(runtime, registry(runtime, name), local)
    if root is None:
        raise InstallError(f"{name} の marketplace が登録されていない")
    return root


def package_files(root, source=None):
    """配布物の中身を返す。実行で生まれるファイルと、runtime が導入先の直下に置く隠しファイルは中身に数えない。"""
    files = {}
    for path in root.rglob("*"):
        parts = path.relative_to(root).parts
        if not path.is_file() or "__pycache__" in parts or path.name == ".DS_Store":
            continue
        if source is not None and parts[0].startswith(".") and not (source / parts[0]).exists():
            continue
        files["/".join(parts)] = path.read_bytes()
    return files


def stale_files(installed, source):
    expected, actual = package_files(source), package_files(installed, source)
    return sorted(name for name in expected.keys() | actual.keys() if expected.get(name) != actual.get(name))


def verify_install(runtime, item, package, market_root, marketplace, local):
    name, version, source_path = package
    config = config_directory(runtime)
    cache = config / "plugins/cache" / marketplace / name / version
    if runtime == "claude":
        matched = same_path(item.get("installPath"), cache)
    else:
        source = item.get("source")
        matched = (
            item.get("installed") is True
            and expected_codex_source(item.get("marketplaceSource"), local)
            and isinstance(source, dict)
            and source.get("source") == "local"
            and same_path(source.get("path"), market_root / source_path)
        )
    if not matched or item.get("enabled") is not True or item.get("version") != version:
        raise InstallError(f"{name}@{marketplace} の導入状態が不一致。要求した version は {version}")
    manifest = load_object(cache / f".{runtime}-plugin/plugin.json", "導入された manifest")
    if (manifest.get("name"), manifest.get("version")) != (name, version):
        raise InstallError(f"{name}@{marketplace} の導入先 manifest が不一致。要求した version は {version}")
    return stale_files(cache, market_root / source_path)


def install(runtime, marketplace, packages, local):
    registered = registry(runtime, marketplace)
    registry_root(runtime, registered, local)
    installed = installed_plugins(runtime, marketplace)
    market_root = prepare_marketplace(runtime, marketplace, registered, local)
    catalog_name, published = catalog(market_root, runtime)
    if catalog_name != marketplace:
        raise InstallError(f"取得した marketplace の名前が不一致: {catalog_name}")
    for package in packages:
        if package not in published:
            raise InstallError(f"取得した marketplace に指定した version が無い: {package[0]} {package[1]}")
    for name, _, _ in packages:
        identity = f"{name}@{marketplace}"
        if runtime == "claude":
            operation = "update" if identity in installed else "install"
            command(runtime, operation, identity, "--scope", "user")
        else:
            command(runtime, "add", identity)
    installed = installed_plugins(runtime, marketplace)
    stale = []
    for package in packages:
        name, version, _ = package
        identity = f"{name}@{marketplace}"
        different = verify_install(runtime, installed.get(identity, {}), package, market_root, marketplace, local)
        if different:
            rest = f" ほか {len(different) - 1} 件" if len(different) > 1 else ""
            stale.append(f"  {identity} {version}（{different[0]}{rest}）")
        else:
            print(f"{runtime}: {identity} {version} を確認")
    if stale:
        raise InstallError("\n".join([
            "導入先の中身が配布元と違う。配布元の version が上がっていないと、runtime は導入済みの中身を入れ替えない。",
            *stale,
            "配布元で version を上げてから、もう一度導入する。古い導入先は、消しも入れ替えもしていない。",
        ]))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--runtime", choices=(*RUNTIMES, "both"), default="both")
    parser.add_argument("--plugin", help="導入・更新する plugin 名。省略すると全件。")
    parser.add_argument("--local", action="store_true", help="この repository をローカルの配布元に使う。")
    args = parser.parse_args()
    try:
        marketplace, packages = matching_catalogs(ROOT)
    except (ValueError, OSError) as error:
        parser.error(str(error))
    if args.plugin:
        packages = [package for package in packages if package[0] == args.plugin]
        if not packages:
            parser.error(f"marketplace に登録されていない plugin: {args.plugin}")
    failed = False
    for runtime in ("claude", "codex") if args.runtime == "both" else (args.runtime,):
        try:
            install(runtime, marketplace, packages, args.local)
        except (ValueError, OSError) as error:
            print(f"FAIL: {runtime}: {error}", file=sys.stderr)
            failed = True
    raise SystemExit(int(failed))


if __name__ == "__main__":
    main()
