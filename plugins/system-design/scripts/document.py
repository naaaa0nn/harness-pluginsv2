#!/usr/bin/env python3
"""本文が指すローカル画像と、編集に必要な draw.io の定義を検査する。"""

from __future__ import annotations

import base64
import json
import re
import sys
from pathlib import Path
from urllib.parse import unquote, urlsplit
import xml.etree.ElementTree as ET
import zlib

FENCE = re.compile(r"^ {0,3}(`{3,}|~{3,})[ \t]*(.*)$")
INLINE = re.compile(r"<!--|(?<!`)(`+)(?!`).*?(?<!`)\1(?!`)")
IMAGE = re.compile(r'(?<!\\)!\[([^\]]*)\]\(\s*(?:<([^>]+)>|([^\s)]+))(?:\s+"[^"]*")?\s*\)')
DRAWIO_SUFFIX = ".drawio.svg"


class ContractError(ValueError):
    """資料の図を表示または編集できないときの診断。"""


def markdown_lines(text: str):
    fence = ""
    comment = False
    for line in text.splitlines():
        marker = FENCE.fullmatch(line) if not comment else None
        if fence:
            if marker and marker[1].startswith(fence) and not marker[2].strip():
                fence = ""
            continue
        if marker:
            fence = marker[1]
            continue
        visible = []
        while line:
            if comment:
                _, end, line = line.partition("-->")
                comment = not end
                continue
            token = INLINE.search(line)
            if token is None:
                visible.append(line)
                break
            visible.append(line[:token.start()])
            comment = token[0] == "<!--"
            if not comment:
                visible.append(" ")
            line = line[token.end():]
        yield "".join(visible)


def check_definition(path: Path, link: str) -> None:
    try:
        svg = ET.parse(path).getroot()
        if svg.tag not in ("svg", "{http://www.w3.org/2000/svg}svg"):
            raise ValueError("SVG 要素が無い")
        mxfile = ET.fromstring(svg.get("content", ""))
        diagrams = mxfile.findall("diagram")
        if mxfile.tag != "mxfile" or not diagrams:
            raise ValueError("mxfile にページが無い")
        has_drawing = False
        for diagram in diagrams:
            model = diagram.find("mxGraphModel")
            if model is None and not len(diagram):
                payload = base64.b64decode((diagram.text or "").strip(), validate=True)
                model = ET.fromstring(unquote(zlib.decompress(payload, -15).decode("utf-8")))
            if model is None or model.tag != "mxGraphModel" or model.find("root/mxCell") is None:
                raise ValueError("ページにグラフの構造が無い")
            has_drawing |= any(cell.get("vertex") == "1" or cell.get("edge") == "1"
                               for cell in model.findall("root//mxCell"))
        if not has_drawing:
            raise ValueError("編集する図形や線が無い")
    except (ET.ParseError, ValueError, zlib.error) as error:
        raise ContractError(f"図の draw.io の定義を読めない: {link}: {error}") from error


def check(path_text: str, *, leading_diagram: bool) -> dict:
    path = Path(path_text)
    if not path.is_absolute() or not path.is_file():
        raise ContractError(f"実在する資料を絶対パスで渡す: {path_text}")
    assets = path.with_suffix(".assets").resolve()
    diagrams = []
    for line in markdown_lines(path.read_text(encoding="utf-8")):
        for image in IMAGE.finditer(line):
            alt = image[1]
            link = image[2] or image[3]
            url = urlsplit(link)
            if url.scheme in ("http", "https") or url.netloc:
                continue
            image_path = Path(unquote(url.path))
            if url.scheme or image_path.is_absolute():
                raise ContractError(f"図は相対パスで指定する: {link}")
            target = (path.parent / image_path).resolve()
            if not target.is_file():
                raise ContractError(f"図のファイルが無い: {link}")
            if image_path.name.endswith(DRAWIO_SUFFIX):
                if target.parent != assets:
                    raise ContractError(f"図が <資料名>.assets/ に無い: {link}")
                if not alt.strip():
                    raise ContractError(f"図の代替テキストが空: {link}")
                check_definition(target, link)
                diagrams.append(link)
    if leading_diagram and not diagrams:
        raise ContractError("編集できるローカルの構成図が無い")
    return {"verified": True, "diagrams": diagrams}

def main(*, leading_diagram: bool = False) -> int:
    if len(sys.argv) != 2:
        print(f"usage: {Path(sys.argv[0]).name} <資料の絶対パス>", file=sys.stderr)
        return 2
    try:
        result = check(sys.argv[1], leading_diagram=leading_diagram)
    except (ValueError, OSError) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        return 2
    print(json.dumps(result, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
