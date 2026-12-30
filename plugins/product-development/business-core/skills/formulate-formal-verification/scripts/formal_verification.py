#!/usr/bin/env python3
"""形式検証の記録が、業務の決まりを漏れなく扱い、判断する人が読む部分を持ち、モデルと対応しているかを判定する。

使い方: python3 -I formal_verification.py check <資料のディレクトリ>
検証ごとの記録の形とモデルとの対応は、internal/formal-model の verification_record.py が判定する。
加えて、次を判定する。
決まりの漏れ
  一つ上のディレクトリの資料が定める次の決まりが、検証の記録の「確かめる決まり」か「対象の決まり」からリンクされている。
    業務知識と業務連携の「常に成り立つ条件」の、太字で始まる一文。リンクの表示を同じ一文にして「常に成り立つ条件」へリンクする。節の中を ### で分けていれば、その見出しへリンクする。節が無いか、一つも読み取れなければ、それも知らせる。
    永続化の「操作の競合」の行。BDD があればその見出しへ、無ければ、リンクの表示を行の「判定に使った事実」と同じにして「操作の競合」へリンクする。
モデルの注釈
  動かした検証が「確かめる決まり」に挙げた「常に成り立つ条件」の太字の文が、その検証のモデル（_直す前 を除く）の注釈に、そのままある。注釈の改行と空白は無視する。
判断する人が読む部分
  検証が一つでもあれば、記録の初めに「結論」「前提」「残存リスク」「扱わなかったこと」「検証の実行方法」の節が、この順に一つずつある。表と箇条書きに空欄が無い。
  「結論」が、記録のどの検証の見出しへもリンクしている。
  「検証の実行方法」より前に、モデルの中の名前、モデルのファイル名、式の記号が無い。
形式検証/ に置く資料は、検証の記録だけである。
注釈の文と式の意味が合うか、根拠が妥当かは判定しない。
違反があれば終了コード 1、ディレクトリか資料を読めなければ 2。
"""

import re
import sys
from pathlib import Path

sys.dont_write_bytecode = True
INTERNAL = Path(__file__).resolve().parents[3] / "internal"
sys.path[:0] = [str(INTERNAL / "formal-model/scripts"), str(INTERNAL / "document-consistency/scripts")]
from markdown_text import anchor, cells
from verification_record import (
    BEFOREHAND, BLANK, COMMENT, HEADING, LINK, MODEL, MODELS, NAME, NONE, RECORD, RISKS, RULE, TABLES, items_problems, main, parts,
    pending, prose, table_problems, targets, verifications,
)

ALWAYS, ALWAYS_ITEM = "常に成り立つ条件", re.compile(r"(?:-\s+)?\*\*(.+?)\*\*.*")
PENDING, OVERLAP_TITLE = "未決", "操作の競合"
OVERLAP = ["判定に使った事実", "確定するまでに変わったとき", "BDD"]
CONCLUSION, PREMISES, LEFT_OUT, HOW_TO_RUN = "結論", "前提", "扱わなかったこと", "検証の実行方法"
FRONT = (CONCLUSION, PREMISES, RISKS, LEFT_OUT, HOW_TO_RUN)
FORMULA = re.compile(r"[∀∃∈∉∧∨¬⇒⇔⊆⊂∪∩∅≤≥′]|\([a-z](?:, ?[a-z])*\)")
# 文字列の中の // を、注釈と読み違えないように、文字列も一緒に拾う。
NOTE = re.compile(r'"[^"\n]*"|(?://|--)(?P<line>[^\n]*)|/\*(?P<block>.*?)\*/', re.DOTALL)


def always(path, lines):
    """「常に成り立つ条件」の項目を (資料, アンカー, 名前, 太字の文の一覧) で返す。

    黙って見落とさないように、読み取れないことも一件として返す。
    """
    found = []
    for _, title, inner in parts(lines, 2):
        if title != ALWAYS:
            continue
        divided = False
        for _, line in inner:
            if NONE.fullmatch(line.strip()):
                return
            heading, match = HEADING.match(line), ALWAYS_ITEM.fullmatch(line.strip())
            if heading:
                divided = True
                if len(heading[1]) == 3:
                    found.append((path, anchor(heading[2]), heading[2], []))
            elif match:
                sentence = LINK.sub(r"\1", match[1])
                if not divided:
                    found.append((path, anchor(ALWAYS), sentence, [sentence]))
                elif found:
                    found[-1][3].append(sentence)
    if not found:
        yield path, None, f"{ALWAYS}（節が無いか、太字で始まる項目が無い）", []
    for source, fragment, name, sentences in found:
        yield (source, fragment, name, sentences) if sentences else (source, None, f"{name}（太字で始まる文が無い）", [])


def always_rules(directory):
    for path in sorted(directory.glob("*.md")):
        if path.name.endswith(("の業務知識.md", "の業務連携.md")):
            yield from always(path, prose(path))


