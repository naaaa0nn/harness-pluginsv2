"""シーケンス図を、宣言した名前と、同じ資料の BDD と見出しに照合する。

宣言の無い名前は、描画では黙って別の登場者として増える。資料に無い BDD の ID と、見出しから消えた名前は、図だけが古いまま残ったことを示す。
どちらも図を眺めても気づけない。資料の種類ごとの差は、使う側が引数か自分の検査で持つ。
"""

import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "bdd/scripts"))
from bdd_format import bdd_key

BDD_ID = re.compile(r"BDD-[A-Z][A-Z0-9-]*-\d+")
PARTICIPANT = re.compile(r"^(?:create\s+)?(?:actor|participant)\s+(\S+?)(?:\s+as\s+.+)?$")
MESSAGE = re.compile(r"^(\w+?)\s*(?:<<)?--?(?:>>|>|x|\))[+-]?\s*(\w+)\s*:\s*\S")
HEADING = re.compile(r"^#{1,6}\s+(?:業務制約:\s*)?(\S.*?)\s*$")
QUOTED = re.compile(r"「([^」]+)」")
NOTE = re.compile(r"^Note\s+(?:over|left of|right of)\s+(\w+)(?:\s*,\s*(\w+))?\s*:", re.IGNORECASE)


def sequence_diagrams(fences):
    """シーケンス図ごとに (図の始まりの行番号, [(行番号, 行)]) を返す。"""
    for number, language, body in fences:
        lines = [(number + offset, line.strip()) for offset, line in enumerate(body, 2)]
        if language == "mermaid" and any(line == "sequenceDiagram" for _, line in lines):
            yield number + 1, lines


def heading_titles(prose):
    """図が結果を定めた箇所として指せる、資料の見出しの名前。"""
    return {match[1] for _, line in prose if (match := HEADING.match(line))}


def sequence_problems(fences, owned, *, owner, unpointed, titles=frozenset(), pending=None, notes=False):
    """(行番号, 食い違い) を返す。

    owned は、資料が定義した BDD の ID。owner と unpointed は、ID が無いときと、結果を一つも指さないときの文言。
    titles は、BDD の ID の代わりに、Note が「」で囲んで指してよい見出しの名前。
    pending を渡すと、BDD の ID の代わりに、結果が決まっていないことを示すその語を認める。
    notes を真にすると、Note が指す名前の宣言も照合する。
    """
    for start, lines in sequence_diagrams(fences):
        declared, talking, pointed = {}, set(), False
        for line_number, line in lines:
            names = ()
            if match := PARTICIPANT.match(line):
                declared[match[1]] = line_number
            elif match := MESSAGE.match(line):
                names = match.groups()
                talking.update(names)
            elif notes and (match := NOTE.match(line)):
                names = tuple(name for name in match.groups() if name)
            for name in names:
                if name not in declared:
                    yield line_number, f"シーケンス図の {name} が actor にも participant にも宣言されていない"
            pointed = pointed or bool(pending and pending in line)
            pointed = pointed or bool(NOTE.match(line) and titles.intersection(QUOTED.findall(line)))
            for identifier in BDD_ID.findall(line):
                pointed = True
                if bdd_key(identifier) not in owned:
                    yield line_number, f"シーケンス図の {identifier} が{owner}に無い"
        for name, line_number in declared.items():
            if name not in talking:
                yield line_number, f"シーケンス図の {name} が誰ともやりとりしていない"
        if not pointed:
            yield start, unpointed
