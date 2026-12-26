#!/usr/bin/env python3
"""形式検証の資料が、業務の決まりを漏れなく扱い、モデルと対応しているかを判定する。

使い方: python3 -I formal_verification.py check <資料のディレクトリ>
資料の形とモデルとの対応は、internal/formal-model の verification_record.py が判定する。
加えて、一つ上のディレクトリの資料が定める状態不変条件、遷移制約、操作が重なったときの行、業務領域間の不変条件が、
「確かめる決まり」か「対象の決まり」からリンクされているかを判定する。
違反があれば終了コード 1、ディレクトリか資料を読めなければ 2。
"""

import re
import sys
from pathlib import Path

sys.dont_write_bytecode = True
INTERNAL = Path(__file__).resolve().parents[3] / "internal"
sys.path[:0] = [str(INTERNAL / "formal-model/scripts"), str(INTERNAL / "knowledge/scripts")]
from bdd_format import cells
from outcome_links import anchor
from verification_record import HEADING, main, parts, prose, targets

INVARIANT = re.compile(r"状態不変条件[0-9]+\u3000.*|遷移制約")
OVERLAP = ["判定に使った事実", "確定するまでに変わったとき", "BDD"]
BETWEEN = "業務領域間で満たす不変条件"


def rules(directory):
    """資料が定める決まりを (資料, アンカー, 名前) で返す。重なりの行は、BDD の見出しのアンカーで返す。"""
    for path in sorted(directory.glob("*.md")):
        lines = prose(path)
        titles = [match[2] for _, line in lines if (match := HEADING.match(line))]
        if path.name.endswith("の業務知識.md"):
            for title in titles:
                if INVARIANT.fullmatch(title):
                    yield path, anchor(title), title
        elif path.name.endswith("の永続化.md"):
            wanted, inside = [], False
            for _, line in lines:
                row = cells(line) if line.lstrip().startswith("|") else None
                if row == OVERLAP:
                    inside = True
                elif row is None:
                    inside = False
                elif inside:
                    wanted += re.findall(r"BDD-[A-Z-]+-[0-9]+", row[-1])
            for identifier in dict.fromkeys(wanted):
                title = next((title for title in titles if title.startswith(f"[{identifier}] ")), None)
                yield path, anchor(title) if title else None, identifier
        elif path.name.endswith("の業務連携.md"):
            for _, title, inner in parts(lines, 2):
                if title == BETWEEN:
                    for _, name, _ in parts(inner, 3):
                        yield path, anchor(name), name


def unlisted(document, subjects):
    linked = {target for text in subjects for target in targets(document, text)}
    for source, fragment, name in rules(document.parent.parent):
        if (source.resolve(), fragment) not in linked:
            yield source, name


if __name__ == "__main__":
    raise SystemExit(main(__doc__, unlisted))
