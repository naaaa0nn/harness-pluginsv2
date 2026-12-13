"""画面の骨組みの参照、埋め込み形式、draw.io の定義を読む。"""

import base64
from pathlib import Path
import re
from urllib.parse import unquote
import xml.etree.ElementTree as ET
import zlib

LINK = r'\[([^\]]*)\]\(\s*(?:<([^>]+)>|([^\s)]+))(?:\s+"[^"]*")?\s*\)'
IMAGE = re.compile('!' + LINK)
INLINE_LINK = re.compile(LINK)
FENCE = re.compile(r'^ {0,3}(`{3,}|~{3,})\s*(.*)$')
PREFIX = 'data:image/svg+xml,'


def image_links(line):
    for match in IMAGE.finditer(line):
        yield match[1], match[2] or match[3]


def links(line):
    for match in INLINE_LINK.finditer(line):
        yield match[2] or match[3]


def markdown_lines(text):
    fence = None
    for number, line in enumerate(text.splitlines(), 1):
        match = FENCE.fullmatch(line)
        if fence is not None:
            if match and match[1].startswith(fence) and not match[2]:
                fence = None
        elif match:
            fence = match[1]
        else:
            yield number, re.sub(r'`+[^`]+`+', '', line)


def relative_path(document, link):
    decoded = unquote(link)
    path = Path(decoded)
    if not decoded.strip() or path.is_absolute() or re.match(r'^[\w+.-]+:', decoded):
        raise ValueError(f'相対パスを指定する: {link!r}')
    return (document.parent / path).resolve()


def is_svg(root):
    return root.tag in ('svg', '{http://www.w3.org/2000/svg}svg')


def definition(path):
    root = ET.parse(path).getroot()
    if path.name.endswith('.drawio.svg'):
        content = root.get('content')
        if not is_svg(root) or not content:
            return None
        root = ET.fromstring(content)
    if root.tag not in ('mxfile', 'mxGraphModel'):
        return None
    if path.name.endswith('.drawio.svg') and root.tag != 'mxfile':
        return None
    for diagram in root.iter('diagram'):
        if not len(diagram) and (diagram.text or '').strip():
            raw = zlib.decompress(base64.b64decode(diagram.text.strip(), validate=True), -15)
            diagram.append(ET.fromstring(unquote(raw.decode('utf-8'))))
            diagram.text = None
    return root


def imports(root):
    return (node for node in root.iter() if node.tag in ('UserObject', 'object') and 'skeleton' in node.attrib)


def source_figure(document, node):
    source = relative_path(document, node.get('skeleton'))
    if not source.name.endswith('.drawio.svg') or not source.is_file():
        raise ValueError(f'object {node.get("id")} の元の図が無い: {source}')
    return source


def vertex(node):
    cells = [cell for cell in node if cell.tag == 'mxCell' and cell.get('vertex') == '1']
    if len(cells) != 1:
        raise ValueError(f'object {node.get("id")} は vertex の mxCell をちょうど一つ持たない')
    return cells[0]


def data_uri(path):
    return PREFIX + base64.b64encode(path.read_bytes()).decode('ascii')
