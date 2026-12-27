#!/usr/bin/env python3
"""ユースケースの固定節、関わる目的の参照形式とリンク先、名前と置き場、BDD、シーケンス図を照合する。

使い方:
  python3 -I use_case.py check <保存した資料のパス>
  python3 -I use_case.py check-names <資料のディレクトリ>...
check-names は、ユースケースの名前を、ほかのユースケース、業務連携、業務領域も使っていないかを判定する。
業務領域、業務連携、ユースケースの資料のディレクトリをすべて渡す。
違反があれば終了コード 1、資料かディレクトリを読めなければ 2。
"""

import argparse
import re
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "internal/knowledge/scripts"))
from bdd_format import (
    bdd_key,
    document_bdd_counts,
    heading_pattern,
    local_reference,
    number_problem,
    own_name_problems,
    own_names,
    scenario_step_problem,
    scenarios,
    split_fences,
)
from bdd_ids import check_names
from sections import name_of, not_applicable, parse, section_problems


TEMPLATES = [Path(__file__).resolve().parents[1] / "assets/templates/user-journey-bdd.md"]
HTML_COMMENT = re.compile(r"<!--.*?(?:-->|\Z)", re.DOTALL)
SCENARIO_HEADING = heading_pattern(3)
BDD_ID = re.compile(r"BDD-[A-Z][A-Z0-9-]*-\d+")
BRANCH = re.compile(r"(?:alt|else|opt|critical|break)\b")
PARTICIPANT = re.compile(r"^(?:create\s+)?(?:actor|participant)\s+(\S+?)(?:\s+as\s+.+)?$")
MESSAGE = re.compile(r"^(\w+?)\s*(?:<<)?--?(?:>>|>|x|\))[+-]?\s*(\w+)\s*:\s*\S")
BDD_LINK = re.compile(r"(?<!!)\[(BDD-[^\]]+)\]\(([^)\s]+)\)")
PURPOSE_REFERENCE = re.compile(r"目的[1-9][0-9]*[ \u3000]+[^\s」\]<]")
PURPOSE_LINK = re.compile(r"(?<!!)\[(目的[1-9][0-9]*)[ \u3000]+([^\]]+)\]\(([^)\s]+)\)")
# 目的を書いた所。見出しか、表の最初の欄である。
PURPOSE_ENTRY = re.compile(r"^(?:#{1,6}|\|)\s+(目的[1-9][0-9]*)[ \u3000]+([^|]*[^|\s])", re.MULTILINE)
OPEN_PURPOSE = re.compile(r"(?:未決|資料なし)(?:\*\*)?。\s*[^\s<]")


def purpose_problems(text):
    document = parse(text, {"関わる目的"})
    for title in document.children:
        for section in title.children:
            if name_of(section) != "目的と達成条件":
                continue
            if not_applicable(section) and not section.labels:
                yield section.line, "関わる目的が無い場合は「関わる目的」に未決の一件を書く"
            for field in section.labels:
                value = " ".join(line for _, line in field.body)
                if PURPOSE_REFERENCE.search(value) or OPEN_PURPOSE.search(value):
                    continue
                yield field.line, "関わる目的には業務の目的の番号と名前を示す。目的を書いた資料が無ければ「資料なし。」に続けて目的と根拠を、目的が見つからないときは「未決。」に続けて一件を書く"


def purpose_link_problems(path, text, prose):
    """リンクした目的が、リンク先の資料か、この資料の中にあることを確かめる。外部の URI は開かない。"""
    for number, line in prose:
        for identifier, name, link in PURPOSE_LINK.findall(line):
            target = path if link.startswith("#") else local_reference(path, link)
            if target is None:
                continue
            try:
                source = text if target == path else HTML_COMMENT.sub("", target.read_text(encoding="utf-8"))
            except (OSError, UnicodeError):
                yield number + 1, f"{identifier} の参照先を読めない: {target}"
                continue
            if (identifier, name.strip()) not in PURPOSE_ENTRY.findall(source):
                yield number + 1, f"{identifier}「{name}」が参照先に無い: {target}"


