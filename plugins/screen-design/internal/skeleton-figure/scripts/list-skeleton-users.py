#!/usr/bin/env python3
"""ある画面の骨組みの図を使っている資料と図を、案件の資料の根から逆引きして挙げる。

基準資料: 案件の資料の根の下にある Markdown と、`.drawio`、`.drawio.svg`
入力: 図の絶対パスと、探す根の絶対パス
合格述語（挙げる条件）:
  Markdown のインラインリンク（画像を含む）と図の `skeleton` 属性を相対パスとして解決する。
  渡した図にこれらの参照をたどって到達する資料と図を挙げる。
失敗時の診断: 図か根が無い、絶対パスでない、定義が読めないときに理由を出して終了コード 2
正例: 元の図を表示する資料と、元の図を取り込んだ動線図を表示する資料
反例: 別の状態の図だけを指す資料、コードブロックにだけ図の参照がある資料
意味評価として残す範囲: 挙がった資料の本文のどこが古くなったか、直し方

使い方: list-skeleton-users.py <図の絶対パス> <探す根の絶対パス>
"""
import argparse
from collections import defaultdict
import os
from pathlib import Path
import sys
import xml.etree.ElementTree as ET
import zlib

from skeleton_assets import definition, imports, links, markdown_lines, relative_path

SKIP = {'.git', 'node_modules'}


def files(root):
    for directory, names, children in os.walk(root):
        names[:] = [name for name in names if name not in SKIP]
        for child in children:
            yield Path(directory) / child


def references(path):
    if path.suffix == '.md':
        for _, line in markdown_lines(path.read_text(encoding='utf-8')):
            yield from links(line)
    elif path.name.endswith(('.drawio', '.drawio.svg')):
        try:
            model = definition(path)
        except (ET.ParseError, zlib.error, ValueError) as error:
            raise ValueError(f'図の定義を読めない: {path}: {error}') from error
        if model is not None:
            yield from (node.get('skeleton') for node in imports(model))


def users(figure, root):
    dependents = defaultdict(set)
    for path in files(root):
        for link in references(path):
            try:
                target = relative_path(path, link)
            except ValueError:
                continue
            dependents[target].add(path)

    documents, figures = set(), set()
    visited = {figure}
    pending = [figure]
    while pending:
        for path in dependents.get(pending.pop(), ()):
            if path.suffix == '.md':
                documents.add(path)
                continue
            target = path.resolve()
            if target not in visited:
                visited.add(target)
                figures.add(path)
                pending.append(target)
    return sorted(documents), sorted(figures)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('figure', type=Path)
    parser.add_argument('root', type=Path)
    args = parser.parse_args()
    if not (args.figure.is_absolute() and args.figure.name.endswith('.drawio.svg') and args.figure.is_file() and args.root.is_absolute() and args.root.is_dir()):
        print('FAIL: 実在する図と根を絶対パスで渡す', file=sys.stderr)
        return 2
    try:
        documents, figures = users(args.figure.resolve(), args.root)
    except (OSError, ValueError) as error:
        print(f'FAIL: {error}', file=sys.stderr)
        return 2
    for path in documents:
        print(f'資料: {path}')
    for path in figures:
        print(f'取り込んだ図: {path}')
    if not documents and not figures:
        print(f'使っているものは無い: {args.figure}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
