#!/usr/bin/env python3
"""動線の骨組みの draw.io の定義に、元にした画面の骨組みの図を今の中身で取り込み直す。

動線の骨組みの中で、属性 `skeleton` を持つ object（draw.io の UserObject か object）は、
元にした画面の骨組みの図を一枚の画像として持つ。`skeleton` の値は、定義を持つファイルのディレクトリから
元の `.drawio.svg` への相対パスである。この script は、その object の図形の style の `image=` を、
元の図の今のバイト列から作った data URI に置き換える。図形の位置、大きさ、ほかの style、
重ねた矢印と札には触れない。

基準資料: 動線の骨組みの `.drawio` または編集可能な `.drawio.svg` と、`skeleton` が指す画面の骨組み
入力: 動線図の絶対パス 1 つ
合格述語:
  1. `skeleton` を持つ object が一つ以上あり、どれも子に vertex の mxCell をちょうど一つ持つ
  2. `skeleton` が指すファイルが実在し、名前が `.drawio.svg` で終わる
  3. 置き換えた後の style の `image=` は `data:image/svg+xml,<元のファイルの base64>` と一致する
失敗時の診断: 違反したファイルか object と理由。失敗時は既存ファイルを保全する
正例: 画面を取り込んだ動線図。SVG だけがあれば埋め込み定義から同じ場所に `.drawio` を作る
反例: 指す図が無い、子の mxCell が無い、SVG から取り出す先に既存の `.drawio` がある
意味評価として残す範囲: どの画面のどの状態を取り込むか、矢印の引き方、動線と本文の対応

使い方: sync-flow-skeleton.py <動線図の絶対パス>
出力した `.drawio` を draw.io Desktop で `.drawio.svg` に書き出す。
"""
import argparse
import os
from pathlib import Path
import stat
import sys
import tempfile
import xml.etree.ElementTree as ET

import zlib

from skeleton_assets import data_uri, definition, imports, source_figure, vertex


def with_image(style, uri):
    parts = [part for part in style.split(';') if part and not part.startswith(('image=', 'shape='))]
    return ';'.join(['shape=image', *parts, 'image=' + uri, ''])


def write_definition(target, tree, *, create, mode):
    with tempfile.NamedTemporaryFile(dir=target.parent, prefix=f'.{target.name}.', delete=False) as staging:
        temporary = Path(staging.name)
        try:
            tree.write(staging, encoding='utf-8', xml_declaration=False)
            staging.flush()
            os.fchmod(staging.fileno(), mode)
            if create:
                os.link(temporary, target)
            else:
                os.replace(temporary, target)
        finally:
            temporary.unlink(missing_ok=True)


def sync(figure):
    from_svg = figure.name.endswith('.drawio.svg')
    if not figure.is_absolute() or not figure.name.endswith(('.drawio', '.drawio.svg')) or figure.is_symlink() or not figure.is_file():
        raise ValueError(f'実在する .drawio または .drawio.svg の絶対パスを渡す: {figure}')
    target = figure.with_suffix('') if from_svg else figure
    if from_svg and (target.exists() or target.is_symlink()):
        raise ValueError(f'{target}: 既存の .drawio を同期の入力に使う')
    root = definition(figure)
    if root is None:
        raise ValueError(f'{figure}: draw.io の定義を読めない')
    objects = list(imports(root))
    if not objects:
        raise ValueError(f'{figure}: skeleton を持つ object が無い')
    changed = False
    for node in objects:
        cell = vertex(node)
        old_style = cell.get('style', '')
        style = with_image(old_style, data_uri(source_figure(figure, node)))
        if style != old_style:
            cell.set('style', style)
            changed = True
    if changed or from_svg:
        write_definition(target, ET.ElementTree(root), create=from_svg, mode=stat.S_IMODE(figure.stat().st_mode))
    return len(objects)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('definition', type=Path)
    args = parser.parse_args()
    try:
        count = sync(args.definition)
    except (ValueError, OSError, ET.ParseError, zlib.error) as error:
        print(f'FAIL: {error}', file=sys.stderr)
        return 1
    target = args.definition.with_suffix('') if args.definition.name.endswith('.drawio.svg') else args.definition
    print(f'Flow skeleton: {count} 枚の画面の骨組みを取り込み直した ({target})')
    return 0


if __name__ == '__main__':
    sys.exit(main())
