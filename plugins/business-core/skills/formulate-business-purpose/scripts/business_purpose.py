#!/usr/bin/env python3
"""業務の目的の資料が、業務領域ID を宣言した業務領域のディレクトリに置かれているかを判定する。

使い方: python3 -I business_purpose.py check <保存した資料のパス>
宣言は、業務領域のディレクトリの README.md から読む。
違反があれば終了コード 1、資料を読めなければ 2。
"""

import argparse
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "internal/knowledge/scripts"))
from bdd_format import domain_problem


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("command", choices=["check"])
    parser.add_argument("document", type=Path)
    args = parser.parse_args()
    path = args.document.resolve()
    try:
        problem = domain_problem(path, path.read_text(encoding="utf-8"))
    except (OSError, UnicodeError) as error:
        print(f"{path}: 資料を読めない: {error}", file=sys.stderr)
        return 2
    if problem:
        print(f"{path}: {problem}", file=sys.stderr)
    return 1 if problem else 0


if __name__ == "__main__":
    raise SystemExit(main())
