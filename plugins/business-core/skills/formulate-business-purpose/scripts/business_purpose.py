#!/usr/bin/env python3
"""業務の目的の資料が、業務領域ID を宣言した業務領域のディレクトリに置かれ、表題の下の説明と、ひな形の固定の節をすべて持つかを判定する。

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
from sections import parse, section_problems

TEMPLATES = [Path(__file__).resolve().parents[1] / "assets/templates/business-purpose.md"]


def introduction_problems(text):
    """だれが何をできるようになる業務かは、見出しを持たないので、ひな形との照合では抜けが見つからない。"""
    titles = [section for section in parse(text).children if section.level == 1]
    if len(titles) != 1:
        yield 1, f"表題（`# <業務領域の名前>の業務の目的`）が {len(titles)} 個ある（一つだけ置く）"
    elif not titles[0].body:
        yield titles[0].line, "表題の下に、だれが何をできるようになる業務かの説明が無い"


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
    problems += [f"{path}:{line}: {issue}" for line, issue in [*introduction_problems(text), *section_problems(TEMPLATES, text)]]
    for problem in problems:
        print(problem, file=sys.stderr)
    return 1 if problems else 0


if __name__ == "__main__":
    raise SystemExit(main())
