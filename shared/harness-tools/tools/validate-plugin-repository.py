#!/usr/bin/env python3
"""モノレポの配布契約を両 runtime について検査する。

基準資料: plugin-package-contract.md、両 marketplace と両 runtime manifest、明示されたローカル参照。
入力: repository の絶対パス。frontmatter は mikefarah/yq v4 で解析する。
合格述語: marketplace の名前、配布元、version、登録集合が一致する。plugins/ の直下は、決めた二つの分類と
  shared-knowledge/ だけで、plugin は分類の直下にある。公開・内部入口、hook
  と配布ファイルの配置が宣言に合い、SKILL.md に名前と説明がある。Markdown の実リンクと
  宣言された実行ファイルは導入先の配布範囲に収まり、配布実行コードの構文が成立する。
  README を除く配布物の本文は、ほかの plugin とその公開入口を名前で指さない。
  plugin 別のテスト（shared/harness-tools/tests/plugins/<plugin名>/）も、同じ条件を満たす。
  BDD の各 write-* 入口から、その入口に同梱された見本と添付資料にたどれる。
  --check-knowledge-placement を付けると、公開 skill からリンクをたどれない internal・references
  の Markdown と、公開 skill 一つだけが Markdown を直接参照する plugin 固有の internal の部品も確かめる。
  runtime が呼ぶ hook の部品は知識の配置検査から外す。
失敗時の診断: 宣言、ファイル、または参照位置を示して終了コード 1。
正例: 両 marketplace に登録され、配布物の中だけで参照が解決する plugin。
反例: 片方の version のずれ、両 marketplace からの登録漏れ、三つ目の分類、plugins/ の直下に置いた plugin、リンク・実行先の欠落、
  本文の「`two` plugin を使う」。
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

from plugin_catalog import CATEGORIES, RUNTIMES, matching_catalogs, fail, load_object, relative

SHARED_KNOWLEDGE = "shared-knowledge"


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
    shared_topics: set[str] | None = None,
) -> list[str]:
    name, version, source = identity
    package = repository / relative(source, f"{name} source")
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
    example_entries = {}
    for internal_name in internal:
        for examples in sorted((package / "internal" / internal_name / "examples").glob("*")):
            if not examples.is_dir():
                continue
            # 共有する内部 skill は、この配布物が持たない入口の見本も運ぶ。
            # 作例どうしが引用し合うので、持ち主の配布物が到達性を確かめる。
            if examples.name in public:
                example_entries[package / "skills" / examples.name / "SKILL.md"] = examples
    markdown_links = validate_payload(
        package, {entry: package / location / "SKILL.md" for entry, location in internal.items()}, example_entries,
    )
    if shared_topics is None:
        return []
    public_entries = {package / "skills" / entry / "SKILL.md" for entry in public}
    return knowledge_placement_problems(package, public_entries, markdown_links, shared_topics, sidecars)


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
LIST_ITEM = re.compile(r"^ {0,3}(?:[-+*]|[0-9]{1,9}[.)]) {1,4}(?=\S)")
BLOCK_START = re.compile(r"^ {0,3}(?:#{1,6}(?:\s|$)|>|<!--|(?:[-*_] *){3,}$|=+ *$)")
INLINE = re.compile(r"\\[\\`<]|(`+)|<!--|-->")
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
    # 同じ package の判断を使うときは、その入口の SKILL.md を指す。
    if target_parts[2:] == ("SKILL.md",):
        return
    if target_parts[0] == "internal" and target_parts[2:3] in {("examples",), ("references",)}:
        return
    if source_parts[2:4] == target_parts[2:4] == ("assets", "examples"):
        return
    fail(f"別の skill の内部ファイルを参照: {source}: {location}")


def code_span_end(lines, row, column, delimiter, *, paragraph, base):
    """同じインライン範囲内で、同じ長さの backtick の終端を探す。"""
    closing = re.compile(r"(?<!`)" + delimiter + r"(?!`)")
    for index in range(row, len(lines)):
        line = lines[index]
        if index != row:
            content = line.expandtabs(4)[base:]
            if not paragraph or not content.strip() or BLOCK_START.match(content) or FENCE.match(content) or LIST_ITEM.match(content):
                break
        match = closing.search(line, column if index == row else 0)
        if match:
            return index, match.start(), match.end()
    return None


def markdown_content(text: str):
    """本文とリンク探索用の文字列、実行例、参照定義の可否を行ごとに返す。"""
    fence = ""
    fence_indent = 0
    shell = False
    in_comment = False
    in_comment_block = False
    paragraph = False
    list_indents: list[int] = []
    lines = text.splitlines()
    code_row, code_column = -1, 0
    for row, line in enumerate(lines):
        if in_comment_block:
            in_comment_block = "-->" not in line
            continue
        expanded = line.expandtabs(4)
        indent = len(expanded) - len(expanded.lstrip(" "))
        if fence:
            if not expanded.strip() or indent >= fence_indent:
                marker = FENCE.match(expanded[fence_indent:])
                if marker and marker[1].startswith(fence) and not marker[2].strip():
                    fence = ""
                elif shell:
                    yield "", "", [line], False
                continue
            fence = ""
        if not in_comment:
            if not expanded.strip():
                paragraph = False
                continue
            while list_indents and list_indents[-1] > indent:
                list_indents.pop()
            base = list_indents[-1] if list_indents else 0
            content = expanded[base:]
            if indent - base >= 4 and not paragraph:
                continue
            item = LIST_ITEM.match(content)
            if item:
                base += item.end()
                list_indents.append(base)
                content = expanded[base:]
            marker = FENCE.match(content)
            if marker and (marker[1][0] == "~" or "`" not in marker[2]):
                fence = marker[1]
                fence_indent = base
                shell = marker[2].strip().split()[:1] in (["sh"], ["bash"], ["shell"], ["zsh"])
                paragraph = False
                continue
            paragraph = not BLOCK_START.match(content)
            comment = re.match(r"^ {0,3}<!--", content)
            if comment:
                in_comment_block = "-->" not in content[comment.end():]
                continue

        # コメントの位置を残し、離れた断片から見出しや参照が生まれるのを防ぐ。
        started_in_comment = in_comment
        visible = list(line)
        snippets = []
        spans = []
        position = len(line) if row < code_row else code_column if row == code_row else 0
        if position:
            spans.append((0, position))
        while position < len(line):
            if in_comment:
                closing = line.find("-->", position)
                end = len(line) if closing < 0 else closing + 3
                visible[position:end] = " " * (end - position)
                in_comment = closing < 0
                position = end
                continue
            token = INLINE.search(line, position)
            if not token:
                break
            position = token.end()
            if token[0] == "<!--":
                visible[token.start():position] = " " * len(token[0])
                in_comment = True
            elif token[1]:
                closing = code_span_end(lines, row, position, token[1], paragraph=paragraph, base=base)
                if closing:
                    code_row, closing_start, code_column = closing
                    if code_row == row:
                        snippets.append(line[position:closing_start])
                    else:
                        snippets.append(" ".join([line[position:], *lines[row + 1:code_row], lines[code_row][:closing_start]]))
                    position = code_column if code_row == row else len(line)
                    spans.append((token.start(), position))
        shown = "".join(visible)
        # コードを伏せても位置を保ち、リンクラベルを元の文字列と照合する。
        for start, end in spans:
            visible[start:end] = " " * (end - start)
        can_define = not started_in_comment and line.lstrip(" ").startswith("[")
        yield shown, "".join(visible), snippets, can_define


def validate_markdown(
    package: Path, path: Path, internal_entries: dict[str, Path],
) -> tuple[set[Path], set[Path]]:
    parts = path.relative_to(package).parts
    scope = package.joinpath(*parts[:2]) if parts[0] in {"skills", "internal"} else package
    named_entries = set()
    linked_targets = set()
    embedded_targets = set()
    definitions = {}
    references = set()
    embedded_references = set()
    public_entry = parts == ("skills", scope.name, "SKILL.md")
    text = path.read_text(encoding="utf-8")
    if path.name == "SKILL.md":
        frontmatter = re.match(r"\A---\n.*?^---[ \t]*(?:\n|\Z)", text, flags=re.MULTILINE | re.DOTALL)
        if frontmatter:
            text = "\n" * text.count("\n", 0, frontmatter.end()) + text[frontmatter.end():]
    for line, prose, commands, can_define in markdown_content(text):
        links = list(MARKDOWN_LINK.finditer(prose))
        definition = REFERENCE_LINK.match(prose) if can_define else None
        if public_entry and line:
            named_entries.update(
                command.strip() for command in commands if command.strip() in internal_entries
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
        for command in commands:
            for match in SCRIPT_PATH.finditer(command):
                resolve_reference(package, scope, path, match["path"], executable=True)

    linked_targets.update(definitions[key] for key in references if key in definitions)
    embedded_targets.update(definitions[key] for key in embedded_references if key in definitions)
    for entry in sorted(named_entries):
        if internal_entries[entry] not in linked_targets:
            fail(f"内部入口へのリンクが必要: {path}: {entry}")
    return linked_targets, embedded_targets


def reachable_files(
    entry: Path, markdown_links: dict[Path, tuple[set[Path], set[Path]]], *,
    within: Path | None = None, exclude: Path | None = None,
) -> tuple[set[Path], set[Path]]:
    linked = set()
    embedded = set()
    pending = [entry]
    while pending:
        path = pending.pop()
        if path in linked or (exclude is not None and path.is_relative_to(exclude)):
            continue
        if within is not None and path != entry and not path.is_relative_to(within):
            continue
        linked.add(path)
        if path in markdown_links:
            links, images = markdown_links[path]
            pending.extend(links - linked)
            embedded.update(images)
    return linked, embedded


def validate_example_links(
    entry: Path, examples: Path, markdown_links: dict[Path, tuple[set[Path], set[Path]]],
) -> None:
    linked, embedded = reachable_files(entry, markdown_links)
    for example in sorted(examples.rglob("*")):
        if example.is_file() and example not in linked:
            if example.suffix == ".md" or example not in embedded:
                fail(f"見本に {entry} からたどれる参照が無い: {example}")


def knowledge_placement_problems(
    package: Path, public_entries: set[Path], markdown_links: dict[Path, tuple[set[Path], set[Path]]],
    shared_topics: set[str], hook_parts: set[Path],
) -> list[str]:
    all_reachable = set().union(*(reachable_files(entry, markdown_links)[0] for entry in public_entries))
    internal = package / "internal"
    problems = []
    scopes = [internal, *sorted(package.glob("skills/*/references"))]
    for scope in scopes:
        for path in sorted(scope.rglob("*.md")):
            if "__pycache__" in path.relative_to(scope).parts:
                continue
            if any(path.is_relative_to(hook) for hook in hook_parts):
                continue
            if path.is_file() and path not in all_reachable:
                problems.append(f"{path}: 公開 skill からたどれるリンクが無い")
    parts = subdirectories(internal) - shared_topics - {hook.name for hook in hook_parts}
    public_users = {name: set() for name in parts}
    internal_callers = {name: set() for name in parts}
    public_sources = {}
    for entry in public_entries:
        local_sources, _ = reachable_files(entry, markdown_links, within=entry.parent / "references")
        public_sources.update((source, entry) for source in local_sources if source in markdown_links)
    for source, (linked, _) in markdown_links.items():
        source_parts = source.relative_to(package).parts
        for target in linked & markdown_links.keys():
            target_parts = target.relative_to(package).parts
            if len(target_parts) < 3 or target_parts[0] != "internal" or target_parts[1] not in parts:
                continue
            name = target_parts[1]
            if source in public_sources:
                public_users[name].add(public_sources[source])
            elif len(source_parts) >= 3 and source_parts[0] == "internal" and source_parts[1] != name:
                internal_callers[name].add(source)

    for name in sorted(parts):
        users = public_users[name]
        if len(users) != 1:
            continue
        part = internal / name
        callers = internal_callers[name] & all_reachable
        # 部品を経由しなくても呼び出し元に届くときだけ、別部品から使われている。
        if callers and any(callers & reachable_files(entry, markdown_links, exclude=part)[0]
                           for entry in public_entries):
            continue
        problems.append(f"{part}: 直接参照する公開 skill が一つだけ ({next(iter(users))})")
    return problems


def validate_payload(
    package: Path, internal_entries: dict[str, Path], example_entries: dict[Path, Path],
) -> dict[Path, tuple[set[Path], set[Path]]]:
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
    for entry, examples in sorted(example_entries.items()):
        validate_example_links(entry, examples, markdown_links)
    return markdown_links


def reject_manifests(directory: Path) -> None:
    for runtime in RUNTIMES:
        forbidden = directory / f".{runtime}-plugin"
        if forbidden.exists() or forbidden.is_symlink():
            fail(f"配布ディレクトリの外に manifest を置かない: {forbidden}")


def package_sources(repository: Path) -> set[str]:
    plugins = repository / "plugins"
    if not plugins.is_dir() or plugins.is_symlink():
        fail(f"plugins/ が実ディレクトリではない: {plugins}")
    reject_manifests(plugins)
    sources = set()
    for directory in sorted(plugins.iterdir()):
        if directory.is_symlink():
            fail(f"plugins/ の直下に symlink を使わない: {directory}")
        if not directory.is_dir():
            continue
        if directory.name not in {SHARED_KNOWLEDGE, *CATEGORIES}:
            fail(f"plugins/ の直下に置けるのは {'、'.join([*CATEGORIES, SHARED_KNOWLEDGE])} だけ: {directory}")
        reject_manifests(directory)
        if directory.name == SHARED_KNOWLEDGE:
            continue
        for package in sorted(directory.iterdir()):
            if package.is_symlink():
                fail(f"配布ディレクトリに symlink を使わない: {package}")
            if package.is_dir():
                sources.add(f"./{package.relative_to(repository).as_posix()}")
    return sources


def foreign_references(roots: list[Path], foreign: set[str]) -> list[str]:
    """roots の下のテキストが、ほかの plugin かその公開入口を名前で指す行を返す。

    ハイフンを含む名前は、書かれていれば参照とみなす。含まない名前は普通の英単語と
    区別できないので、バッククォートで囲む、「plugin」と続く、plugins/ の下のパスとして書く形だけを
    参照とみなす。
    """
    if not foreign:
        return []
    before, after = r"(?<![A-Za-z0-9_-])", r"(?![A-Za-z0-9_-])"
    anyone = "|".join(sorted(map(re.escape, foreign), key=len, reverse=True))
    forms = [rf"`(?:{anyone})`", rf"{before}(?:{anyone})[ \t]*(?:plugin{after}|プラグイン)",
             rf"""{before}plugins["'/ ]+(?:(?:{'|'.join(CATEGORIES)})["'/ ]+)?(?:{anyone}){after}"""]
    hyphenated = "|".join(sorted((re.escape(name) for name in foreign if "-" in name), key=len, reverse=True))
    if hyphenated:
        forms.append(rf"{before}(?:{hyphenated}){after}")
    pattern = re.compile("|".join(forms))
    found = []
    for root in roots:
        for path in sorted(root.rglob("*")):
            if not path.is_file():
                continue
            try:
                lines = path.read_text(encoding="utf-8").splitlines()
            except UnicodeDecodeError:
                continue
            found += [f"{path}:{number}: {match[0]}" for number, line in enumerate(lines, 1)
                      for match in pattern.finditer(line)]
    return found


def validate_independence(repository: Path, entries, selected: set[str]) -> None:
    names = {}
    for name, _, source in entries:
        package = repository / relative(source, f"{name} source")
        names[package] = {name} | subdirectories(package / "skills") | subdirectories(package / "internal")
    violations = []
    for package, own in names.items():
        if package.name not in selected:
            continue
        foreign = {name for name, _, _ in entries}
        for other in names:
            foreign |= subdirectories(other / "skills")
        bodies = [package / top for top in ("skills", "internal", "scripts", "hooks")]
        tests = repository / "shared/harness-tools/tests/plugins" / package.name
        violations += foreign_references([*bodies, tests], foreign - own)
    if violations:
        fail("本文かテストが、ほかの plugin を名前で指す（関係は README に書く）:\n" + "\n".join(violations))


def validate_repository(
    repository: Path, *, check_knowledge_placement: bool = False, plugins: list[str] | None = None,
) -> None:
    if not repository.is_absolute() or not repository.is_dir():
        fail(f"repository は実在する絶対パスで渡す: {repository}")
    license_path = repository / "LICENSE"
    if not license_path.is_file() or license_path.is_symlink():
        fail(f"repository の LICENSE が無いか symlink: {license_path}")
    license_text = license_path.read_bytes().rstrip()
    if not license_text:
        fail(f"repository の LICENSE が空: {license_path}")
    name, entries = matching_catalogs(repository)
    paths = package_sources(repository)
    registered = {source for _, _, source in entries}
    if paths != registered:
        fail(f"marketplace の登録漏れ={sorted(paths - registered)}、存在しない配布元={sorted(registered - paths)}")
    known = {identity[0] for identity in entries}
    selected = set(plugins) if plugins else known
    if unknown := selected - known:
        fail(f"登録されていない plugin: {sorted(unknown)}")
    distribution = None
    if check_knowledge_placement:
        distribution = load_object(repository / "plugins" / SHARED_KNOWLEDGE / "distribution.json", "共通の知識の配布先")
        if any(not isinstance(users, list) or not all(isinstance(user, str) for user in users)
               for users in distribution.values()):
            fail("共通の知識の配布先は plugin 名の一覧で書く")
    problems = []
    for identity in entries:
        if identity[0] not in selected:
            continue
        topics = None if distribution is None else {
            topic for topic, users in distribution.items() if identity[0] in users
        }
        problems.extend(validate_package(repository, identity, name, license_text, topics))
    validate_independence(repository, entries, selected)
    if problems:
        fail(f"知識の配置: {len(problems)} 件が不合格\n" + "\n".join(problems))
    print(f"配布契約: {len(selected)} plugin 合格")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("repository", type=Path)
    parser.add_argument("--check-knowledge-placement", action="store_true", help="知識を使う公開 skill を検査する")
    parser.add_argument("--plugin", action="append", metavar="名前", help="配布物の検査対象を選ぶ（複数指定可）")
    args = parser.parse_args()
    try:
        validate_repository(args.repository, check_knowledge_placement=args.check_knowledge_placement,
                            plugins=args.plugin)
    except (ValueError, OSError, SyntaxError) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        raise SystemExit(1) from error


if __name__ == "__main__":
    main()
