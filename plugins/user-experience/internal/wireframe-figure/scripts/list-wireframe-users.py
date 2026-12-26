#!/usr/bin/env python3
"""ある画面のワイヤーフレームを使っている資料と図を、案件の資料の根から逆引きして挙げる。

基準資料: 案件の資料の根の下にある Markdown と、`.drawio`、`.drawio.svg`
入力: 図の絶対パスと、探す根の絶対パス
合格述語（挙げる条件）:
  Markdown のインラインリンク（画像を含む）と図の `wireframe` 属性を相対パスとして解決する。
  元の画面図、またはその図を直接取り込んだ動線図を参照する資料と、その動線図を挙げる。
  元の画面図を画像として載せた資料（画面の資料など）を指す資料も挙げる。リンクの # 以降は無視する。
失敗時の診断: 図か根が無い、絶対パスでない、定義が読めないときに理由を出して終了コード 2
正例: 元の図を表示する資料、元の図を取り込んだ動線図を表示する資料、画面の資料だけを指す動線の資料
反例: 別の画面の資料だけを指す資料、コードブロックにだけ図の参照がある資料
意味評価として残す範囲: 挙がった資料の本文のどこが古くなったか、直し方

使い方: list-wireframe-users.py <図の絶対パス> <探す根の絶対パス>
"""
import argparse
from collections import defaultdict
import os
from pathlib import Path
import sys

from wireframe_assets import IMAGE, definition, imports, links, markdown_lines, relative_path, source_figure

SKIP = {'.git', 'node_modules'}


def files(root):
    for directory, names, children in os.walk(root):
        names[:] = [name for name in names if name not in SKIP]
        for child in children:
            yield Path(directory) / child


def users(figure, root):
    definition(figure)
    documents_by_target = defaultdict(set)
    screens = set()
    figures = set()
    for path in files(root):
        if path.name.endswith(('.drawio', '.drawio.svg')):
            for node in imports(definition(path)):
                if source_figure(path, node) == figure:
                    figures.add(path.resolve())
        elif path.suffix == '.md':
            for _, line, _ in markdown_lines(path.read_text(encoding='utf-8')):
                shown = {match[2] or match[3] for match in IMAGE.finditer(line)}
                for link in links(line):
                    try:
                        target = relative_path(path, link.partition('#')[0])
                    except ValueError:
                        continue
                    documents_by_target[target].add(path)
                    if target == figure and link in shown:
                        screens.add(path.resolve())

    documents = set()
    for target in {figure} | figures | screens:
        documents.update(documents_by_target[target])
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
