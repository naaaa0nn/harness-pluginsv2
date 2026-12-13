#!/usr/bin/env python3
"""モノレポの配布契約を両 runtime について検査する。

基準資料: plugin-package-contract.md、両 marketplace と両 runtime manifest、明示されたローカル参照。
入力: repository の絶対パス。frontmatter は mikefarah/yq v4 で解析する。
合格述語: marketplace の名前、配布元、版、登録集合が一致する。公開・内部入口、hook
  と配布ファイルの配置が宣言に合い、SKILL.md に名前と説明がある。Markdown の実リンクと
  宣言された実行ファイルは導入先の配布範囲に収まり、配布実行コードの構文が成立する。
  BDD の各 write-* 入口から、その入口に同梱された見本と添付資料に辿れる。
失敗時の診断: 宣言、ファイル、または参照位置を示して終了コード 1。
正例: 両 marketplace に登録され、配布物の中だけで参照が解決する plugin。
反例: 片方の版のずれ、両 marketplace からの登録漏れ、リンク・実行先の欠落。
意味評価として残す範囲: 説明の質、例や判断の正しさ、参照先の内容が仕事に適するか。
"""

from __future__ import annotations

import argparse
import json
import re
import shutil
import subprocess
import sys
from pathlib import Path
from urllib.parse import unquote, urlsplit

from plugin_catalog import RUNTIMES, matching_catalogs, fail, load_object, relative


def skill_name(path: Path) -> str:
    if path.is_symlink() or not path.is_file():
        fail(f"SKILL.md が regular file ではない: {path}")
    lines = path.read_text(encoding="utf-8").splitlines()
    if not lines or lines[0] != "---" or "---" not in lines[1:]:
        fail(f"SKILL.md に閉じた frontmatter が無い: {path}")
    yq = shutil.which("yq")
    if yq is None:
        fail("SKILL.md の frontmatter を読むには mikefarah/yq v4 が要る")
    text = "\n".join(lines[1:lines.index("---", 1)]) + "\n"
    result = subprocess.run([yq, "-o=json", "."], input=text, text=True, capture_output=True, check=False)
    try:
        document = json.loads(result.stdout) if result.returncode == 0 else None
    except json.JSONDecodeError:
        document = None
    name = document.get("name") if isinstance(document, dict) else None
    if not isinstance(name, str) or not name.strip():
        fail(f"SKILL.md の frontmatter に name が無い: {path}")
    description = document.get("description")
    if not isinstance(description, str) or not description.strip():
        fail(f"SKILL.md の frontmatter に description が無い: {path}")
    return name


def subdirectories(path: Path) -> set[str]:
    return {child.name for child in path.iterdir() if child.is_dir()} if path.is_dir() else set()


def validate_internal(package: Path, internal_name: str) -> bool:
    """内部 skill なら False、hook の部品なら True を返す。"""
    root = package / "internal" / internal_name
    if root.is_symlink() or not root.is_dir():
        fail(f"internalPlugins のディレクトリが無い: {root}")
    manifests = [root / f".{rt}-plugin/plugin.json" for rt in RUNTIMES]
    if not any(path.exists() for path in manifests):
        declared = skill_name(root / "SKILL.md")
        if declared != internal_name:
            fail(f"内部 skill の SKILL.md の name がディレクトリ名と違う: {root / 'SKILL.md'}: {declared!r}")
        return False
    nested = [load_object(path, f"{internal_name} {rt} manifest") for path, rt in zip(manifests, RUNTIMES)]
    version = nested[0].get("version")
    if not isinstance(version, str) or not version or any(
        (item.get("name"), item.get("version")) != (internal_name, version) for item in nested
    ):
        fail(f"hook の部品の両 manifest の名前と version が一致しない: {root}")
    validate_hooks(root, nested, required=True)
    if (root / "SKILL.md").exists():
        fail(f"hook の部品は SKILL.md を持たない: {root / 'SKILL.md'}")
    return True


