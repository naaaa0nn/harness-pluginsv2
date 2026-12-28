#!/usr/bin/env python3
"""業務連携の固定の節とその順、名前と置き場、BDD の番号、Gherkin、リンクで指定した BDD、シーケンス図を照合する。

使い方:
  python3 -I business_collaboration.py check <保存した資料のパス>
  python3 -I business_collaboration.py check-names <資料のディレクトリ>...
check-names は、業務連携の名前を、ほかの資料か業務領域も使っていないかを判定する。
BDD の ID を持つ資料のディレクトリをすべて渡す。
違反があれば終了コード 1、資料かディレクトリを読めなければ 2。
"""

import argparse
import re
import sys
from pathlib import Path

sys.dont_write_bytecode = True
INTERNAL = Path(__file__).resolve().parents[3] / "internal"
sys.path[:0] = [str(INTERNAL / "bdd/scripts"), str(INTERNAL / "document-consistency/scripts")]
sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "scripts"))
from bdd_format import (
    bdd_key,
    document_bdd_counts,
    heading_pattern,
    number_problem,
    own_name_problems,
    own_names,
    scenario_step_problem,
    scenarios,
)
from bdd_ids import check_names
from business_sequence_diagram import business_sequence_problems
from markdown_text import local_reference, split_fences
from section_order import section_order_problems
from sections import section_problems


TEMPLATE = Path(__file__).resolve().parents[1] / "assets/templates/business-collaboration.md"
SCENARIO_HEADING = heading_pattern(3)
HTML_COMMENT = re.compile(r"<!--.*?(?:-->|\Z)", re.DOTALL)
BDD_LINK = re.compile(r"(?<!!)\[(BDD-[^\]]+)\]\(([^)\s]+)\)")


def check_scenarios(prose, fences, names):
    numbers = {}
    owned_blocks = set()
    for number, heading, _, blocks in scenarios(prose, fences):
        line = number + 1
        owned_blocks.update(map(id, blocks))
        match = SCENARIO_HEADING.match(heading)
        if not match:
            yield line, "業務連携の BDD の見出しは ### [BDD-<業務連携>-<番号>] <取り決めの結果> と書く"
        elif issue := number_problem(match[1], numbers, line, names=names, owner="業務連携"):
            yield line, issue
        if issue := scenario_step_problem(blocks):
            yield line, issue

    for number, language, body in fences:
        if language == "gherkin" and id(body) not in owned_blocks:
            yield number + 1, "Gherkin ブロックに対応する BDD ID が無い"


def check_references(path, prose):
    sources = {}
    for number, line in prose:
        for identifier, link in BDD_LINK.findall(line):
            target = local_reference(path, link)
            key = bdd_key(identifier)
            if target is None or key is None:
                yield number + 1, "BDD の参照にローカル資料と有効な ID が必要"
                continue
            counts = document_bdd_counts(target, sources)
            if counts is None:
                yield number + 1, f"{identifier} の参照先を読めない: {target}"
            elif key not in counts:
                yield number + 1, f"参照した資料に {identifier} が無い: {target}"
            elif counts[key] > 1:
                yield number + 1, f"参照した資料で {identifier} が重複している: {target}"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("check").add_argument("document", type=Path)
    commands.add_parser("check-names").add_argument("directories", type=Path, nargs="+")
    args = parser.parse_args()
    if args.command == "check-names":
        return check_names(parser, args.directories, "業務連携")
    path = args.document.resolve()
    try:
        source = path.read_text(encoding="utf-8")
    except (OSError, UnicodeError) as error:
        print(f"{path}: 資料を読めない: {error}", file=sys.stderr)
        return 2

    source = HTML_COMMENT.sub(lambda match: "\n" * match[0].count("\n"), source)
    prose, fences = split_fences(source.splitlines())
    names = own_names(source, "業務連携")
    order = [(line, f"{issue}（{howto}）") for line, issue, howto in section_order_problems(TEMPLATE, source)]
    issues = sorted([*section_problems([TEMPLATE], source), *order, *own_name_problems(path, source, "業務連携"), *check_scenarios(prose, fences, names), *check_references(path, prose), *business_sequence_problems(prose, fences)])
    for line, message in issues:
        print(f"{path}:{line}: {message}", file=sys.stderr)
    return 1 if issues else 0


if __name__ == "__main__":
    raise SystemExit(main())
