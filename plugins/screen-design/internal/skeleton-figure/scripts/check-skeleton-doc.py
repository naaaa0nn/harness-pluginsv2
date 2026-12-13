#!/usr/bin/env python3
"""ローカル画像の実在と、編集できる図の定義・丸数字・同期を検査する。

使い方: check-skeleton-doc.py <資料の絶対パス> [--ux]
画面資料には編集可能な図が必要。UX 資料は既存画像も使えるため、--ux では図の種類で必須にしない。
本文の①〜㊿は同じ節の直前の図を指す。図には丸数字か、丸い図形の 1〜50 の数を置く。
skeleton 属性で取り込む画像は、編集可能な画面図の現在のバイト列と一致する必要がある。
違反があれば理由を出力して終了コード 1。
"""
import argparse
from pathlib import Path
import re
import sys
import unicodedata

from skeleton_assets import IMAGE, data_uri, definition, image_links, imports, markdown_lines, relative_path, source_figure, vertex

CIRCLED = '①②③④⑤⑥⑦⑧⑨⑩⑪⑫⑬⑭⑮⑯⑰⑱⑲⑳㉑㉒㉓㉔㉕㉖㉗㉘㉙㉚㉛㉜㉝㉞㉟㊱㊲㊳㊴㊵㊶㊷㊸㊹㊺㊻㊼㊽㊾㊿'
HEADING = re.compile(r'^ {0,3}#{1,6}(?:[ \t]|$)')


def markers(mxfile):
    found = set()
    for node in mxfile.iter():
        value = (node.get('value') or node.get('label') or '').strip()
        found |= {char for char in value if char in CIRCLED}
        if value.isascii() and value.isdigit() and 1 <= int(value) <= len(CIRCLED) and 'ellipse' in (node.get('style') or ''):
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


def check(document, *, ux=False):
    problems = []
    text = document.read_text(encoding='utf-8')
    figures = 0
    current, after_figure = set(), False
    for number, line in markdown_lines(text):
        if HEADING.match(line):
            current, after_figure = set(), False
            continue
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
            try:
                mxfile = definition(target)
            except ValueError as error:
                problems.append(str(error))
                continue
            current |= markers(mxfile)
            problems.extend(stale(target, mxfile))
        prose = IMAGE.sub('', line)
        for char in sorted(set(prose)):
            if char in CIRCLED:
                if char not in current:
                    problems.append(f'{document}:{number}: 本文の {char} が、直前の図に無い')
            else:
                name = unicodedata.name(char, '')
                if 'CIRCLED DIGIT' in name or 'CIRCLED NUMBER' in name:
                    problems.append(f'{document}:{number}: 本文の {char} は未対応の丸数字（①〜㊿を使う）')
    if figures == 0 and not ux:
        problems.append(f'{document}: .drawio.svg の図を一つも指していない')
    return problems


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('document', type=Path)
    parser.add_argument('--ux', action='store_true', help='既存画像を使う UX 資料では編集用図を必須にしない')
    args = parser.parse_args()
    if not args.document.is_absolute() or not args.document.is_file():
        print(f'FAIL: 資料の絶対パスを渡す: {args.document}', file=sys.stderr)
        return 1
    try:
        problems = check(args.document, ux=args.ux)
    except (OSError, ValueError) as error:
        problems = [f'{args.document}: 読めない図がある: {error}']
    for problem in problems:
        print(f'FAIL: {problem}', file=sys.stderr)
    if problems:
        return 1
    print(f'Skeleton document: passed ({args.document})')
    return 0


if __name__ == '__main__':
    sys.exit(main())
