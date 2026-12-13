#!/usr/bin/env python3
"""ある画面の骨組みの図を使っている資料と図を、案件の資料の根から逆引きして挙げる。

基準資料: 案件の資料の根の下にある Markdown と、`.drawio`、`.drawio.svg`
入力: 図の絶対パスと、探す根の絶対パス
合格述語（挙げる条件）:
  1. Markdown の画像の相対リンクを、その Markdown のディレクトリから解決した先が、渡した図と同じファイルである
  2. `.drawio` か `.drawio.svg` の定義（svg なら content 属性に埋め込んだ mxfile）の中の `skeleton` 属性を、
     そのファイルのディレクトリから解決した先が、渡した図と同じファイルである
失敗時の診断: 図か根が無い、絶対パスでないときに理由を出して終了コード 2。使っているものが無いときは、そう出して終了コード 0
正例: 共通テスト領域の screen-design の test_skeleton_documents.py の、一つの画面の図を二つの UX の資料と一つの取り込んだ図が使う根
反例: 別の図を指す資料、リンクの切れた資料は挙げない
意味評価として残す範囲: 挙がった資料の本文のどこが古くなったか、直し方

使い方: list-skeleton-users.py <図の絶対パス> <探す根の絶対パス>
"""
import argparse
import os
from pathlib import Path
import sys
import xml.etree.ElementTree as ET
import zlib

from skeleton_assets import definition, image_links, imports, markdown_lines, relative_path

SKIP = {'.git', 'node_modules'}


def files(root):
    for directory, names, children in os.walk(root):
        names[:] = [name for name in names if name not in SKIP]
        for child in children:
            yield Path(directory) / child


def matching_link(path, link, figure):
    try:
        return relative_path(path, link) == figure
    except ValueError:
        return False


def users(figure, root):
    documents, figures = [], []
    for path in files(root):
        if path.suffix == '.md':
            lines = markdown_lines(path.read_text(encoding='utf-8', errors='replace'))
            if any(matching_link(path, link, figure) for _, line, _ in lines for _, link in image_links(line)):
                documents.append(path)
        elif path.name.endswith(('.drawio', '.drawio.svg')) and path.resolve() != figure:
            try:
                model = definition(path)
            except (ET.ParseError, zlib.error, ValueError) as error:
                print(f'WARN: 図の定義を読めない: {path}: {error}', file=sys.stderr)
                continue
            if model is not None and any(matching_link(path, node.get('skeleton'), figure) for node in imports(model)):
                figures.append(path)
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
    except OSError as error:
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
