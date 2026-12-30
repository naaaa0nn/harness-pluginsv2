#!/usr/bin/env python3
"""画面の図を表示するか、その図を使う資料を指す Markdown を列挙する。"""
import argparse
from collections import defaultdict
import os
from pathlib import Path
import sys

from wireframe_assets import IMAGE, definition, links, local_target, markdown_lines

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
    for path in files(root):
        if path.suffix != ".md":
            continue
        for _, line, _ in markdown_lines(path.read_text(encoding="utf-8")):
            shown = {match[2] or match[3] for match in IMAGE.finditer(line)}
            for link in links(line):
                target = local_target(path, link)
                if target is None:
                    continue
                documents_by_target[target].add(path)
                if target == figure and link in shown:
                    screens.add(path.resolve())

    documents = set(documents_by_target[figure])
    for screen in screens:
        documents.update(documents_by_target[screen])
    return sorted(documents)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('figure', type=Path)
    parser.add_argument('root', type=Path)
    args = parser.parse_args()
    if not (args.figure.is_absolute() and args.figure.name.endswith('.drawio.svg') and args.figure.is_file() and args.root.is_absolute() and args.root.is_dir()):
        print('FAIL: 実在する図と根を絶対パスで渡す', file=sys.stderr)
        return 2
    try:
        documents = users(args.figure.resolve(), args.root)
    except (OSError, ValueError) as error:
        print(f'FAIL: {error}', file=sys.stderr)
        return 2
    for path in documents:
        print(f'資料: {path}')
    if not documents:
        print(f'使っているものは無い: {args.figure}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
