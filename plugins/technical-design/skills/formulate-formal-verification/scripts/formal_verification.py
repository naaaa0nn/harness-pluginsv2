#!/usr/bin/env python3
"""形式検証の資料が、設計で起きうる失敗を漏れなく扱い、モデルと対応しているかを判定する。

使い方: python3 -I formal_verification.py check <資料のディレクトリ>
資料の形とモデルとの対応は、internal/formal-model の verification_record.py が判定する。
加えて、一つ上のディレクトリのソフトウェアアーキテクチャの「壊れ方」にある FAIL-<番号> が、
検証の記録の「確かめる決まり」か「対象の決まり」に、「壊れ方」へのリンクと番号の両方で挙がっているかを判定する。
検証を省いた失敗には、引き受けた人と日と理由、残る損があるかも見る。
違反があれば終了コード 1、ディレクトリか資料を読めなければ 2。
"""

import re
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "internal/formal-model/scripts"))
from verification_record import main, parts, prose, targets

FAILURES = "壊れ方"
FAILURE = re.compile(r"\bFAIL-[0-9]+\b")


def unlisted(document, subjects):
    listed = {(source, name) for text in subjects for source, fragment in targets(document, text) if fragment == FAILURES
              for name in FAILURE.findall(text)}
    for path in sorted(document.parent.parent.glob("*.md")):
        for _, title, inner in parts(prose(path), 2):
            if title == FAILURES:
                rows = [line.lstrip().split("|")[1] for _, line in inner if line.lstrip().startswith("|")]
                for name in dict.fromkeys(name for row in rows for name in FAILURE.findall(row)):
                    if (path.resolve(), name) not in listed:
                        yield path, name


if __name__ == "__main__":
    raise SystemExit(main(__doc__, unlisted, may_omit=True))
