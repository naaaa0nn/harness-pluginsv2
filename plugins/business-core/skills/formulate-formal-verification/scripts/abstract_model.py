"""抽象モデルの節と表がそろい、記号が文、式、モデルの間で合うかを判定する。

抽象モデルについて、次を判定する。
  決めた節がすべて一つずつ、決めた順にあり、表に空欄が無い。当てはまらない節には「該当なし。<理由>」の一行がある。
  不変条件（I）、答えの約束（A）、操作（O）、前提（P）の記号が、それぞれ1からの連番である。
  不変条件と答えの約束の一つずつに、同じ節の式がある。動かした検証があれば、モデルのどれかにも同じ記号がある。
  不変条件に、元の決まりへのリンクか「補った：<理由>」がある。どの操作にも、事前条件と、三つの時点の行がある。
  表の無い記号を、どこにも書いていない。
  「確かめた範囲」のどの行も、記録の検証の見出しへリンクし、記録のどの検証も、どこかの行からリンクされている。
  記録へのリンクがあり、モデルのファイル名と、検証の番号が、読む文に無い。
文と式の意味が合うか、業務知識を漏れなく写したかは判定しない。
"""

import re

from verification_record import (
    BLANK, COMMENT, LINK, MODEL, NONE, RECORD, TOOLS, anchor, cited_verifications, parts, pending, prose, table_problems,
    tables, targets, verifications,
)

SUFFIX = "の抽象モデル.md"
DECISIONS, INVARIANTS, ANSWERS = "決めてほしいこと", "不変条件", "操作の答えについての約束"
OPERATIONS, PRECONDITIONS, MOMENTS = "操作", "事前条件", "見る、確かめ直す、残す"
PREMISES, RANGE = "前提", "確かめた範囲"
TABLES = {
    "扱うことと、扱わないこと": ["業務にあるもの", "扱い", "扱わなくても答えが変わらない理由か、どこで確かめるか"],
    "集合と関係": ["集合", "入るもの", "入らないもの", "いつ増え、変わり、消えるか"],
    "導く値": ["値", "求め方", "式"],
    "集合の分割": ["分けるもの", "部分", "当てはまる条件", "次に移れる部分"],
    INVARIANTS: ["記号", "不変条件", "破れると、業務で起きること", "元の決まり"],
    ANSWERS: ["記号", "約束", "どの時点の事実と比べるか", "破れると、業務で起きること"],
    OPERATIONS: ["操作", "だれが", "事後条件", "フレーム条件", "断ったとき"],
    PRECONDITIONS: ["事前条件", "いつ分かるか", "外すと破れるもの", "外すと、業務で起きること"],
    MOMENTS: ["操作", "見る時点", "確かめ直す時点", "残す時点", "あいだに割り込みうること"],
    "時刻が進むと変わること": ["時刻", "変わること", "変わらないこと"],
    PREMISES: ["記号", "前提", "何を見れば確かめられるか", "だれが、いつ確かめるか", "成り立たないと破れるもの"],
    "この決まりでも残る危険": ["だれに何が起きるか", "もう決まっている扱い", "何で気づくか"],
    RANGE: ["確かめた問い", "対象の数と、含めた出来事", "結果", "記録"],
}
KINDS = {INVARIANTS: "I", ANSWERS: "A", OPERATIONS: "O", PREMISES: "P"}
SYMBOL = re.compile(r"`([IAOP][0-9]+)`")
ADDED = re.compile(r"補った：(.+)")


def rows(inner):
    """節の表の、見出しより下の行を (行番号, 行) で返す。"""
    return [item for table in tables(inner)[:1] for item in table[1:]]


def formulas(path):
    """式の行の先頭にある記号を、節の見出しごとに返す。"""
    found, title, inside = {}, None, False
    text = COMMENT.sub(lambda match: "\n" * match[0].count("\n"), path.read_text(encoding="utf-8"))
    for line in text.splitlines():
        if line.strip().startswith("```"):
            inside = not inside
        elif not inside and line.startswith("## "):
            title = line[3:].strip()
        elif inside and (match := re.match(r"([IA][0-9]+)\s+(\S.*)", line)) and not BLANK.fullmatch(match[2]):
            found.setdefault(title, set()).add(match[1])
    return found


