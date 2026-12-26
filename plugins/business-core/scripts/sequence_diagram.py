"""資料のシーケンス図を、宣言した名前と、同じ資料の BDD に照合する。

宣言の無い名前は、描画では黙って別の登場者として増える。資料に無い BDD の ID は、図だけが古いまま残ったことを示す。
どちらも図を眺めても気づけないので、業務連携と永続化の検査がここを呼ぶ。
"""

import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "internal/knowledge/scripts"))
from bdd_format import BDD_HEADING_START, bdd_key


BDD_ID = re.compile(r"BDD-[A-Z][A-Z0-9-]*-\d+")
HEADING_ID = re.compile(r"\[(BDD-[^\]\s]+)\]")
PARTICIPANT = re.compile(r"^(?:create\s+)?(?:actor|participant)\s+(\S+?)(?:\s+as\s+.+)?$")
MESSAGE = re.compile(r"^(\w+?)\s*(?:<<)?--?(?:>>|>|x|\))[+-]?\s*(\w+)\s*:\s*\S")
NOTE = re.compile(r"^Note\s+(?:over|left of|right of)\s+(\w+)(?:\s*,\s*(\w+))?\s*:", re.IGNORECASE)
PENDING = "未決"


def owned_bdds(prose):
    """この資料が見出しで定義した BDD の ID。"""
    return {bdd_key(match[1]) for _, line in prose if BDD_HEADING_START.match(line) and (match := HEADING_ID.search(line))}


def sequence_problems(prose, fences):
    """(行番号, 食い違い) を返す。結果が決まっていない場面は、BDD の ID の代わりに「未決」と書く。"""
    owned = owned_bdds(prose)
    for number, language, body in fences:
        lines = [(number + offset, line.strip()) for offset, line in enumerate(body, 2)]
        if language != "mermaid" or not any(line == "sequenceDiagram" for _, line in lines):
            continue
        declared, talking, pointed = {}, set(), False
        for line_number, line in lines:
            names = ()
            if match := PARTICIPANT.match(line):
                declared[match[1]] = line_number
            elif match := MESSAGE.match(line):
                names = match.groups()
                talking.update(names)
            elif match := NOTE.match(line):
                names = tuple(name for name in match.groups() if name)
            for name in names:
                if name not in declared:
                    yield line_number, f"シーケンス図の {name} が actor にも participant にも宣言されていない"
            pointed = pointed or PENDING in line
            for identifier in BDD_ID.findall(line):
                pointed = True
                if bdd_key(identifier) not in owned:
                    yield line_number, f"シーケンス図の {identifier} がこの資料の BDD に無い"
        for name, line_number in declared.items():
            if name not in talking:
                yield line_number, f"シーケンス図の {name} が誰ともやりとりしていない"
        if not pointed:
            yield number + 1, f"シーケンス図に、結果が分かる BDD の ID も「{PENDING}」も無い"