def overlap_rules(directory):
    """永続化の「操作の競合」の行を (資料, アンカー, 名前) で返す。BDD があれば、その見出しのアンカーで返す。"""
    for path in sorted(directory.glob("*の永続化.md")):
        lines = prose(path)
        titles = [match[2] for _, line in lines if (match := HEADING.match(line))]
        wanted, inside = [], False
        for _, line in lines:
            row = cells(line) if line.lstrip().startswith("|") else None
            if row == OVERLAP:
                inside = True
            elif row is None:
                inside = False
            elif inside:
                named = re.findall(r"BDD-[A-Z-]+-[0-9]+", row[-1])
                wanted += named
                if not named and PENDING not in row[-1] and not re.fullmatch(r":?-+:?", row[0]):
                    yield path, anchor(OVERLAP_TITLE), LINK.sub(r"\1", row[0])
        for identifier in dict.fromkeys(wanted):
            title = next((title for title in titles if title.startswith(f"[{identifier}] ")), None)
            yield path, anchor(title) if title else None, identifier


def lister(document, texts):
    """文章が、決まりへリンクしているかを答える関数を返す。見出しの無い決まりは、リンクの表示も見る。"""
    linked, labelled = set(), set()
    for text in texts:
        for match in LINK.finditer(text):
            for target in targets(document, match[0]):
                linked.add(target)
                labelled.add((*target, match[1]))
    shared = {anchor(OVERLAP_TITLE), anchor(ALWAYS)}
    return lambda source, fragment, name: (
        (source.resolve(), fragment, name) in labelled if fragment in shared else (source.resolve(), fragment) in linked
    )


def unlisted(document, subjects):
    listed, directory = lister(document, subjects), document.parent.parent
    for source, fragment, name in [*(rule[:3] for rule in always_rules(directory)), *overlap_rules(directory)]:
        if not listed(source, fragment, name):
            yield source, name


def squash(text):
    return re.sub(r"\s+", "", text)


def notes(model):
    """モデルの注釈を、行の区切りと空白を除いて返す。"""
    found = NOTE.finditer(model.read_text(encoding="utf-8"))
    return squash("".join((match["line"] or match["block"] or "").lstrip("/") for match in found))


def note_problems(path, items):
    models = {model.name: model for model in path.parent.rglob("*") if model.suffix in (".als", ".qnt")}
    for number, title, found, _, _ in items:
        if pending(found):
            continue
        named = {name for name in NAME.findall(found.get(MODELS, "")) if name in models and not models[name].stem.endswith("_直す前")}
        written = "\n".join(notes(models[name]) for name in sorted(named))
        listed = lister(path, [found.get(RULE, "")])
        for source, fragment, name, sentences in always_rules(path.parent.parent):
            for sentence in sentences if listed(source, fragment, name) else []:
                if squash(sentence) not in written:
                    yield f"{path}:{number}: 「{title}」のモデルの注釈に、{source.name} の「{ALWAYS}」の文が、そのまま書かれていない: {sentence}"


def front_problems(path, items):
    lines = prose(path)
    sections = parts(lines, 2)
    titles = [title for _, title, _ in sections]
    if titles[:len(FRONT)] != list(FRONT) or any(titles.count(name) > 1 for name in FRONT):
        yield f"{path}:1: 記録の初めに、「{'」「'.join(FRONT)}」の節が、この順に一つずつ無い"
        return
    chapters = {title: (number, inner) for number, title, inner in sections}
    for name in (CONCLUSION, HOW_TO_RUN):
        number, inner = chapters[name]
        written = [line for _, line in inner if line.strip()]
        if not written or any(BLANK.fullmatch(line) for line in written):
            yield f"{path}:{number}: 「{name}」が書かれていない"
    for name, columns in ((PREMISES, TABLES[BEFOREHAND]), (RISKS, TABLES[RISKS])):
        yield from table_problems(path, chapters[name][0], name, chapters[name][1], columns)
    yield from items_problems(path, chapters[LEFT_OUT][0], LEFT_OUT, chapters[LEFT_OUT][1])
    number, inner = chapters[CONCLUSION]
    cited = {target[1:] for _, line in inner for _, target in LINK.findall(line) if target.startswith("#")}
    for _, title, _, _, _ in items:
        if anchor(title) not in cited:
            yield f"{path}:{number}: 「{CONCLUSION}」からリンクされていない検証がある: {title}"
    end = chapters[HOW_TO_RUN][0] - 1
    raw = COMMENT.sub(lambda match: "\n" * match[0].count("\n"), path.read_text(encoding="utf-8")).splitlines()
    for number, line in enumerate(raw[:end], 1):
        text = LINK.sub(lambda link: link[1], line)
        for word in [*NAME.findall(text), *MODEL.findall(text), *(match[0] for match in FORMULA.finditer(text))]:
            yield f"{path}:{number}: 判断する人が読む部分に、モデルの中の名前か、式の記号がある: {word}"


def record_problems(path):
    for other in sorted(path.parent.rglob("*.md")):
        if other != path:
            yield f"{other}: {path.parent.name}/ に置く資料は、{RECORD} だけである"
    items = list(verifications(path, FRONT))
    if items:
        yield from front_problems(path, items)
        yield from note_problems(path, items)


if __name__ == "__main__":
    raise SystemExit(main(__doc__, unlisted, FRONT, record_problems))
