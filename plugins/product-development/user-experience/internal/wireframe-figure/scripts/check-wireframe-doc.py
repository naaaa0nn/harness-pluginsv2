#!/usr/bin/env python3
"""ローカル画像の実在、編集できる図の定義・丸数字・同期、状態図と本文の一致を検査する。

使い方: check-wireframe-doc.py <資料の絶対パス> [--ux]
画面資料には編集可能な図が必要。UX 資料は既存画像も使えるため、--ux では図の種類で必須にしない。
本文の①〜㊿は同じ節の直前の図を指す。図には丸数字か、丸い図形の 1〜50 の数を置く。
番号の照合は、直前の図の編集用定義を読み取れる場合に行う。
wireframe 属性で取り込む画像は、編集可能な画面図の現在のバイト列と一致する必要がある。
画面資料では、状態図の状態と「状態ごとの画面」の見出しを照合し、操作の表の「出る状態」が見出しにあることと、どの状態からも出られることを確かめる。
状態図が要るかは判定しない。状態が複数あるのに、図も「## 状態遷移」の「該当なし。<理由>」も無いときだけ、書き忘れとして知らせる。
状態図があるときは、「## 状態遷移」の節があることを確かめる。
違反があれば理由を出力して終了コード 1。
"""
import argparse
from pathlib import Path
import re
import sys
import unicodedata

from wireframe_assets import IMAGE, data_uri, definition, imports, markdown_lines, relative_path, source_figure, vertex

CIRCLED = '①②③④⑤⑥⑦⑧⑨⑩⑪⑫⑬⑭⑮⑯⑰⑱⑲⑳㉑㉒㉓㉔㉕㉖㉗㉘㉙㉚㉛㉜㉝㉞㉟㊱㊲㊳㊴㊵㊶㊷㊸㊹㊺㊻㊼㊽㊾㊿'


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
            problems.append(f'{svg}: object {node.get("id")} は元の画面のワイヤーフレーム {source.name} の今の中身と違う（取り込み直して書き出す）')
    return problems


def marker_problems(prose, current, location):
    for char in sorted(set(prose)):
        if char in CIRCLED:
            if current is not None and char not in current:
                yield f'{location}: 本文の {char} が、直前の図に無い'
        else:
            name = unicodedata.name(char, '')
            if 'CIRCLED DIGIT' in name or 'CIRCLED NUMBER' in name:
                yield f'{location}: 本文の {char} は未対応の丸数字（①〜㊿を使う）'


STATES = '状態ごとの画面'
OPERATIONS = '操作'
EVERY = 'どの状態にも'
MOVES = '状態遷移'
WAIVED = re.compile(r'^該当なし。\s*[^\s<]')
STATE = re.compile(r'^state\s+"([^"]+)"\s+as\s+(\w+)$')
CHOICE = re.compile(r'^state\s+(\w+)\s+<<\w+>>$')
MOVE = re.compile(r'^(\[\*\]|\w+)\s*-->\s*(\[\*\]|\w+)\s*(?::\s*(.+))?$')


def shown_states(cell, headings):
    """「出る状態」の欄を、状態の名前に分ける。名前が「、」を含むことがあるので、見出しにある長い名前から当てる。"""
    rest, found = re.sub(r'（[^）]*）', '', cell).strip(), set()
    while rest:
        name = next((name for name in sorted(headings, key=len, reverse=True) if (rest + '、').startswith(name + '、')), rest.split('、')[0])
        rest = rest[len(name) + 1:].strip()
        if name:
            found.add(name.strip())
    return found


