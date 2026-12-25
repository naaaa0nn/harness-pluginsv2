#!/usr/bin/env python3
"""業務連携の BDD を番号で特定でき、シナリオとして読め、シーケンス図と食い違わないかを確かめる。"""

import argparse
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "internal/knowledge/scripts"))
sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "scripts"))
from bdd_format import (
    bdd_key,
    declared_domains,
    document_bdd_counts,
    heading_pattern,
    local_reference,
    number_problem,
    scenario_step_problem,
    scenarios,
    split_fences,
)
from sequence_diagram import sequence_problems


SCENARIO_HEADING = heading_pattern(2)
HTML_COMMENT = re.compile(r"<!--.*?(?:-->|\Z)", re.DOTALL)
BDD_LINK = re.compile(r"(?<!!)\[(BDD-[^\]]+)\]\(([^)\s]+)\)")


def check_scenarios(prose, fences, domains):
    numbers = {}
    owned_blocks = set()
    for number, heading, _, blocks in scenarios(prose, fences):
        line = number + 1
        owned_blocks.update(map(id, blocks))
        match = SCENARIO_HEADING.match(heading)
        if not match:
            yield line, "業務連携の BDD の見出しは ## [BDD-<業務領域>-<番号>] <取り決めの結果> と書く"
        elif issue := number_problem(match[1], numbers, line, domains=domains):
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
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=["check"])
    parser.add_argument("document", type=Path)
    args = parser.parse_args()
    path = args.document.resolve()
    try:
        source = path.read_text(encoding="utf-8")
    except (OSError, UnicodeError) as error:
        print(f"{path}: 資料を読めない: {error}", file=sys.stderr)
        return 2

    source = HTML_COMMENT.sub(lambda match: "\n" * match[0].count("\n"), source)
    prose, fences = split_fences(source.splitlines())
    domains = declared_domains(path, source)
    issues = sorted([*check_scenarios(prose, fences, domains), *check_references(path, prose), *sequence_problems(prose, fences)])
    for line, message in issues:
        print(f"{path}:{line}: {message}", file=sys.stderr)
    return 1 if issues else 0


if __name__ == "__main__":
    raise SystemExit(main())