def symbol_problems(path, chapters, record):
    written = formulas(path)
    models = "\n".join(
        model.read_text(encoding="utf-8") for model in sorted(path.parent.rglob("*")) if model.suffix in TOOLS.values()
    )
    ran = any(not pending(found) for _, _, found, _, _ in verifications(record))
    known = {}
    for title, kind in KINDS.items():
        number, inner = chapters.get(title, (1, []))
        first = [(line, SYMBOL.match(row[0])) for line, row in rows(inner)]
        for line, match in first:
            if not match:
                yield f"{path}:{line}: 「{title}」の行が、記号で始まっていない"
        names = [match[1] for _, match in first if match]
        if names != [f"{kind}{index}" for index in range(1, len(names) + 1)]:
            yield f"{path}:{number}: 「{title}」の記号が、{kind}1 からの連番でない: {'、'.join(names)}"
        known[title] = names
        if kind in "IA":
            for name in names:
                if name not in written.get(title, set()):
                    yield f"{path}:{number}: 「{title}」に、{name} の式が無い"
                if ran and not re.search(rf"(?<![A-Za-z0-9_]){name}(?![A-Za-z0-9_])", models):
                    yield f"{path}:{number}: {name} が、どのモデルにも無い"
    for line, row in rows(chapters.get(INVARIANTS, (1, []))[1]):
        added = ADDED.fullmatch(row[-1])
        if not LINK.search(row[-1]) and not (added and not BLANK.fullmatch(added[1])):
            yield f"{path}:{line}: 不変条件に、元の決まりへのリンクも「補った：<理由>」も無い"
    for title in (PRECONDITIONS, MOMENTS):
        number, inner = chapters.get(title, (1, []))
        starts = {match[1] for _, row in rows(inner) if (match := SYMBOL.match(row[0]))}
        for name in known[OPERATIONS]:
            if name not in starts:
                yield f"{path}:{number}: 「{title}」に、{name} の行が無い"
    every = {name for names in known.values() for name in names}
    for number, line in prose(path):
        for name in SYMBOL.findall(line):
            if name not in every:
                yield f"{path}:{number + 1}: 表に無い記号がある: {name}"


def range_problems(path, chapters, record, text):
    known = {anchor(title): title for _, title, _, _, _ in verifications(record)}
    cited = set()
    for line, row in rows(chapters.get(RANGE, (1, []))[1]):
        found = cited_verifications(path, record, row[-1])
        cited |= found
        if not found:
            yield f"{path}:{line}: 「{RANGE}」の行に、記録の検証の見出しへのリンクが無い"
    for name in sorted(known.keys() - cited):
        yield f"{path}:1: 「{RANGE}」からリンクされていない検証が、記録にある: {known[name]}"
    for name in sorted(cited_verifications(path, record, text) - known.keys()):
        yield f"{path}:1: 抽象モデルがリンクする検証が、記録に無い: {name}"
    if (record.resolve(), "") not in set(targets(path, text)):
        yield f"{path}:1: {RECORD} へのリンクが無い"
    for name in sorted(set(re.findall(r"検証\s*[0-9]+(?![0-9])", LINK.sub(lambda link: link[1], text)))):
        yield f"{path}:1: 抽象モデルの読む文に、検証の番号がある: {name}"
    for name in sorted(set(MODEL.findall(LINK.sub("", text)))):
        yield f"{path}:1: 抽象モデルに、モデルのファイル名がある: {name}"


def abstract_problems(path, record):
    lines = prose(path)
    text = "\n".join(line for _, line in lines)
    sections = parts(lines, 2)
    chapters = {title: (number, inner) for number, title, inner in sections}
    expected = [DECISIONS, *TABLES]
    for name in expected:
        if name not in chapters:
            yield f"{path}:1: 「{name}」の節が無い"
    titles = [title for _, title, _ in sections]
    if set(expected) <= set(titles) and [title for title in titles if title in expected] != expected:
        yield f"{path}:1: 節が一つずつ、決めた順に並んでいない: {'、'.join(titles)}"
    start = next((index for index, (_, line) in enumerate(lines) if line.startswith("## ")), len(lines))
    opening = [line for _, line in lines[:start] if line.strip() and not line.startswith("# ")]
    if not opening or any(BLANK.fullmatch(line) for line in opening):
        yield f"{path}:1: 何を抽象化したかと、結論が書かれていない"
    if DECISIONS in chapters:
        number, inner = chapters[DECISIONS]
        items = [line for _, line in inner if re.match(r"(?:[0-9]+\.|-)\s", line)]
        reason = any((match := NONE.fullmatch(line.strip())) and not BLANK.fullmatch(match[1]) for _, line in inner)
        if any(BLANK.fullmatch(line) for line in items) or not items and not reason:
            yield f"{path}:{number}: 「{DECISIONS}」が書かれていない"
    for name, columns in TABLES.items():
        if name in chapters:
            yield from table_problems(path, chapters[name][0], name, chapters[name][1], columns)
    yield from symbol_problems(path, chapters, record)
    yield from range_problems(path, chapters, record, text)
