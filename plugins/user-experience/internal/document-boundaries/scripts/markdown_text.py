"""Markdown の資料を読む一般の部品。コードブロック、表のセル、リンク先のパス、見出しのアンカーと、違反の報告の形。"""

import json
import re
from dataclasses import dataclass
from urllib.parse import unquote, urlsplit

CELL_SEPARATOR = re.compile(r"(?<!\\)\|")


@dataclass
class Problem:
    path: str
    detail: str
    howto: str

    def emit(self) -> str:
        return json.dumps(self.__dict__, ensure_ascii=False)


def split_fences(lines):
    prose = []
    fences = []
    start = None
    for number, line in enumerate(lines):
        stripped = line.strip()
        if stripped.startswith("```"):
            if start is None:
                start, language, body = number, stripped[3:].strip(), []
            else:
                fences.append((start, language, body))
                start = None
        elif start is None:
            prose.append((number, line))
        else:
            body.append(line)
    return prose, fences


def cells(line):
    cells = CELL_SEPARATOR.split(line.strip())
    if cells[0] == "":
        cells.pop(0)
    if cells and cells[-1] == "":
        cells.pop()
    return [cell.strip() for cell in cells]


def local_reference(document, link):
    """ローカルで照合できる資料のパスを返す。外部の URI は開かない。"""
    try:
        target = urlsplit(link)
    except ValueError:
        return None
    if not target.scheme and not target.netloc and target.path:
        return (document.parent / unquote(target.path)).resolve()
    return None


def anchor(text):
    """GitHub の見出しのアンカー。

    小文字にし、文字・数字・下線・ハイフン・半角空白のほかを落とし、半角空白をハイフンにする。全角空白は落ちる。
    見出しの中のリンクは、言葉だけを使う。
    """
    text = re.sub(r"!?\[([^\]]*)\]\([^)]*\)", r"\1", text).strip().lower()
    return re.sub(r"[^\w\- ]", "", text).replace(" ", "-")