def state_problems(document, text):
    """状態の見出しと、状態図の状態、操作の表の「出る状態」を照合し、出られない状態を見つける。"""
    text = re.sub(r'<!--.*?(?:-->|\Z)', '', text, flags=re.DOTALL)
    diagrams = [body for body in re.findall(r'^```mermaid\s*\n(.*?)^```', text, re.DOTALL | re.MULTILINE)
                if body.lstrip().startswith('stateDiagram')]
    prose = re.sub(r'^```.*?^```', '', text, flags=re.DOTALL | re.MULTILINE)
    headings, operations, section, column, waived, titled = set(), [], None, None, False, False
    for line in map(str.strip, prose.splitlines()):
        if line.startswith('## '):
            section = line[3:].strip()
            titled = titled or section == MOVES
        if section == MOVES and WAIVED.match(line):
            waived = True
        if section == STATES and line.startswith('### '):
            headings.add(line[4:].strip())
        if section != OPERATIONS:
            continue
        cells = [cell.strip() for cell in line.strip('|').split('|')] if line.startswith('|') else []
        if not cells:
            column = None
        elif cells[0] == '操作':
            column = cells.index('出る状態') if '出る状態' in cells else None
            if column is None:
                yield f'{document}: 操作の表に「出る状態」の列が無い'
        elif column is not None and len(cells) > column and set(cells[0]) - set(':-'):
            operations.append((cells[0], cells[column]))
    reachable = set()
    for operation, cell in operations:
        shown = shown_states(cell, headings)
        if not shown:
            yield f'{document}: 操作「{operation}」の「出る状態」が空'
        reachable |= headings if EVERY in shown else shown
        for name in sorted(shown - headings - {EVERY}):
            yield f'{document}: 操作「{operation}」の「出る状態」にある「{name}」が、「{STATES}」の見出しに無い'
    if not diagrams:
        if len(headings) > 1 and not waived:
            yield f'{document}: 状態が複数あるのに、状態図も、「## {MOVES}」の「該当なし。<理由>」も無い'
        return
    if not titled:
        yield f'{document}: 状態図があるのに、「## {MOVES}」の節が無い'
    names, known, labels = {}, {'[*]'}, []
    for line in (line.strip() for body in diagrams for line in body.splitlines()):
        if match := STATE.match(line):
            names[match[2]] = match[1]
        elif match := CHOICE.match(line):
            known.add(match[1])
        elif match := MOVE.match(line):
            labels.append(match)
    known |= names.keys()
    for name in sorted(headings - set(names.values())):
        yield f'{document}: 状態「{name}」が状態図に無い'
    for name in sorted(set(names.values()) - headings):
        yield f'{document}: 状態図の「{name}」に対応する見出しが「{STATES}」に無い'
    for name in sorted({end for match in labels for end in (match[1], match[2])} - known):
        yield f'{document}: 状態図の {name} が宣言されていない'
    for name in sorted(names.keys() - {match[2] for match in labels if match[1] != match[2]}):
        yield f'{document}: 状態「{names[name]}」へ入る矢印が無い'
    leaving = {names.get(match[1]) for match in labels if match[1] != match[2]}
    for name in sorted(headings & set(names.values()) - leaving - reachable):
        yield f'{document}: 状態「{name}」から出る矢印も、操作の表の操作も無い'


def check(document, *, ux=False):
    problems = []
    text = document.read_text(encoding='utf-8')
    figures = 0
    current = set()
    for number, line, heading in markdown_lines(text):
        if heading:
            current = set()
            continue
        location = f'{document}:{number}'
        end = 0
        for image in IMAGE.finditer(line):
            problems.extend(marker_problems(line[end:image.start()], current, location))
            end = image.end()
            alt, link = image[1], image[2] or image[3]
            current = set()
            if '://' in link:
                continue
            try:
                target = relative_path(document, link)
            except ValueError as error:
                problems.append(f'{location}: {error}')
                continue
            if not target.is_file():
                problems.append(f'{target}: 資料が指す図が無い')
                continue
            if not alt.strip():
                problems.append(f'{target}: 代替テキストが空')
            if not target.name.endswith('.drawio.svg'):
                current = None  # 既存画像には照合できる編集用定義が無い。
                continue
            figures += 1
            try:
                mxfile = definition(target)
            except ValueError as error:
                problems.append(str(error))
                continue
            current = markers(mxfile)
            problems.extend(stale(target, mxfile))
        problems.extend(marker_problems(line[end:], current, location))
    if not ux:
        problems.extend(state_problems(document, text))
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
    print(f'Wireframe document: passed ({args.document})')
    return 0


if __name__ == '__main__':
    sys.exit(main())
