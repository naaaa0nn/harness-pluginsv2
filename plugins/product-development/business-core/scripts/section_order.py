"""業務知識と業務連携の資料で、固定の節がひな形の順に並び、真ん中の節が決まった場所にあるかを照合する。"""

import sys
from pathlib import Path

INTERNAL = Path(__file__).resolve().parents[1] / "internal"
sys.path.insert(0, str(INTERNAL / "document-consistency/scripts"))
from sections import kind, name_of, parse


def section_order_problems(template, text):
    """(行番号, 食い違い, 直し方) を返す。

    同じ名前の節は、続けてなら何度置いてもよい。固定の節の抜けは section_problems が知らせるので、真ん中を挟む節が無ければ場所は見ない。
    題の下に本文がある資料では、section_problems が真ん中の節の抜けを本文の説明とみなすので、ここで知らせる。
    """
    order, middle = [], None
    for section in parse(template.read_text(encoding="utf-8")).children[0].children:
        if kind(section.title) is None:
            order.append(name_of(section))
        elif middle is None:
            middle = len(order)
    furthest = 0
    for title in parse(text).children[:1]:
        bounded = {order[middle - 1], order[middle]} <= {name_of(section) for section in title.children}
        if bounded and title.body and all(name_of(section) in order for section in title.children):
            yield title.line, "真ん中の節が一つも無い", f"「{order[middle - 1]}」と「{order[middle]}」の間に、一つ以上置く"
        for section in title.children:
            name = name_of(section)
            if name in order:
                position = order.index(name)
                if position < furthest:
                    yield section.line, f"「{name}」が「{order[furthest]}」より後にある", f"固定の節を次の順に並べる: {'、'.join(order)}"
                furthest = max(furthest, position)
            elif bounded and furthest != middle - 1:
                yield (section.line, f"固定の節に無い見出し「{name}」が、真ん中の節の場所の外にある",
                       f"「{order[middle - 1]}」と「{order[middle]}」の間に移動するか、固定の節の中に入れる")
