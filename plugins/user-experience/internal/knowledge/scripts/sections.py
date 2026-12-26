"""資料が、ひな形の固定節をすべて持つかを照合する。

必須の節はひな形から読む。ここには一覧を持たない。
  固定の見出し            `<` を含まない見出し。いつも要る。
  繰り返す見出し          `### 結果1　<名前>` や `## <概念名>` のように名前を入れる見出し。
                          一つも無ければ、親の節に「該当なし。<理由>」が要る。ある分だけ、その中の節が要る。
                          中に要る節を持たない見出し（`### <前提名>` など）は、親の節に本文があれば無くてよい。
  固定の小見出し          行の頭の `**事前条件**` と、箇条書きの `- 届く経路：`。見出しと同じに扱う。
                          親の節に一度だけ書いて、その中の見出しで共有してもよい。
見出しの ` — ` から後ろの補足は比べない。
節が無いこと、節があって中身が無いこと、「該当なし」に理由が無いことを、別の違反として知らせる。
"""

import re
from dataclasses import dataclass, field

COMMENT = re.compile(r"<!--.*?(?:-->|\Z)", re.DOTALL)
HEADING = re.compile(r"^(#{1,6})\s+(.+?)\s*$")
LABEL = re.compile(r"^(?:\*\*([^*<`]+)\*\*|- ([^：*<`]+)：)\s*(.*)$")
EMPTY = re.compile(r"^該当なし(?:。(.*))?$")
HINT = "当てはまらないなら「該当なし。<理由>」と書いて残す"


@dataclass
class Section:
    title: str
    line: int
    level: int = 0
    body: list = field(default_factory=list)
    labels: list = field(default_factory=list)
    children: list = field(default_factory=list)


def parse(text, known=None):
    """見出しの木にする。箇条書きの小見出しは、直前の太字の小見出しの中に入れる。known に無い小見出しは本文とみなす。"""
    text = COMMENT.sub(lambda match: "\n" * match[0].count("\n"), text)
    root = Section("", 1)
    stack, current, fenced = [root], root, False
    for number, line in enumerate(text.splitlines(), 1):
        fence = line.strip().startswith("```")
        if not fenced and not fence:
            if match := HEADING.match(line):
                level = len(match[1])
                while stack[-1].level >= level:
                    stack.pop()
                current = Section(match[2], number, level)
                stack[-1].children.append(current)
                stack.append(current)
                continue
            match = LABEL.match(line)
            if match and (known is None or (match[1] or match[2]) in known):
                current = Section(match[1] or match[2], number)
                bold = next((label for label in reversed(stack[-1].labels) if match[2]), stack[-1])
                bold.labels.append(current)
                line = match[3]
        fenced ^= fence
        if line.strip():
            current.body.append((number, line.strip()))
    return root


def label_titles(section):
    for item in [*section.labels, *section.children]:
        if item in section.labels:
            yield item.title
        yield from label_titles(item)


def name_of(section):
    return section.title.split(" — ")[0]


def kind(title):
    """名前を入れる見出しの、名前より前の決まった部分。固定の見出しなら None。"""
    return re.sub(r"[0-9]*[\s`]*$", "", title.split("<")[0]) if "<" in title else None


def not_applicable(section):
    return bool(section.body and EMPTY.match(section.body[0][1])) or section.title.endswith("該当なし")


def content_problems(section, name):
    if not section.body and not section.labels and not section.children:
        yield section.line, f"「{name}」の節に中身が無い（{HINT}）"
    # 一文ごとに改行する資料では、理由が次の行に続く。
    if section.body and (match := EMPTY.match(section.body[0][1])) and len(section.body) == 1 and (match[1] or "").strip() in ("", "<理由>"):
        yield section.body[0][0], f"「{name}」の「該当なし」に理由が無い（「該当なし。<理由>」の一行にする）"


def compare(template, document, shared=frozenset()):
    """shared は、親の節に書いてある小見出し。"""
    place = f"「{name_of(document)}」に" if document.title else ""
    fixed = [child for child in template.children if kind(child.title) is None]
    repeated = {}
    for child in template.children:
        if (prefix := kind(child.title)) is not None:
            repeated.setdefault(prefix, []).append(child)

    if not not_applicable(document):
        for label in template.labels:
            found = [item for item in document.labels if item.title == label.title]
            if not found and label.title not in shared:
                yield document.line, f"{place}「{label.title}」が無い（{HINT}）"
            for item in found:
                yield from content_problems(item, item.title)
                yield from compare(label, item)

    taken = set()
    for child in fixed:
        found = [item for item in document.children if name_of(item) == name_of(child)]
        if not found:
            yield document.line, f"{place}「{'#' * child.level} {name_of(child)}」の節が無い（{HINT}）"
        for item in found:
            taken.add(id(item))
            yield from content_problems(item, name_of(item))
            yield from compare(child, item)

    # 決まった部分を持つ見出しから先に当てる。残りが、名前だけの見出しである。
    for prefix in sorted(repeated, key=len, reverse=True):
        found = [item for item in document.children if id(item) not in taken and item.title.startswith(prefix)]
        shown = repeated[prefix][0]
        described = not prefix and document.body and not (shown.labels or shown.children)
        if not found and not described and not not_applicable(document):
            yield document.line, f"{place}「{'#' * shown.level} {shown.title}」が一つも無い（{HINT}）"
        here = {label.title: label for label in document.labels}
        for label in shown.labels:
            if label.title in here:
                yield from content_problems(here[label.title], label.title)
                yield from compare(label, here[label.title])
        for item in found:
            taken.add(id(item))
            yield from content_problems(item, item.title)
            if item.title.endswith("該当なし"):
                continue
            yield from min((list(compare(choice, item, here)) for choice in repeated[prefix]), key=len)


def section_problems(templates, text):
    """ひな形が二つ以上あれば、章がそろっている割合の高いほうと照合する。抜けの数で選ぶと、章を一つ消した資料が別のひな形に当たる。"""
    def coverage(template):
        chapters = {name_of(child) for child in template.children if kind(child.title) is None}
        return len(chapters & {name_of(child) for child in parse(text).children}) / max(len(chapters), 1)

    template = max((parse(path.read_text(encoding="utf-8")) for path in templates), key=coverage)
    return sorted(set(compare(template, parse(text, set(label_titles(template))))))
