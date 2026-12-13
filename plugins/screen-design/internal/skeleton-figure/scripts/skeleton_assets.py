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
INLINE = re.compile(r"<!--|(?<!`)(`+)(?!`).*?(?<!`)\1(?!`)")
PREFIX = 'data:image/svg+xml,'


def image_links(line):
    for match in IMAGE.finditer(line):
        yield match[1], match[2] or match[3]


def links(line):
    for match in INLINE_LINK.finditer(line):
        yield match[2] or match[3]


def markdown_lines(text):
    fence = None
    comment = False
    for number, line in enumerate(text.splitlines(), 1):
        match = FENCE.fullmatch(line) if not comment else None
        if fence is not None:
            if match and match[1].startswith(fence) and not match[2]:
                fence = None
            continue
        if match:
            fence = match[1]
            continue
        visible = []
        while line:
            if comment:
                _, end, line = line.partition('-->')
                comment = not end
                continue
            token = INLINE.search(line)
            if token is None:
                visible.append(line)
                break
            visible.append(line[:token.start()])
            comment = token[0] == '<!--'
            if not comment:
                visible.append(' ')
            line = line[token.end():]
        yield number, ''.join(visible)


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
    return (node for node in root.iter() if node.tag in ('UserObject', 'object') and 'skeleton' in node.attrib)


def source_figure(document, node):
    source = relative_path(document, node.get('skeleton'))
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