def validate_package(
    repository: Path, identity: tuple[str, str, str], marketplace: str, license_text: bytes,
) -> None:
    name, version, source = identity
    package = repository / relative(source, f"{name} source")
    if package.is_symlink() or not package.is_dir():
        fail(f"package のディレクトリが無い: {package}")
    for path in package.rglob("*"):
        if path.is_symlink():
            fail(f"package の中に symlink がある: {path}")
    license_path = package / "LICENSE"
    if not license_path.is_file() or license_path.read_bytes().rstrip() != license_text:
        fail(f"配布物の LICENSE がルートのライセンス本文と一致しない: {license_path}")

    manifests = [load_object(package / f".{rt}-plugin/plugin.json", f"{name} {rt} manifest") for rt in RUNTIMES]
    compared = []
    for runtime, item in zip(RUNTIMES, manifests):
        metadata = item.get("metadata")
        if not isinstance(metadata, dict):
            fail(f"{runtime} manifest の metadata が object ではない: {package}")
        compared.append((item.get("name"), item.get("version"), item.get("skills"), metadata.get("harness")))
    if compared[0] != compared[1]:
        fail(f"{name} の Codex と Claude の manifest（名前・version・skills・metadata.harness）が一致しない")
    manifest, harness = manifests[0], compared[0][3]
    capabilities = validate_capabilities(package, manifest)
    validate_hooks(package, manifests, required="Hooks" in capabilities)
    if (manifest.get("name"), manifest.get("version")) != (name, version):
        fail(f"{name} の manifest の名前か version が marketplace と違う")
    if not isinstance(harness, dict) or harness.get("marketplace") != marketplace:
        fail(f"{name} の metadata.harness.marketplace が marketplace の name {marketplace!r} と違う")

    skills = manifest.get("skills")
    if not isinstance(skills, list) or not skills or len(skills) != len(set(map(str, skills))):
        fail(f"{name} の skills は ./skills/<entry> の重複の無い list でなければならない（\"./skills/\" は不可）")
    public = set()
    for value in skills:
        parts = relative(value, f"{name} skills").parts
        if len(parts) != 2 or parts[0] != "skills":
            fail(f"公開入口は ./skills/<entry> でなければならない: {value}")
        declared = skill_name(package / "skills" / parts[1] / "SKILL.md")
        if declared != parts[1]:
            fail(f"公開入口の SKILL.md の name がディレクトリ名と違う: {package / value[2:] / 'SKILL.md'}: {declared!r}")
        public.add(parts[1])
    if subdirectories(package / "skills") != public:
        fail(f"{name} の skills/ 直下が manifest の skills と一致しない: {sorted(subdirectories(package / 'skills') ^ public)}")

    internal = harness.get("internalPlugins", {})
    if not isinstance(internal, dict) or not all(isinstance(v, str) for v in internal.values()):
        fail(f"{name} の internalPlugins は {{<name>: ./internal/<name>}} でなければならない")
    sidecars = set()
    for internal_name, value in internal.items():
        if value != f"./internal/{internal_name}" or Path(internal_name).parts != (internal_name,) or internal_name in {"", ".", ".."}:
            fail(f"internalPlugins.{internal_name} は ./internal/{internal_name} でなければならない: {value}")
        if internal_name in public:
            fail(f"内部 skill の名前が公開入口と重なる: {internal_name}")
        if validate_internal(package, internal_name):
            sidecars.add(package / "internal" / internal_name)
    if subdirectories(package / "internal") != set(internal):
        fail(f"{name} の internal/ 直下が internalPlugins と一致しない: {sorted(subdirectories(package / 'internal') ^ set(internal))}")

    allowed = {package / "skills" / e / "SKILL.md" for e in public} | {package / "internal" / i / "SKILL.md" for i in internal}
    for path in package.rglob("SKILL.md"):
        if path not in allowed:
            fail(f"SKILL.md は skills/<entry>/ か internal/<name>/ にだけ置く: {path}")
    for path in list(package.rglob(".codex-plugin")) + list(package.rglob(".claude-plugin")):
        if path.parent != package and path.parent not in sidecars:
            fail(f".claude-plugin / .codex-plugin は package 直下と hook の部品の直下にだけ置く: {path}")
    example_entries = {
        package / "skills" / entry / "SKILL.md" for entry in public
        if name == "bdd-discovery-and-formulation" and entry.startswith("write-")
    }
    validate_payload(
        package, {entry: package / location / "SKILL.md" for entry, location in internal.items()}, example_entries,
    )


def validate_capabilities(package: Path, manifest: dict) -> list[str]:
    interface = manifest.get("interface")
    capabilities = interface.get("capabilities") if isinstance(interface, dict) else None
    if not isinstance(capabilities, list) or not all(isinstance(item, str) for item in capabilities):
        fail(f"Codex の interface.capabilities は文字列の一覧: {package}")
    if "Skills" not in capabilities:
        fail(f"公開入口を持つ Codex manifest に Skills capability が無い: {package}")
    if "Scripts" in capabilities:
        scripts = package / "scripts"
        if not any(path.is_file() and path.stat().st_size for path in scripts.rglob("*")):
            fail(f"Scripts capability が指す scripts/ にコードが無い: {package}")
    return capabilities


