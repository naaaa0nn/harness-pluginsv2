"""業務連携と永続化の資料のシーケンス図を、宣言した名前と、同じ資料の BDD に照合する。

結果は、BDD の ID の代わりに、結果を定めた同じ資料の見出しの名前を「」で書いてもよい。決まっていなければ「未決」と書く。Note が指す名前も照合する。
"""

import re
import sys
from pathlib import Path

INTERNAL = Path(__file__).resolve().parents[1] / "internal"
sys.path[:0] = [str(INTERNAL / "diagrams/scripts"), str(INTERNAL / "bdd/scripts")]
from bdd_format import BDD_HEADING_START, bdd_key
from sequence_diagram import heading_titles, sequence_problems

HEADING_ID = re.compile(r"\[(BDD-[^\]\s]+)\]")
PENDING = "未決"


def owned_bdds(prose):
    """この資料が見出しで定義した BDD の ID。"""
    return {bdd_key(match[1]) for _, line in prose if BDD_HEADING_START.match(line) and (match := HEADING_ID.search(line))}


def business_sequence_problems(prose, fences):
    """(行番号, 食い違い) を返す。"""
    return sequence_problems(
        fences, owned_bdds(prose), owner="この資料の BDD ", pending=PENDING, notes=True, titles=heading_titles(prose),
        unpointed=f"シーケンス図に、結果が分かる BDD の ID も、「」で囲んだこの資料の見出しの名前も、「{PENDING}」も無い",
    )
