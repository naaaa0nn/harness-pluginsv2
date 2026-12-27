#!/usr/bin/env python3
"""形式検証の資料が、設計で起きうる失敗を漏れなく扱い、モデルと対応しているかを判定する。

使い方: python3 -I formal_verification.py check <一式のディレクトリ>
資料の形とモデルとの対応は、internal/formal-model の verification_record.py が判定する。
加えて、形式検証/ の隣の 全体.md と 機能/ の一枚にある「起きること」の表について、次を判定する。
  どの行にも「確かめ方」がある（見出しへのリンクか、「確かめていない。」で始まる文）。
  その一枚が、検証の記録の「確かめる決まり」か「対象の決まり」から、どこかでリンクされている。
違反があれば終了コード 1、ディレクトリか資料を読めなければ 2。
"""

import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "scripts"))
from design_page import FEATURES, SYSTEM, check_problem, failure_rows, links, local, resolve  # noqa: E402
from verification_record import main  # noqa: E402


def unlisted(document, subjects):
    linked = {resolve(document, raw)[0] for text in subjects for raw in links(text) if local(raw)}
    place = document.parent.parent
    for path in [place / SYSTEM, *sorted((place / FEATURES).glob("*.md"))]:
        rows = list(failure_rows(path)) if path.is_file() else []
        for _, name, cell in rows:
            if check_problem(cell):
                yield path, name
        if rows and path.resolve() not in linked:
            yield path, "壊れ方の全部"


if __name__ == "__main__":
    raise SystemExit(main(__doc__, unlisted))
