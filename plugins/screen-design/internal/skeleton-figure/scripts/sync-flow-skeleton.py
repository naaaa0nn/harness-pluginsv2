#!/usr/bin/env python3
"""動線の骨組みの draw.io の定義に、元にした画面の骨組みの図を今の中身で取り込み直す。

動線の骨組みの中で、属性 `skeleton` を持つ object（draw.io の UserObject か object）は、
元にした画面の骨組みの図を一枚の画像として持つ。`skeleton` の値は、定義を持つファイルのディレクトリから
元の `.drawio.svg` への相対パスである。この script は、その object の図形の style の `image=` を、
元の図の今のバイト列から作った data URI に置き換える。図形の位置、大きさ、ほかの style、
重ねた矢印と札には触れない。

基準資料: 動線の骨組みの `.drawio`（圧縮しない XML）と、`skeleton` が指す画面の骨組みの `.drawio.svg`
入力: `.drawio` の絶対パス 1 つ
合格述語:
  1. `skeleton` を持つ object が一つ以上あり、どれも子に vertex の mxCell をちょうど一つ持つ
  2. `skeleton` が指すファイルが実在し、名前が `.drawio.svg` で終わる
  3. 置き換えた後の style の `image=` は `data:image/svg+xml,<元のファイルの base64>` と一致する
失敗時の診断: 違反した object の id と理由。失敗したらファイルを書き換えない
正例: 共通テスト領域の screen-design の test_skeleton_documents.py の、画面の骨組みを取り込んだ動線の骨組み
反例: `skeleton` が無い定義、指す図が無い、子の mxCell が無い
意味評価として残す範囲: どの画面のどの状態を取り込むか、矢印の引き方、動線と本文の対応

使い方: sync-flow-skeleton.py <動線の骨組みの .drawio の絶対パス>
書き換えたら、draw.io Desktop の CLI で `.drawio.svg` へ書き出し直す。
"""
import argparse
import os
from pathlib import Path
import stat
import sys
import tempfile
import xml.etree.ElementTree as ET

from skeleton_assets import data_uri, imports, source_figure, vertex


def with_image(style, uri):
    parts = [part for part in style.split(';') if part and not part.startswith(('image=', 'shape='))]
    return ';'.join(['shape=image', *parts, 'image=' + uri, ''])


def replace_definition(target, tree):
    with tempfile.NamedTemporaryFile(dir=target.parent, prefix=f'.{target.name}.', delete=False) as staging:
        temporary = Path(staging.name)
        try:
            tree.write(staging, encoding='utf-8', xml_declaration=False)
            staging.flush()
            os.fchmod(staging.fileno(), stat.S_IMODE(target.stat().st_mode))
            os.replace(temporary, target)
        finally:
            temporary.unlink(missing_ok=True)


def sync(definition):
    if not definition.is_absolute() or definition.suffix != '.drawio' or definition.is_symlink() or not definition.is_file():
        raise ValueError(f'実在する .drawio の絶対パスを渡す: {definition}')
    tree = ET.parse(definition)
    root = tree.getroot()
    if root.tag not in ('mxfile', 'mxGraphModel') or any(not len(diagram) and (diagram.text or '').strip() for diagram in root.iter('diagram')):
        raise ValueError(f'{definition}: 圧縮していない draw.io の定義を渡す')
    objects = list(imports(root))
    if not objects:
        raise ValueError(f'{definition}: skeleton を持つ object が無い')
    changed = False
    for node in objects:
        cell = vertex(node)
        old_style = cell.get('style', '')
        style = with_image(old_style, data_uri(source_figure(definition, node)))
        if style != old_style:
            cell.set('style', style)
            changed = True
    if changed:
        replace_definition(definition, tree)
    return len(objects)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('definition', type=Path)
    args = parser.parse_args()
    try:
        count = sync(args.definition)
    except (ValueError, OSError, ET.ParseError) as error:
        print(f'FAIL: {error}', file=sys.stderr)
        return 1
    print(f'Flow skeleton: {count} 枚の画面の骨組みを取り込み直した ({args.definition})')
    return 0


if __name__ == '__main__':
    sys.exit(main())
