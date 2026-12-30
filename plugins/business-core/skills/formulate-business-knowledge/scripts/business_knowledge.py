#!/usr/bin/env python3
"""業務知識の固定の節とその順、BDD の番号、Gherkin、資料への参照、状態が移るきっかけ、置き場と業務領域ID を照合する。"""

from __future__ import annotations

import json
import re
import sys
from dataclasses import dataclass
from pathlib import Path

INTERNAL = Path(__file__).resolve().parents[3] / "internal"
sys.path[:0] = [str(INTERNAL / "bdd/scripts"), str(INTERNAL / "document-consistency/scripts"), str(INTERNAL.parent / "scripts")]
from bdd_format import (
    bdd_key,
    domain_problem,
    document_bdd_counts,
    heading_pattern,
    number_problem,
    readme_declaration,
    scenario_step_problem,
    scenarios,
)
from markdown_text import local_reference, split_fences
from section_order import section_order_problems
from sections import section_problems


TEMPLATE = Path(__file__).resolve().parents[1] / "assets/templates/business-knowledge.md"
HTML_COMMENT = re.compile(r"<!--.*?(?:-->|\Z)", re.DOTALL)
SCENARIO_HEADING = heading_pattern(3)
STATE_FORK = re.compile(r"^state\s+(\S+)\s+<<\w+>>$")
TRANSITION = re.compile(r"^(\[\*\]|[^\s:]+)\s*-->\s*(\[\*\]|[^\s:]+)\s*(?::\s*(.*))?$")
LINK = re.compile(r"(?<!!)\[([^\]]+)\]\(([^)\s]+)\)")


@dataclass
class Problem:
    path: str
    detail: str
    howto: str

    def emit(self) -> str:
        return json.dumps(self.__dict__, ensure_ascii=False)


def check_scenarios(path, prose, fences, domains, problems):
    numbers = {}
    owned_blocks = set()
    for number, heading, _, blocks in scenarios(prose, fences):
        where = f"{path}.line[{number + 1}]"
        owned_blocks.update(map(id, blocks))
        match = SCENARIO_HEADING.match(heading)
        if not match:
            problems.append(Problem(where, "業務シナリオの見出しが BDD-<業務領域>-<番号> の ID を持っていない",
                                    "### [BDD-<業務領域>-<3桁以上の番号>] <確かめる決まり> と書く"))
        elif issue := number_problem(match[1], numbers, number + 1, "業務シナリオ", names=domains):
            problems.append(Problem(where, issue, "宣言した業務領域ID を使い、番号は1以上、3桁以上で、領域の中で一意にする"))
        if issue := scenario_step_problem(blocks):
            problems.append(Problem(f"{where}.Gherkin", issue, "Given、When、Then をこの順に書き、Given と Then の二つ目からの事実は And で一行に一つずつ書く"))
    for number, language, body in fences:
        if language == "gherkin" and id(body) not in owned_blocks:
            problems.append(Problem(f"{path}.line[{number + 1}]", "Gherkin ブロックに対応する BDD ID が無い",
                                    "ブロックの上のシナリオに BDD-<業務領域>-<番号> の ID を付ける"))


def check_state_diagrams(path, fences, problems):
    """状態遷移図で、状態の間の移りにきっかけがあるかを見る。"""
    for number, language, body in fences:
        lines = [(number + offset, line.strip()) for offset, line in enumerate(body, 2)]
        if language != "mermaid" or not any(line.startswith("stateDiagram") for _, line in lines):
            continue
        forks = {match[1] for _, line in lines if (match := STATE_FORK.match(line))}
        for line_number, line in lines:
            if (match := TRANSITION.match(line)) and "[*]" not in match.groups()[:2] and match[1] not in forks and not match[3]:
                problems.append(Problem(f"{path}.line[{line_number}]", "状態の移りにきっかけが無い",
                                        "矢印に、移るきっかけの操作か出来事を書く"))