def validate_hooks(root: Path, manifests: list[dict], *, required: bool) -> None:
    declared = ["hooks" in manifest for manifest in manifests]
    if declared != [required, required]:
        fail(f"hooks の宣言と capability が両 runtime で一致しない: {root}")
    if not required:
        return
    for path in {root / relative(manifest["hooks"], "hooks") for manifest in manifests}:
        document = load_object(path, "hooks")
        events = document.get("hooks")
        if not isinstance(events, dict) or not events:
            fail(f"hooks にイベントの定義が無い: {path}")
        for event, groups in events.items():
            if not event.strip() or not isinstance(groups, list) or not groups:
                fail(f"hooks のイベントの定義が空か不正: {path}: {event!r}")
            for group in groups:
                entries = group.get("hooks") if isinstance(group, dict) else None
                if not isinstance(entries, list) or not entries:
                    fail(f"hooks のコマンドの定義が空か不正: {path}: {event}")
                for entry in entries:
                    command = entry.get("command") if isinstance(entry, dict) else None
                    if not isinstance(command, str) or not command.strip() or entry.get("type") != "command":
                        fail(f"hooks の command が空か不正: {path}: {event}")
                    for match in HOOK_SCRIPT.finditer(command):
                        resolve_reference(root, root, path, match["path"], executable=True)


MARKDOWN_DESTINATION = r'(<[^\n]+?>|(?:[^\s()\\]|\\.|\([^()\n]*\))+)'
MARKDOWN_LINK = re.compile(r'(?<!\\)\[[^\]\n]*\]\(' + MARKDOWN_DESTINATION
                           + r'(?:[ \t]+["\'][^\n]*?["\'])?[ \t]*\)')
REFERENCE_LINK = re.compile(r'^ {0,3}\[(?P<label>[^\]\n]+)\]:[ \t]*' + MARKDOWN_DESTINATION)
REFERENCE_USE = re.compile(r'(?<!\\)!?\[(?P<label>[^\]\n]+)\](?:\[(?P<ref>[^\]\n]*)\])?(?![\[(])')
FENCE = re.compile(r'^ {0,3}(`{3,}|~{3,})(.*)$')
INLINE_CODE = re.compile(r'(`+)([^\n]*?)\1')
SCRIPT_PATH = re.compile(r'(?<![\w./-])(?P<path>(?:(?:\.{1,2}/)+)?scripts/[\w./-]+\.(?:py|sh|bash))\b')
HOOK_SCRIPT = re.compile(r'\$(?:\{(?:CLAUDE|CODEX)_PLUGIN_ROOT\}|(?:CLAUDE|CODEX)_PLUGIN_ROOT)/(?P<path>[\w./-]+)')


def resolve_reference(package: Path, base: Path, source: Path, location: str, *, executable: bool = False) -> None:
    target = (base / location).resolve()
    if not target.is_relative_to(package):
        fail(f"参照先が配布物の外: {source}: {location}")
    if executable and not target.is_file():
        fail(f"実行先が存在しない: {source}: {location}")
    if not target.exists():
        fail(f"リンク先が存在しない: {source}: {location}")
    source_parts = source.relative_to(package).parts
    target_parts = target.relative_to(package).parts
    if len(source_parts) < 3 or len(target_parts) < 2:
        return
    if source_parts[0] not in {"skills", "internal"} or target_parts[0] not in {"skills", "internal"}:
        return
    if source_parts[:2] == target_parts[:2]:
        return
    # 同じ package の内部入口と、配布見本どうしの明示的な参照。
    if target_parts[0] == "internal" and target_parts[2:] == ("SKILL.md",):
        return
    if source_parts[2:4] == target_parts[2:4] == ("assets", "examples"):
        return
    fail(f"別の skill の内部ファイルを参照: {source}: {location}")


