#!/usr/bin/env python3
"""ユースケースの BDD の番号、Gherkin、リンクで指定した BDD を照合する。"""

import argparse
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "internal/knowledge/scripts"))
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


HTML_COMMENT = re.compile(r"<!--.*?(?:-->|\Z)", re.DOTALL)
SCENARIO_HEADING = heading_pattern(3)
BDD_LINK = re.compile(r"(?<!!)\[(BDD-[^\]]+)\]\(([^)\s]+)\)")


def scenario_problems(prose, fences, domains):
    numbers = {}
    owned_blocks = set()
    for number, heading, _, blocks in scenarios(prose, fences):
        line = number + 1
        owned_blocks.update(map(id, blocks))
        match = SCENARIO_HEADING.match(heading)
        if not match:
            yield line, "場面の見出しを ### [BDD-<業務領域>-<番号>] <場面名> と書く"
        elif issue := number_problem(match[1], numbers, line, domains=domains):
            yield line, issue
        if issue := scenario_step_problem(blocks):
            yield line, issue

    for number, language, body in fences:
        if language == "gherkin" and id(body) not in owned_blocks:
            yield number + 1, "Gherkin ブロックに対応する BDD-<業務領域>-<番号> の ID が無い"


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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=["check"])
    parser.add_argument("document", type=Path)
    path = parser.parse_args().document.resolve()
    try:
        text = path.read_text(encoding="utf-8")
    except (OSError, UnicodeError) as error:
        parser.exit(2, f"資料を読めない: {path}: {error}\n")

    text = HTML_COMMENT.sub(lambda match: "\n" * match[0].count("\n"), text)
    prose, fences = split_fences(text.splitlines())
    domains = declared_domains(path, text)
    problems = [*scenario_problems(prose, fences, domains), *reference_problems(path, prose)]
    for line, issue in sorted(problems):
        print(f"{path}:{line}: {issue}", file=sys.stderr)
    return 1 if problems else 0


if __name__ == "__main__":
    raise SystemExit(main())
