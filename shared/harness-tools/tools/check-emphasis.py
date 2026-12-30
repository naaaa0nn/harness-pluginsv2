#!/usr/bin/env python3
"""追跡している Markdown の太字の ** が、表示で開き・閉じの組になるかを検査する。

入力: Git の作業ツリーのルートの絶対パス。追跡している .md を、作業ツリーの内容で読む。
対象: 段落、見出し、箇条書きの項目、引用、表のセル。段落の中の改行をまたぐ太字も一組として読む。
合格述語: 前から順に開き・閉じと交互に読んだ ** が、その位置で開ける・閉じられ、余らない。
  約物の直後の ** は、後ろが空白か約物でなければ閉じない。「**終わる。**次」は太字にならず、** がそのまま表示される。
見ないもの: front matter、コードブロック、インラインコード、HTML コメント、\\ で打ち消した *、* が一つか三つ以上の強調、
  太字にする範囲の意味の妥当性。
資料が一つも無ければ、何も確かめていないので不合格にする。
失敗時の診断: 資料の位置と、組にならない ** の前後を一行ずつ示して終了コード 1。
"""

from __future__ import annotations

import argparse
import re
import subprocess
import sys
import unicodedata
from importlib import import_module
from pathlib import Path

links = import_module("check-links")

FRONT_MATTER = re.compile(r"\A---\n.*?\n---(?=\n|\Z)", re.DOTALL)
STRONG = re.compile(r"(?<!\*)\*\*(?!\*)")
# 前の行の続きにならない行。
STARTS_BLOCK = re.compile(r"^[ \t]*(?:[-+*][ \t]|[0-9]+[.)][ \t]|#{1,6}[ \t]|\|)")
ENDS_BLOCK = re.compile(r"^[ \t]*(?:#{1,6}[ \t]|\|)")


def visible(text: str) -> str:
    """表示で ** にならない所を、位置を保って伏せる。コードと打ち消した文字は、隣の ** から見て約物である。"""
    text = FRONT_MATTER.sub(lambda match: links.blank(match[0]), text)
    text = links.SKIPPED_OR_COMMENT.sub(
        lambda match: re.sub(r"[^\n]", ".", match[0]) if match["code"] else links.blank(match[0]), text)
    return re.sub(r"\\[!-/:-@\[-`{-~]", "..", text)


def blocks(text: str):
    """太字の組が閉じる範囲ごとに、始まりの位置と文字列を返す。"""
    start = position = 0
    for line in text.splitlines(keepends=True):
        body = links.QUOTE.sub("", line)
        if not body.strip() or STARTS_BLOCK.match(body):
            yield start, text[start:position]
            start = position
        position += len(line)
        if body.lstrip().startswith("|"):
            for cell in re.finditer(r"[^|]+", line):
                yield start + cell.start(), cell[0]
            start = position
        elif ENDS_BLOCK.match(body):
            yield start, text[start:position]
            start = position
    yield start, text[start:]


def broken(block: str) -> int | None:
    """組にならない最初の ** の位置を返す。"""
    def punctuation(character: str) -> bool:
        return unicodedata.category(character)[0] in "PS"

    opened = None
    for mark in STRONG.finditer(block):
        before, after = block[:mark.start()][-1:] or " ", block[mark.end():][:1] or " "
        opens = not after.isspace() and (not punctuation(after) or before.isspace() or punctuation(before))
        closes = not before.isspace() and (not punctuation(before) or after.isspace() or punctuation(after))
        if not (opens if opened is None else closes):
            return mark.start()
        opened = mark.start() if opened is None else None
    return opened


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("repository", type=Path)
    root = parser.parse_args().repository.resolve()
    failures = documents = 0
    try:
        for name in links.git_files(root):
            source = root / name
            if source.suffix != ".md" or not source.is_file():
                continue
            documents += 1
            text = source.read_text(encoding="utf-8")
            for start, block in blocks(visible(text)):
                if (at := broken(block)) is None:
                    continue
                failures += 1
                at += start
                line = text.count("\n", 0, at) + 1
                near = text[max(0, at - 12):at + 14].replace("\n", " ")
                print(f"FAIL: {source}:{line}: 太字の ** が組にならない: {near}", file=sys.stderr)
    except (OSError, UnicodeError, subprocess.CalledProcessError) as error:
        print(f"FAIL: 読めない: {error}", file=sys.stderr)
        return 1
    if not documents:
        print(f"FAIL: 検査する資料が無い: {root}", file=sys.stderr)
        return 1
    if failures:
        print(f"太字: {failures} 件が不合格", file=sys.stderr)
        return 1
    print(f"太字: {documents} 資料が合格")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