def validate_markdown(
    package: Path, path: Path, internal_entries: dict[str, Path],
) -> tuple[set[Path], set[Path]]:
    parts = path.relative_to(package).parts
    scope = package.joinpath(*parts[:2]) if parts[0] in {"skills", "internal"} else package
    fence = ""
    shell = False
    comment = False
    named_entries = set()
    linked_targets = set()
    embedded_targets = set()
    definitions = {}
    references = set()
    embedded_references = set()
    public_entry = parts == ("skills", scope.name, "SKILL.md")
    for line in path.read_text(encoding="utf-8").splitlines():
        marker = FENCE.match(line) if not comment else None
        if marker:
            if not fence:
                fence, info = marker.groups()
                shell = info.strip().split()[:1] in (["sh"], ["bash"], ["shell"], ["zsh"])
            elif marker[1].startswith(fence) and not marker[2].strip():
                fence = ""
            continue
        if not fence:
            visible = []
            while line:
                before, delimiter, line = line.partition("-->" if comment else "<!--")
                if not comment:
                    visible.append(before)
                if delimiter:
                    comment = not comment
            line = "".join(visible)
            # インラインコードを伏せても位置は保ち、リンクラベルと内部入口の名前を照合する。
            prose = INLINE_CODE.sub(lambda match: " " * len(match[0]), line)
            links = list(MARKDOWN_LINK.finditer(prose))
            definition = REFERENCE_LINK.match(prose)
            if public_entry:
                named_entries.update(
                    token[2].strip() for token in INLINE_CODE.finditer(line)
                    if token[2].strip() in internal_entries
                )
            if not definition:
                for match in REFERENCE_USE.finditer(prose):
                    first, last = match.span("ref" if match["ref"] else "label")
                    uses = embedded_references if match[0].startswith("!") else references
                    uses.add(" ".join(line[first:last].casefold().split()))
            if definition:
                links.append(definition)
            for match in links:
                destination = match[2] if match is definition else match[1]
                raw = destination.removeprefix("<").removesuffix(">")
                if not raw or "<" in raw or ">" in raw:
                    continue
                if parts[2:4] == ("assets", "templates") and match[0].startswith("[<") and destination.startswith("<"):
                    # ラベルとリンク先を両方埋めるひな形。
                    continue
                link = urlsplit(raw)
                if link.scheme or link.netloc or not link.path:
                    continue
                location = unquote(link.path)
                resolve_reference(package, path.parent, path, location)
                target = (path.parent / location).resolve()
                if match is definition:
                    first, last = definition.span("label")
                    definitions.setdefault(" ".join(line[first:last].casefold().split()), target)
                elif match.start() and prose[match.start() - 1] == "!":
                    embedded_targets.add(target)
                else:
                    linked_targets.add(target)
        if fence:
            commands = [line] if shell else []
        else:
            commands = [match[2] for match in INLINE_CODE.finditer(line)]
        for command in commands:
            for match in SCRIPT_PATH.finditer(command):
                resolve_reference(package, scope, path, match["path"], executable=True)

    linked_targets.update(definitions[key] for key in references if key in definitions)
    embedded_targets.update(definitions[key] for key in embedded_references if key in definitions)
    for entry in sorted(named_entries):
        if internal_entries[entry] not in linked_targets:
            fail(f"内部入口へのリンクが必要: {path}: {entry}")
    return linked_targets, embedded_targets


def validate_example_links(
    entry: Path, markdown_links: dict[Path, tuple[set[Path], set[Path]]],
) -> None:
    visited = set()
    embedded = set()
    pending = [entry]
    while pending:
        path = pending.pop()
        if path in visited:
            continue
        visited.add(path)
        if path in markdown_links:
            links, images = markdown_links[path]
            pending.extend(links - visited)
            embedded.update(images)

    for example in sorted((entry.parent / "assets/examples").rglob("*")):
        if example.is_file() and example not in visited:
            if example.suffix == ".md" or example not in embedded:
                fail(f"見本に {entry} から辿れる参照が無い: {example}")


def validate_payload(package: Path, internal_entries: dict[str, Path], example_entries: set[Path]) -> None:
    markdown_links = {}
    for path in sorted(package.rglob("*")):
        if not path.is_file():
            continue
        if path.suffix == ".md":
            markdown_links[path] = validate_markdown(package, path, internal_entries)
        elif path.suffix == ".py":
            compile(path.read_bytes(), str(path), "exec")
        elif path.suffix in {".sh", ".bash"}:
            result = subprocess.run(["bash", "-n", str(path)], text=True, capture_output=True)
            if result.returncode:
                fail(f"shell の構文が不正: {result.stderr.strip()}")
    for entry in sorted(example_entries):
        validate_example_links(entry, markdown_links)


def validate_repository(repository: Path) -> None:
    if not repository.is_absolute() or not repository.is_dir():
        fail(f"repository は実在する絶対パスで渡す: {repository}")
    license_path = repository / "LICENSE"
    if not license_path.is_file() or license_path.is_symlink():
        fail(f"repository の LICENSE が無いか symlink: {license_path}")
    license_text = license_path.read_bytes().rstrip()
    if not license_text:
        fail(f"repository の LICENSE が空: {license_path}")
    name, entries = matching_catalogs(repository)
    plugins = repository / "plugins"
    if not plugins.is_dir() or plugins.is_symlink():
        fail(f"plugins/ が実ディレクトリではない: {plugins}")
    for runtime in RUNTIMES:
        forbidden = plugins / f".{runtime}-plugin"
        if forbidden.exists() or forbidden.is_symlink():
            fail(f"plugins/ 直下に manifest を置かない: {forbidden}")
    paths = {"./plugins/" + path.name for path in plugins.iterdir() if path.is_dir() or path.is_symlink()}
    registered = {source for _, _, source in entries}
    if paths != registered:
        fail(f"marketplace の登録漏れ={sorted(paths - registered)}、存在しない配布元={sorted(registered - paths)}")
    for identity in entries:
        validate_package(repository, identity, name, license_text)
    print(f"配布契約: {len(entries)} plugin 合格")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("repository", type=Path)
    args = parser.parse_args()
    try:
        validate_repository(args.repository)
    except (ValueError, OSError, SyntaxError) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        raise SystemExit(1) from error


if __name__ == "__main__":
    main()
