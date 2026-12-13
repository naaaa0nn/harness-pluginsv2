#!/usr/bin/env python3
"""保存した画面の資料、UX の資料、変更の提案が、指す図を持ち、図が draw.io で直せて、本文の番号が図にあり、取り込んだ画面の骨組みが今の中身かを検査する。

基準資料: 渡された Markdown の資料と、その資料が相対パスで指す画像と、動線の骨組みが `skeleton` 属性で指す画面の骨組み
入力: 資料の絶対パス 1 つ
合格述語:
  1. 資料に Mermaid のコードブロック（```mermaid）が無い
  2. 資料が指す相対パスの画像は、すべて実在するファイルである
  3. 資料は `.drawio.svg` の図を一つ以上指し、どの図にも空でない代替テキストがある
  4. 指した `.drawio.svg` は、svg 要素の content 属性に draw.io の定義（mxfile）を埋め込んでいる
  5. 本文（コードの外）に書いた丸数字（①〜⑳）は、その段落の直前に置いた図の並びのどれかにある。図の番号は、丸数字を含む図形の文字か、
     ellipse の図形に書いた 1〜20 の数字である
  6. 定義の中で `skeleton` 属性を持つ object は、図のディレクトリからの相対パスで実在する `.drawio.svg` を指し、
     子の図形の style の `image=` が、指した図の今のバイト列の data URI（data:image/svg+xml,<base64>）と一致する
失敗時の診断: 違反した図のパスか行と理由
正例: 共通テスト領域の screen-design の test_skeleton_documents.py の、番号付きの画面の骨組みと、それを今の中身で取り込んだ図を指す資料
反例: Mermaid のブロック、実在しない図、代替テキストが空の図、定義を埋め込まない svg、図を一つも指さない資料、
  図に無い番号を本文が指す資料、元の画面の骨組みを直した後に取り込み直していない図
意味評価として残す範囲: 番号が指す要素と本文の説明が合っているか、課題と動線が議論に足りるか、置く理由と置かない理由の質、状態の分け方、図と本文の番号の対応、
  図の重なりと読みやすさ、どの画面のどの状態を動線に取り込むか

使い方: check-skeleton-doc.py <資料の絶対パス>
違反があれば理由を出力して終了コード 1。
"""
import argparse
from pathlib import Path
import re
import sys
import xml.etree.ElementTree as ET
import zlib

from skeleton_assets import IMAGE, data_uri, definition, image_links, imports, markdown_lines, relative_path, source_figure, vertex

CIRCLED = '①②③④⑤⑥⑦⑧⑨⑩⑪⑫⑬⑭⑮⑯⑰⑱⑲⑳'


def markers(mxfile):
    found = set()
    for node in mxfile.iter():
        value = (node.get('value') or node.get('label') or '').strip()
        found |= {char for char in value if char in CIRCLED}
        if value.isascii() and value.isdigit() and 1 <= int(value) <= 20 and 'ellipse' in (node.get('style') or ''):
            found.add(CIRCLED[int(value) - 1])
    return found


def stale(svg, mxfile):
    problems = []
    for node in imports(mxfile):
        try:
            source = source_figure(svg, node)
            style = vertex(node).get('style', '')
        except ValueError as error:
            problems.append(f'{svg}: {error}')
            continue
        images = [part.removeprefix('image=') for part in style.split(';') if part.startswith('image=')]
        if images != [data_uri(source)]:
            problems.append(f'{svg}: object {node.get("id")} は元の画面の骨組み {source.name} の今の中身と違う（取り込み直して書き出す）')
    return problems


def check(document):
    problems = []
    text = document.read_text(encoding='utf-8')
    figures = 0
    current, after_figure = set(), False
    for number, line, language in markdown_lines(text):
        if re.match(r'mermaid\b', language):
            problems.append(f'{document}:{number}: Mermaid は使わない')
        images = list(image_links(line))
        if images:
            if not after_figure:
                current = set()
            after_figure = True
        elif line.strip():
            after_figure = False
        for alt, link in images:
            if '://' in link:
                continue
            try:
                target = relative_path(document, link)
            except ValueError as error:
                problems.append(f'{document}:{number}: {error}')
                continue
            if not target.is_file():
                problems.append(f'{target}: 資料が指す図が無い')
                continue
            if not target.name.endswith('.drawio.svg'):
                continue
            figures += 1
            if not alt.strip():
                problems.append(f'{target}: 代替テキストが空')
            mxfile = definition(target)
            if mxfile is None:
                problems.append(f'{target}: draw.io の定義を埋め込んでいない（-e で書き出す）')
                continue
            current |= markers(mxfile)
            problems.extend(stale(target, mxfile))
        prose = IMAGE.sub('', line)
        for char in sorted({char for char in prose if char in CIRCLED}):
            if char not in current:
                problems.append(f'{document}:{number}: 本文の {char} が、直前の図に無い')
    if figures == 0:
        problems.append(f'{document}: .drawio.svg の図を一つも指していない')
    return problems


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('document', type=Path)
    args = parser.parse_args()
    if not args.document.is_absolute() or not args.document.is_file():
        print(f'FAIL: 資料の絶対パスを渡す: {args.document}', file=sys.stderr)
        return 1
    try:
        problems = check(args.document)
    except (OSError, ET.ParseError, zlib.error, ValueError) as error:
        problems = [f'{args.document}: 読めない図がある: {error}']
    for problem in problems:
        print(f'FAIL: {problem}', file=sys.stderr)
    if problems:
        return 1
    print(f'Skeleton document: passed ({args.document})')
    return 0


if __name__ == '__main__':
    sys.exit(main())
