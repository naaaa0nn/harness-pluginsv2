#!/usr/bin/env python3
"""機能の一枚に、約束から戻し方と確かめ方までがそろっているかを検査する。

見るもの: 四つの固定の見出しと中身、「壊れたら」の表の空の升と「確かめ方」の形、リンク先のファイルと見出し、番号、
テンプレートの欄の残り、シーケンス図の相手と、全体の一枚の部品との一致。
壊れ方の書き落とし、対策が効くか、目標の値が妥当かは見ない。
違反があれば終了コード 1、資料を読めなければ 2。
"""

import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "scripts"))
from design_page import (CHECKED, FAILURES, FEATURES, OPEN, SYSTEM, Components, failure_tables, link_problems, main,  # noqa: E402
                         notes, number_problems, page_problems)

SECTIONS = ("約束すること", FAILURES, CHECKED, OPEN)


def check(path):
    system = path.parent.parent / SYSTEM
    components = Components(system) if path.parent.name == FEATURES and system.is_file() else None
    found = [*page_problems(path, SECTIONS, components), *link_problems(path), *number_problems(path)]
    if not failure_tables(path):
        found.append((1, "「壊れたら」の表が無い"))
    return [(path, *problem) for problem in sorted(found)], list(notes(path, components))


if __name__ == "__main__":
    sys.exit(main(__doc__, "機能の一枚", check))
