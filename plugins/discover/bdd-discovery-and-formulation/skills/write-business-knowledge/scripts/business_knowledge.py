#!/usr/bin/env python3
"""業務知識の資料内の番号、Gherkin、資料への明示的な参照を照合する。"""

from __future__ import annotations

import json
import re
import sys
from dataclasses import dataclass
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
SCENARIO_HEADING = heading_pattern(2)
INVARIANT_ID = re.compile(r"^#{1,6}\s+状態不変条件([0-9]+)(?=\s|$)")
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
                                    "## [BDD-<業務領域>-<3桁以上の番号>] <業務結果> と書く"))
        elif issue := number_problem(match[1], numbers, number + 1, "業務シナリオ", domains=domains):
            problems.append(Problem(where, issue, "宣言した業務領域ID を使い、番号は1以上、3桁以上で、領域の中で一意にする"))
        if issue := scenario_step_problem(blocks):
            problems.append(Problem(f"{where}.Gherkin", issue, "Given、When、Then をこの順に書き、Given と Then の二つ目からの事実は And で一行に一つずつ書く"))
    for number, language, body in fences:
        if language == "gherkin" and id(body) not in owned_blocks:
            problems.append(Problem(f"{path}.line[{number + 1}]", "Gherkin ブロックに対応する BDD ID が無い",
                                    "ブロックの上のシナリオに BDD-<業務領域>-<番号> の ID を付ける"))


def check_invariant_numbers(path, prose, problems):
    numbers = {}
    for number, line in prose:
        match = INVARIANT_ID.match(line)
        if not match:
            continue
        key = match[1].lstrip("0")
        where = f"{path}.line[{number + 1}]"
        if not key:
            problems.append(Problem(where, "状態不変条件の番号が 0 である", "番号を1以上にする"))
        elif key in numbers:
            problems.append(Problem(where, f"状態不変条件の番号が {numbers[key]} 行目と重複している",
                                    "番号を資料の中で一意にする"))
        else:
            numbers[key] = number + 1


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


def check_document(path, text, problems, unverified, sources):
    domains = declared_domains(path, text)
    text = HTML_COMMENT.sub(lambda match: "\n" * match[0].count("\n"), text)
    prose, fences = split_fences(text.splitlines())
    check_scenarios(path, prose, fences, domains, problems)
    check_invariant_numbers(path, prose, problems)
    check_links(path, prose, problems, unverified, sources)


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