def check_links(path, prose, problems, unverified, sources):
    seen_missing = set()
    for number, line in prose:
        where = f"{path}.line[{number + 1}]"
        for label, link in LINK.findall(line):
            target = local_reference(path, link)
            if not label.startswith("BDD-"):
                if target and target.suffix.lower() == ".md" and target not in seen_missing and not target.is_file():
                    seen_missing.add(target)
                    unverified.append({"unverified": str(target), "detail": f"{path} が指す資料がまだ無い"})
                continue
            key = bdd_key(label)
            if target is None or key is None:
                problems.append(Problem(where, "BDD の参照に資料と有効な ID が必要",
                                        "参照を [BDD の ID](資料への相対パス) とする"))
                continue
            counts = document_bdd_counts(target, sources)
            if counts is None:
                if target not in seen_missing:
                    seen_missing.add(target)
                    unverified.append({"unverified": str(target), "detail": f"{label} を照合する資料が読めない"})
            elif key not in counts:
                problems.append(Problem(where, f"参照した資料に {label} が無い", "リンク先の資料にある BDD の番号を書く"))
            elif counts[key] > 1:
                problems.append(Problem(where, f"参照した資料で {label} が重複している", "資料内の番号を一意にする"))


def check_promise_domain(path, prose, domains, problems):
    """業務の約束を指すなら、この資料と同じ業務領域の業務の約束を一つは指しているかを見る。"""
    found = {}
    for number, line in prose:
        for _, link in LINK.findall(line):
            target = local_reference(path, link)
            if target and target.name.endswith("業務の約束.md") and target.is_file():
                found.setdefault(target, (number + 1, readme_declaration(target)[1]))
    if found and not any(len(promise) == 1 and promise == domains for _, promise in found.values()):
        target, (number, promise) = next(iter(found.items()))
        names = ["、".join(sorted(words)) or "宣言が無い" for words in (domains, promise)]
        problems.append(Problem(f"{path}.line[{number}]",
                                f"業務の約束と業務領域ID が一致しない（この資料: {names[0]}、{target.name}: {names[1]}）",
                                "業務知識と、それが指す業務の約束を、同じ業務領域のディレクトリに置く"))


def check_document(path, text, problems, unverified, sources):
    domains = readme_declaration(path)[1]
    if issue := domain_problem(path, text):
        problems.append(Problem(str(path), issue, "業務の約束、業務知識、永続化は業務領域のディレクトリに置き、業務領域ID はその README.md に一度だけ宣言する"))
    for line, issue in section_problems([TEMPLATE], text):
        problems.append(Problem(f"{path}.line[{line}]", issue, "固定の節は名前を変えずにすべて残し、真ん中の節を一つ以上置く"))
    for line, issue, howto in section_order_problems(TEMPLATE, text):
        problems.append(Problem(f"{path}.line[{line}]", issue, howto))
    text = HTML_COMMENT.sub(lambda match: "\n" * match[0].count("\n"), text)
    prose, fences = split_fences(text.splitlines())
    check_scenarios(path, prose, fences, domains, problems)
    check_state_diagrams(path, fences, problems)
    check_links(path, prose, problems, unverified, sources)
    check_promise_domain(path, prose, domains, problems)


def read_all(paths: list[Path]) -> dict[Path, str] | None:
    texts: dict[Path, str] = {}
    for path in paths:
        try:
            texts[path] = path.read_text(encoding="utf-8")
        except OSError as error:
            print(json.dumps({"error": f"読めない: {path}: {error}"}, ensure_ascii=False))
            return None
    return texts


def main() -> int:
    command = sys.argv[1] if len(sys.argv) > 1 else ""
    if command not in {"check", "check-set"} or len(sys.argv) < 3 or (command == "check" and len(sys.argv) != 3):
        print(json.dumps({"error": "usage: business_knowledge.py check <保存した資料のパス> | check-set <照合する業務知識のパス>..."}, ensure_ascii=False))
        return 2
    paths = [Path(arg).resolve() for arg in sys.argv[2:]]
    texts = read_all(paths)
    if texts is None:
        return 2
    problems: list[Problem] = []
    unverified: list[dict] = []
    sources = {}
    for path, text in texts.items():
        check_document(path, text, problems, unverified, sources)
    for problem in problems:
        print(problem.emit())
    for item in unverified:
        print(json.dumps(item, ensure_ascii=False))
    status = "ng" if problems else "ok"
    if command == "check":
        print(json.dumps({"status": status, "subject": str(paths[0]), "problems": len(problems), "unverified": len(unverified)}, ensure_ascii=False))
    else:
        print(json.dumps({"status": status, "documents": len(paths), "problems": len(problems), "unverified": len(unverified)}, ensure_ascii=False))
    return 1 if problems else 0


if __name__ == "__main__":
    raise SystemExit(main())
