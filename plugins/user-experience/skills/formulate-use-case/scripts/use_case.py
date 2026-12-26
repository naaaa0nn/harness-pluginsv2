#!/usr/bin/env python3
"""ユースケースの名前、BDD の番号、Gherkin、リンクで指定した BDD、シーケンス図を照合する。

使い方:
  python3 -I use_case.py check <保存した資料のパス>
  python3 -I use_case.py check-names <資料のディレクトリ>...
check-names は、ユースケースの名前を、ほかのユースケースか業務領域も使っていないかを判定する。
業務領域の資料とユースケースの資料のディレクトリをすべて渡す。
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
    domain_lines,
    heading_pattern,
    local_reference,
    number_problem,
    scenario_step_problem,
    scenarios,
    split_fences,
    use_case_lines,
)
from bdd_ids import definitions, name_overlaps


HTML_COMMENT = re.compile(r"<!--.*?(?:-->|\Z)", re.DOTALL)
SCENARIO_HEADING = heading_pattern(3)
BDD_ID = re.compile(r"BDD-[A-Z][A-Z0-9-]*-\d+")
PARTICIPANT = re.compile(r"^(?:create\s+)?(?:actor|participant)\s+(\S+?)(?:\s+as\s+.+)?$")
MESSAGE = re.compile(r"^(\w+?)\s*(?:<<)?--?(?:>>|>|x|\))[+-]?\s*(\w+)\s*:\s*\S")
BDD_LINK = re.compile(r"(?<!!)\[(BDD-[^\]]+)\]\(([^)\s]+)\)")


def name_problems(text):
    """ユースケースは業務領域に属さないので、自分の名前だけを宣言する。"""
    names = use_case_lines(text)
    if len(names) != 1:
        yield 1, "ユースケースID の宣言が一つ必要（表題の下に「ユースケースID: `<語>`」の行を置く）"
    if domain_lines(text):
        yield 1, "ユースケースに業務領域ID を宣言している（自分の名前を ユースケースID で宣言する）"


def scenario_problems(prose, fences, names):
    numbers = {}
    owned_blocks = set()
    for number, heading, _, blocks in scenarios(prose, fences):
        line = number + 1
        owned_blocks.update(map(id, blocks))
        match = SCENARIO_HEADING.match(heading)
        if not match:
            yield line, "場面の見出しを ### [BDD-<ユースケース>-<番号>] <場面名> と書く"
        elif len(names) == 1 and (issue := number_problem(match[1], numbers, line, domains=names, owner="ユースケース")):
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


def check_names(parser, roots):
    for root in roots:
        if not root.is_dir():
            parser.exit(2, f"ディレクトリが無い: {root}\n")
    try:
        _, declared, cases, _ = definitions(roots)
    except (OSError, UnicodeError) as error:
        parser.exit(2, f"読めない: {error}\n")
    if not cases:
        parser.exit(2, f"ユースケースID を宣言した資料が無い: {' '.join(map(str, roots))}\n")
    overlaps = [(word, places) for word, places in name_overlaps(declared, cases) if word in cases]
    for word, places in overlaps:
        print(f"ユースケースの名前 {word} が重なっている: {' '.join(map(str, places))}", file=sys.stderr)
    return 1 if overlaps else 0


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("check").add_argument("document", type=Path)
    commands.add_parser("check-names").add_argument("directories", type=Path, nargs="+")
    args = parser.parse_args()
    if args.command == "check-names":
        return check_names(parser, args.directories)
    path = args.document.resolve()
    try:
        text = path.read_text(encoding="utf-8")
    except (OSError, UnicodeError) as error:
        parser.exit(2, f"資料を読めない: {path}: {error}\n")

    text = HTML_COMMENT.sub(lambda match: "\n" * match[0].count("\n"), text)
    prose, fences = split_fences(text.splitlines())
    problems = [*name_problems(text), *scenario_problems(prose, fences, use_case_lines(text)), *reference_problems(path, prose), *sequence_problems(prose, fences)]
    for line, issue in sorted(problems):
        print(f"{path}:{line}: {issue}", file=sys.stderr)
    return 1 if problems else 0


if __name__ == "__main__":
    raise SystemExit(main())
