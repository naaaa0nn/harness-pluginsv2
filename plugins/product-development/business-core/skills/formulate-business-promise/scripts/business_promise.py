#!/usr/bin/env python3
"""業務の約束の資料が、業務領域ID を宣言した業務領域のディレクトリに置かれ、場面、約束の一文、手放したものを持つかを判定する。

使い方: python3 -I business_promise.py check <保存した資料のパス>
宣言は、業務領域のディレクトリの README.md から読む。
約束の一文と手放したものは、行の頭から太字で書き、句点で終わる文である。`<` を含む文は、ひな形のままとみなして数えない。
違反があれば終了コード 1、資料を読めなければ 2。
"""

import argparse
import re
import sys
from pathlib import Path

sys.dont_write_bytecode = True
INTERNAL = Path(__file__).resolve().parents[3] / "internal"
sys.path[:0] = [str(INTERNAL / "bdd/scripts"), str(INTERNAL / "document-consistency/scripts")]
from bdd_format import domain_problem
from sections import parse, section_problems

TEMPLATES = [Path(__file__).resolve().parents[1] / "assets/templates/business-promise.md"]
TITLE = "の業務の約束"
GIVEN_UP = "約束のために手放したもの"
OPEN = "未決事項"
STATEMENT = re.compile(r"\*\*[^*<]+。\*\*")


def statements(section):
    """行の頭から太字で言い切った文ごとに、行番号、文より前に本文があるか、次の文までに続きがあるかを返す。"""
    places = [index for index, (_, line) in enumerate(section.body) if STATEMENT.match(line)]
    for index, following in zip(places, [*places[1:], len(section.body)]):
        number, line = section.body[index]
        yield number, index > 0, bool(STATEMENT.sub("", line, count=1).strip()) or following > index + 1


def headings(section):
    for child in section.children:
        yield child
        yield from headings(child)


def promise_problems(text):
    # 太字の文を小見出しとして読ませず、本文として受け取る。
    titles = [section for section in parse(text, set()).children if section.level == 1]
    if len(titles) != 1:
        yield 1, f"表題（`# <業務領域の名前>{TITLE}`）が {len(titles)} 個ある（一つだけ置く）"
        return
    title = titles[0]
    if not title.title.endswith(TITLE) or title.title == TITLE:
        yield title.line, f"表題が `# <業務領域の名前>{TITLE}` の形でない"
    promises = list(statements(title))
    if not promises:
        yield title.line, "約束の一文が無い（最初の見出しより前に、行の頭から太字の一文で言い切る）"
    elif len(promises) > 1:
        yield promises[1][0], f"約束の一文が {len(promises)} 個ある（一番大切なものを一つ選ぶ）"
    else:
        number, scene, reason = promises[0]
        if not scene:
            yield number, "約束の一文より前に、場面が無い"
        if not reason:
            yield number, "約束の一文の後に、一番に置く理由が無い"
    for section in headings(title):
        if section.level != 2 or section.title not in (GIVEN_UP, OPEN):
            yield section.line, f"見出し「{section.title}」は置かない（場面と約束には見出しを付けず、置くのは「## {GIVEN_UP}」と、要るときの「## {OPEN}」だけにする）"
        elif section.title == GIVEN_UP and section.body:
            given_up = list(statements(section))
            if not given_up:
                yield section.line, f"「{GIVEN_UP}」に、手放したものが無い（一つずつ、行の頭から太字の一文で言い切る。該当なしにはしない）"
            for number, _, reason in given_up:
                if not reason:
                    yield number, "手放したものに理由が無い（太字の一文に続けて書く）"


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
    problems += [f"{path}:{line}: {issue}" for line, issue in [*promise_problems(text), *section_problems(TEMPLATES, text)]]
    for problem in problems:
        print(problem, file=sys.stderr)
    return 1 if problems else 0


if __name__ == "__main__":
    raise SystemExit(main())