def scenario_problems(prose, fences, names):
    numbers = {}
    owned_blocks = set()
    for number, heading, _, blocks in scenarios(prose, fences):
        line = number + 1
        owned_blocks.update(map(id, blocks))
        match = SCENARIO_HEADING.match(heading)
        if not match:
            yield line, "場面の見出しを ### [BDD-<ユースケース>-<番号>] <場面名> と書く"
        elif issue := number_problem(match[1], numbers, line, names=names, owner="ユースケース"):
            yield line, issue
        if issue := scenario_step_problem(blocks):
            yield line, issue

    for number, language, body in fences:
        if language == "gherkin" and id(body) not in owned_blocks:
            yield number + 1, "Gherkin ブロックに対応する BDD-<ユースケース>-<番号> の ID が無い"


def reference_problems(path, prose):
    sources = {}
    for number, line in prose:
        for identifier, link in BDD_LINK.findall(line):
            key = bdd_key(identifier)
            target = local_reference(path, link)
            if key is None or target is None:
                yield number + 1, f"{identifier} の参照にローカルの資料と有効な BDD ID が必要"
                continue
            counts = document_bdd_counts(target, sources)
            if counts is None:
                yield number + 1, f"{identifier} の参照先を読めない: {target}"
            elif counts[key] != 1:
                yield number + 1, f"{identifier} が参照先に一件だけ必要: {target}（{counts[key]}件）"


def sequence_problems(prose, fences):
    """宣言の無い名前は、描画では黙って別の人として増えるので、図と本文を照合する。"""
    owned = {bdd_key(match[1]) for _, line in prose if (match := SCENARIO_HEADING.match(line))}
    for number, language, body in fences:
        lines = [(number + offset, line.strip()) for offset, line in enumerate(body, 2)]
        if language != "mermaid" or not any(line == "sequenceDiagram" for _, line in lines):
            continue
        declared, used, pointed = {}, set(), False
        for line_number, line in lines:
            if BRANCH.match(line):
                yield line_number, "シーケンス図に分岐がある。結末ごとに図を分ける"
            if match := PARTICIPANT.match(line):
                declared[match[1]] = line_number
            elif match := MESSAGE.match(line):
                for name in match.groups():
                    used.add(name)
                    if name not in declared:
                        yield line_number, f"シーケンス図の {name} が actor にも participant にも宣言されていない"
            for identifier in BDD_ID.findall(line):
                pointed = True
                if bdd_key(identifier) not in owned:
                    yield line_number, f"シーケンス図の {identifier} がこの資料の場面に無い"
        for name, line_number in declared.items():
            if name not in used:
                yield line_number, f"シーケンス図の {name} が誰ともやりとりしていない"
        if not pointed:
            yield number + 1, "シーケンス図に、結果が分かる場面の BDD の ID が無い"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("check").add_argument("document", type=Path)
    commands.add_parser("check-names").add_argument("directories", type=Path, nargs="+")
    args = parser.parse_args()
    if args.command == "check-names":
        return check_names(parser, args.directories, "ユースケース")
    path = args.document.resolve()
    try:
        text = path.read_text(encoding="utf-8")
    except (OSError, UnicodeError) as error:
        parser.exit(2, f"資料を読めない: {path}: {error}\n")

    text = HTML_COMMENT.sub(lambda match: "\n" * match[0].count("\n"), text)
    prose, fences = split_fences(text.splitlines())
    problems = [
        *section_problems(TEMPLATES, text),
        *purpose_problems(text),
        *purpose_link_problems(path, text, prose),
        *own_name_problems(path, text, "ユースケース"),
        *scenario_problems(prose, fences, own_names(text, "ユースケース")),
        *reference_problems(path, prose),
        *sequence_problems(prose, fences),
    ]
    for line, issue in sorted(problems):
        print(f"{path}:{line}: {issue}", file=sys.stderr)
    return 1 if problems else 0


if __name__ == "__main__":
    raise SystemExit(main())
