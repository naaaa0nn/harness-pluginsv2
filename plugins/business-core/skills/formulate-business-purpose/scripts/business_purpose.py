#!/usr/bin/env python3
"""業務の目的の資料が、業務領域ID を宣言した業務領域のディレクトリに置かれ、ひな形の固定節をすべて持つかを判定する。

使い方: python3 -I business_purpose.py check <保存した資料のパス>
宣言は、業務領域のディレクトリの README.md から読む。
違反があれば終了コード 1、資料を読めなければ 2。
"""

import argparse
import sys
from pathlib import Path

sys.dont_write_bytecode = True
INTERNAL = Path(__file__).resolve().parents[3] / "internal"
sys.path[:0] = [str(INTERNAL / "bdd/scripts"), str(INTERNAL / "document-consistency/scripts")]
from bdd_format import domain_problem
from sections import section_problems

TEMPLATES = [Path(__file__).resolve().parents[1] / "assets/templates/business-purpose.md"]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("command", choices=["check"])
    parser.add_argument("document", type=Path)
    args = parser.parse_args()
    path = args.document.resolve()
    try:
        text = path.read_text(encoding="utf-8")
    except (OSError, UnicodeError) as error:
        print(f"{path}: 資料を読めない: {error}", file=sys.stderr)
        return 2
    problems = [f"{path}: {problem}"] if (problem := domain_problem(path, text)) else []
    problems += [f"{path}:{line}: {issue}" for line, issue in section_problems(TEMPLATES, text)]
    for problem in problems:
        print(problem, file=sys.stderr)
    return 1 if problems else 0


if __name__ == "__main__":
    raise SystemExit(main())
