#!/usr/bin/env python3
"""形式検証の資料が、業務の決まりを漏れなく扱い、モデルと対応しているかを判定する。

使い方: python3 -I formal_verification.py check <資料のディレクトリ>
検証の記録の形とモデルとの対応は、internal/formal-model の verification_record.py が判定する。
<名前>の抽象モデル.md の節、表、記号は、隣の abstract_model.py が判定する。
加えて、一つ上のディレクトリの資料が定める次の決まりが、検証の記録の「確かめる決まり」か「対象の決まり」からリンクされているかを判定する。
  業務知識と業務連携の「いつも成り立つこと」の、太字で始まる一文。リンクの表示を同じ一文にして「いつも成り立つこと」へリンクする。節の中を ### で分けていれば、その見出しへリンクする。節が無いか、一つも読み取れなければ、それも知らせる。
  永続化の「操作が重なったとき」の行。BDD があればその見出しへ、無ければ、リンクの表示を行の「判定に使った事実」と同じにして「操作が重なったとき」へリンクする。
違反があれば終了コード 1、ディレクトリか資料を読めなければ 2。
"""

import re
import sys
from pathlib import Path

sys.dont_write_bytecode = True
INTERNAL = Path(__file__).resolve().parents[3] / "internal"
sys.path[:0] = [str(Path(__file__).resolve().parent), str(INTERNAL / "formal-model/scripts"), str(INTERNAL / "document-consistency/scripts")]
from abstract_model import SUFFIX, abstract_problems
from markdown_text import anchor, cells
from verification_record import HEADING, LINK, NONE, main, parts, prose, targets

ALWAYS, ALWAYS_ITEM = "いつも成り立つこと", re.compile(r"(?:-\s+)?\*\*(.+?)\*\*.*")
PENDING, OVERLAP_TITLE = "未決", "操作が重なったとき"
OVERLAP = ["判定に使った事実", "確定するまでに変わったとき", "BDD"]


def always(path, lines):
    """「いつも成り立つこと」の項目を返す。黙って見落とさないように、読み取れないことも一件として返す。"""
    found = []
    for _, title, inner in parts(lines, 2):
        if title != ALWAYS:
            continue
        divided = False
        for _, line in inner:
            if NONE.fullmatch(line.strip()):
                return
            heading = HEADING.match(line)
            if heading:
                divided = True
                if len(heading[1]) == 3:
                    found.append((path, anchor(heading[2]), heading[2]))
            elif not divided and (match := ALWAYS_ITEM.fullmatch(line.strip())):
                found.append((path, anchor(ALWAYS), LINK.sub(r"\1", match[1])))
    yield from found or [(path, None, f"{ALWAYS}（節が無いか、太字で始まる項目が無い）")]


def rules(directory):
    """資料が定める決まりを (資料, アンカー, 名前) で返す。重なりの行は、BDD の見出しのアンカーで返す。

    「いつも成り立つこと」の一文と、BDD の無い重なりの行には見出しが無いので、節のアンカーと、その文を返す。
    """
    for path in sorted(directory.glob("*.md")):
        lines = prose(path)
        titles = [match[2] for _, line in lines if (match := HEADING.match(line))]
        if path.name.endswith("の業務知識.md"):
            yield from always(path, lines)
        elif path.name.endswith("の永続化.md"):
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
        elif path.name.endswith("の業務連携.md"):
            yield from always(path, lines)


def unlisted(document, subjects):
    linked, labelled = set(), set()
    for text in subjects:
        for match in LINK.finditer(text):
            for target in targets(document, match[0]):
                linked.add(target)
                labelled.add((*target, match[1]))
    shared = {anchor(OVERLAP_TITLE), anchor(ALWAYS)}
    for source, fragment, name in rules(document.parent.parent):
        found = (source.resolve(), fragment, name) in labelled if fragment in shared else (source.resolve(), fragment) in linked
        if not found:
            yield source, name


if __name__ == "__main__":
    raise SystemExit(main(__doc__, unlisted, SUFFIX, abstract_problems, before_running=True))
