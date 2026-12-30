#!/usr/bin/env python3
"""全体の一枚がそろい、機能の一枚とつながっているかを検査する。

全体の一枚で見るもの: 固定の見出しと中身、機能の一覧と 機能/ のファイルの一致、編集できる構成図、表の空の升、
「起きること」から始まる表の「確かめ方」の形、テンプレートの欄の残り、シーケンス図の相手。
同じディレクトリの一式で見るもの: Markdown のリンク先のファイルと見出し、資料、モデル、図に残る番号。
機能をまたぐ約束の書き落とし、保証と費用の正しさは見ない。
違反があれば終了コード 1、資料を読めなければ 2。
"""

import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "scripts"))
from design_page import (CHECKED, COMPONENTS, FEATURES, LAYOUT, OPEN, Components, failure_tables, link_problems, links,  # noqa: E402
                         local, main, notes, number_problems, page_problems, parts, prose, resolve, spans, tables)
from document import ContractError, check as check_diagrams  # noqa: E402

LIST = "機能の一覧"
COLUMNS = ["機能", "最優先すること", "譲ること"]
STOPPED, LOST = "全体が止まったとき", "記録を失ったとき"
SECTIONS = (LIST, "機能をまたぐ約束", COMPONENTS, LAYOUT, "権限", STOPPED, LOST, "費用", CHECKED, OPEN)


def list_problems(path):
    """機能の一覧と、機能/ のファイルが一対一か。"""
    listed = {}
    for number, title, inner in parts(prose(path), 2):
        if title != LIST:
            continue
        found = tables(inner)
        if len(found) != 1 or found[0][0][1] != COLUMNS:
            yield number, f"「{LIST}」を、「{'｜'.join(COLUMNS)}」の一つの表にする"
            continue
        for number, row in found[0][1:]:
            pages = [resolve(path, raw)[0] for raw in links(row[0]) if local(raw)]
            if len(pages) != 1 or pages[0].parent != path.parent / FEATURES:
                yield number, f"機能の名前を、{FEATURES}/ の一枚へのリンクにする: {row[0]}"
            elif pages[0] in listed:
                yield number, f"{listed[pages[0]]} 行目と同じ機能である: {row[0]}"
            else:
                listed[pages[0]] = number
    for page in sorted((path.parent / FEATURES).glob("*.md")):
        if page not in listed:
            yield 1, f"「{LIST}」に無い機能の一枚がある: {page.name}"


def check(path):
    components = Components(path)
    found = [(path, *problem) for problem in (*page_problems(path, SECTIONS, components), *list_problems(path))]
    try:
        check_diagrams(path)
    except ContractError as error:
        found.append((path, 1, str(error)))
    for source in sorted(path.parent.rglob("*")):
        if source.suffix == ".md":
            found += [(source, *problem) for problem in link_problems(source)]
        if source.suffix in (".md", ".als", ".qnt", ".svg"):
            found += [(source, *problem) for problem in number_problems(source)]
    unseen = list(notes(path, components))
    for title, start, end in spans(path):
        if title in (STOPPED, LOST) and not any(start < table[0][0] <= end for table in failure_tables(path)):
            unseen.append(f"「{title}」に「起きること」の表が無いので、戻し方と確かめ方がそろっているかは見ていない")
    return sorted(set(found), key=lambda item: (item[0] != path, str(item[0]), item[1], item[2])), unseen


if __name__ == "__main__":
    sys.exit(main(__doc__, "全体の一枚", check))
