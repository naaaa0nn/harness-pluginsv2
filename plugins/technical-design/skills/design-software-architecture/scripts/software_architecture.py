#!/usr/bin/env python3
"""ソフトウェアアーキテクチャの資料の「壊れ方」と「検知と復旧の手順」の場面、「コンポーネント」「受け渡し」の表とシーケンス図を照合する。"""

import re
import sys
from pathlib import Path

HTML_COMMENT = re.compile(r"<!--.*?(?:-->|\Z)", re.DOTALL)
FAIL_ID = re.compile(r"\bFAIL-\d+\b")
PARTICIPANT = re.compile(r"^(?:create\s+)?(actor|participant)\s+(\S+?)(?:\s+as\s+(.+))?$")
MESSAGE = re.compile(r"^(\w+?)\s*(?:<<)?--?(?:>>|>|x|\))[+-]?\s*(\w+)\s*:\s*\S")


def plain(cell):
    return cell.replace("`", "").strip()


def parse(text):
    """見出しごとの表の行と、mermaid ブロックを行番号付きで返す。"""
    text = HTML_COMMENT.sub(lambda match: "\n" * match[0].count("\n"), text)
    tables, diagrams, section, block, language = {}, [], "", None, ""
    for number, raw in enumerate(text.splitlines(), 1):
        line = raw.strip()
        if line.startswith("```"):
            if block is None:
                block, language = [], line[3:].strip()
            else:
                if language == "mermaid":
                    diagrams.append(block)
                block = None
        elif block is not None:
            block.append((number, line))
        elif line.startswith("## "):
            section = line[3:].strip()
        elif line.startswith("|"):
            cells = [plain(cell) for cell in line.strip("|").split("|")]
            tables.setdefault(section, []).append((number, cells))
    # 見出し行と区切り行を除く
    return {name: rows[2:] for name, rows in tables.items()}, diagrams


def problems(text):
    tables, diagrams = parse(text)
    failures = {}
    for number, cells in tables.get("壊れ方", []):
        match = FAIL_ID.match(cells[0])
        if not match:
            yield number, "壊れる場面の先頭に FAIL-<番号> が無い"
        elif match[0] in failures:
            yield number, f"{match[0]} が {failures[match[0]]} 行目と重複している"
        else:
            failures[match[0]] = number

    responses = {}
    for number, cells in tables.get("検知と復旧の手順", []):
        for identifier in FAIL_ID.findall(cells[0]):
            responses[identifier] = number
    for identifier, number in failures.items():
        if identifier not in responses:
            yield number, f"{identifier} が「検知と復旧の手順」に無い"
    for identifier, number in responses.items():
        if identifier not in failures:
            yield number, f"{identifier} が「壊れ方」に無い"

    pairs = {frozenset(cells[:2]) for _, cells in tables.get("受け渡し", []) if len(cells) > 1}
    known = {cells[0] for _, cells in tables.get("コンポーネント", [])}.union(*pairs)

    for block in diagrams:
        if not any(line == "sequenceDiagram" for _, line in block):
            continue
        names, people, pointed = {}, set(), False
        for number, line in block:
            if match := PARTICIPANT.match(line):
                kind, alias, label = match.groups()
                names[alias] = plain(label or alias)
                if kind == "actor":
                    people.add(alias)
                elif names[alias] not in known:
                    yield number, f"{names[alias]} が「コンポーネント」にも「受け渡し」にも無い"
            elif match := MESSAGE.match(line):
                ends = match.groups()
                missing = [end for end in ends if end not in names]
                for end in missing:
                    yield number, f"{end} が actor にも participant にも宣言されていない"
                if missing or people.intersection(ends) or ends[0] == ends[1]:
                    continue
                pair = frozenset(names[end] for end in ends)
                if pair not in pairs:
                    yield number, f"{' と '.join(sorted(pair))} のやりとりが「受け渡し」に無い"
            for identifier in FAIL_ID.findall(line):
                pointed = True
                if identifier not in failures:
                    yield number, f"{identifier} が「壊れ方」に無い"
        if not pointed:
            yield block[0][0], "シーケンス図に FAIL-<番号> が無い"


def main():
    if len(sys.argv) != 2:
        print(f"usage: {Path(sys.argv[0]).name} <資料の絶対パス>", file=sys.stderr)
        return 2
    path = Path(sys.argv[1])
    if not path.is_absolute():
        print(f"FAIL: 資料を絶対パスで渡す: {path}", file=sys.stderr)
        return 2
    try:
        found = list(problems(path.read_text(encoding="utf-8")))
    except (OSError, UnicodeError) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        return 2
    for number, message in found:
        print(f"{path}:{number}: {message}", file=sys.stderr)
    if found:
        return 1
    print(f"OK: {path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
