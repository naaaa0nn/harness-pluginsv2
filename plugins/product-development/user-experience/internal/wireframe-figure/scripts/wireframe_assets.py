"""画面のワイヤーフレームの参照、埋め込み形式、draw.io の定義を読む。"""

import base64
from itertools import groupby
from pathlib import Path
import re
from urllib.parse import unquote
import xml.etree.ElementTree as ET
import zlib

LINK = r'\[([^\]]*)\]\(\s*(?:<([^>]+)>|([^\s)]+))(?:\s+"[^"]*")?\s*\)'
IMAGE = re.compile('!' + LINK)
INLINE_LINK = re.compile(LINK)
FENCE = re.compile(r"^ {0,3}(`{3,}|~{3,})[ \t]*(.*)$")
HEADING = re.compile(r"^ {0,3}#{1,6}(?:[ \t]|$)")
LIST_ITEM = re.compile(r"^ {0,3}(?:[-+*]|[0-9]{1,9}[.)])(?= |$)")
INLINE = re.compile(r"<!--.*?(?:-->|\Z)|(?<!`)(`+)(?!`).*?(?<!`)\1(?!`)", re.DOTALL)
PREFIX = 'data:image/svg+xml,'


def links(line):
    for match in INLINE_LINK.finditer(line):
        yield match[2] or match[3]


def block_lines(text):
    """Separate block syntax before removing comments and inline code."""
    list_indents = [0]
    fence = ""
    fence_indent = 0
    comment = False
    paragraph = False
    for number, raw in enumerate(text.splitlines(), 1):
        if not raw.strip():
            paragraph = False
            yield number, "", False
            continue
        content = raw.lstrip(" \t")
        indent = len(raw[:len(raw) - len(content)].expandtabs(4))
        while indent < list_indents[-1]:
            list_indents.pop()
        base = list_indents[-1]
        line = " " * (indent - base) + content

        if comment:
            comment = "-->" not in line
            continue
        if fence and base < fence_indent:
            fence = ""

        item = LIST_ITEM.match(line) if not fence else None
        if item:
            tail = line[item.end():]
            padding = len(tail) - len(tail.lstrip(" "))
            width = item.end() + (padding if 1 <= padding <= 4 else 1)
            list_indents.append(base + width)
            line = line[width:]
            paragraph = False
            yield number, "", False

        marker = FENCE.fullmatch(line)
        if fence:
            if marker and marker[1].startswith(fence) and not marker[2].strip():
                fence = ""
            continue

        if marker or (line.startswith("    ") and not paragraph):
            if marker:
                fence, fence_indent = marker[1], list_indents[-1]
            paragraph = False
            yield number, "", False
            continue

        if line.startswith(("<!--", " <!--", "  <!--", "   <!--")):
            comment = "-->" not in line
            paragraph = False
            yield number, "", False
            continue

        heading = bool(HEADING.match(line))
        yield number, line, heading
        paragraph = bool(line.strip()) and not heading


def markdown_lines(text):
    # Inline code can span a soft line break, but cannot cross block boundaries.
    for _, block in groupby(block_lines(text), key=lambda row: row[0] if row[2] or not row[1] else None):
        rows = list(block)
        source = "\n".join(line for _, line, _ in rows)
        masked = INLINE.sub(lambda match: " " + "\n" * match[0].count("\n"), source)
        for (number, _, heading), visible in zip(rows, masked.split("\n")):
            yield number, visible, heading


def relative_path(document, link):
    decoded = unquote(link)
    path = Path(decoded)
    if not decoded.strip() or path.is_absolute() or re.match(r'^[\w+.-]+:', decoded):
        raise ValueError(f'相対パスを指定する: {link!r}')
    return (document.parent / path).resolve()


def is_svg(root):
    return root.tag in ('svg', '{http://www.w3.org/2000/svg}svg')


def definition(path):
    try:
        root = ET.parse(path).getroot()
        if path.name.endswith('.drawio.svg'):
            content = root.get('content')
            if not is_svg(root) or not content:
                raise ValueError('編集用の content 属性が無い')
            root = ET.fromstring(content)
            if root.tag != 'mxfile':
                raise ValueError('content が mxfile ではない')
        if root.tag == 'mxfile':
            diagrams = root.findall('diagram')
            if not diagrams:
                raise ValueError('mxfile にページが無い')
            for diagram in diagrams:
                if not len(diagram):
                    raw = zlib.decompress(base64.b64decode((diagram.text or '').strip(), validate=True), -15)
                    diagram.append(ET.fromstring(unquote(raw.decode('utf-8'))))
                    diagram.text = None
                graph_model(diagram.find('mxGraphModel'))
        else:
            graph_model(root)
        if not any(cell.get('vertex') == '1' or cell.get('edge') == '1' for cell in root.iter('mxCell')):
            raise ValueError('編集する図形や線が無い')
        return root
    except (OSError, ET.ParseError, ValueError, zlib.error) as error:
        raise ValueError(f'{path}: draw.io の定義を読めない: {error}') from error


def graph_model(model):
    if model is None or model.tag != 'mxGraphModel' or model.find('root/mxCell') is None:
        raise ValueError('ページにグラフの構造が無い')


def imports(root):
    return (node for node in root.iter() if node.tag in ('UserObject', 'object') and 'wireframe' in node.attrib)


def source_figure(document, node):
    source = relative_path(document, node.get('wireframe'))
    if not source.name.endswith('.drawio.svg') or not source.is_file():
        raise ValueError(f'object {node.get("id")} の元の図が無い: {source}')
    if next(imports(definition(source)), None) is not None:
        raise ValueError(f'object {node.get("id")} は動線図を取り込めない: {source}')
    return source


def vertex(node):
    cells = [cell for cell in node if cell.tag == 'mxCell' and cell.get('vertex') == '1']
    if len(cells) != 1:
        raise ValueError(f'object {node.get("id")} は vertex の mxCell をちょうど一つ持たない')
    return cells[0]


def data_uri(path):
    return PREFIX + base64.b64encode(path.read_bytes()).decode('ascii')
