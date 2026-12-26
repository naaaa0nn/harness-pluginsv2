#!/usr/bin/env python3
"""形式モデルの置き場に、形式検証の範囲が書かれているかを判定する。

使い方: python3 -I verification_scope.py check <資料のディレクトリ>
渡したディレクトリの下にある *.als と *.qnt、形式検証の範囲.md を探し、次を判定する。
  形式モデルと同じディレクトリに 形式検証の範囲.md がある。
  資料（*.md）の無いディレクトリは、形式モデルを分けた層とみなし、上の資料のあるディレクトリで探す。
  「調べること」と「調べないと決めたこと」の節がある。
  「調べること」の表に、すべての欄を書いた行が一つ以上ある。
  「調べないと決めたこと」の各行に、理由と、分からないままのことが書かれている。
  すべて調べたなら、表の代わりに「該当なし。<理由>」の一行がある。
理由が妥当か、範囲が十分かは判定しない。
違反があれば終了コード 1、ディレクトリか資料を読めなければ 2。
"""

import argparse
import re
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "internal/knowledge/scripts"))
from bdd_format import cells, split_fences

SCOPE = "形式検証の範囲.md"
MODELS = {".als", ".qnt"}
INCLUDED, EXCLUDED = "調べること", "調べないと決めたこと"
TARGET = ("崩れてはいけない結果", "重大とする根拠", "動かす行いと出来事", "件数と手数")
SUBJECT, REQUIRED = "調べないこと", ("理由", "分からないままのこと")
COMMENT = re.compile(r"<!--.*?(?:-->|\Z)", re.DOTALL)
HEADING = re.compile(r"^#{1,2}\s+(.*?)\s*$")
# 空欄、横線だけ、ひな形の <…> のまま。
BLANK = re.compile(r"[-‐–—―ー－\s]*|<[^<>]*>")
NONE = re.compile(r"該当なし。\s*(.*)")


def scope_directory(directory, root):
    while directory != root and not any(directory.glob("*.md")):
        directory = directory.parent
    return directory


def sections(text):
    text = COMMENT.sub(lambda match: "\n" * match[0].count("\n"), text)
    found, current = {}, None
    for number, line in split_fences(text.splitlines())[0]:
        if match := HEADING.match(line):
            current = found.setdefault(match[1], [])
        elif current is not None:
            current.append((number + 1, line.strip()))
    return found


def included_problems(lines):
    table = [(number, cells(line)) for number, line in lines if line.startswith("|")]
    if not table:
        yield 1, f"「{INCLUDED}」に表が無い"
        return
    number, header = table[0]
    if missing := [name for name in TARGET if name not in header]:
        yield number, f"「{INCLUDED}」の表に列が無い: {'、'.join(missing)}"
        return
    rows = (row + [""] * (len(header) - len(row)) for _, row in table[2:])
    if not any(all(not BLANK.fullmatch(row[header.index(name)]) for name in TARGET) for row in rows):
        yield number, f"「{INCLUDED}」の表に、すべての欄を書いた行が無い"


def excluded_problems(lines):
    table = [(number, cells(line)) for number, line in lines if line.startswith("|")]
    if not table:
        if not any((match := NONE.fullmatch(line)) and not BLANK.fullmatch(match[1]) for _, line in lines):
            yield 1, f"「{EXCLUDED}」に表も「該当なし。<理由>」の一行も無い"
        return
    number, header = table[0]
    if missing := [name for name in (SUBJECT, *REQUIRED) if name not in header]:
        yield number, f"「{EXCLUDED}」の表に列が無い: {'、'.join(missing)}"
        return
    if len(table) < 3:
        yield number, f"「{EXCLUDED}」の表に行が無い（すべて調べたなら、表の代わりに「該当なし。<理由>」の一行を書く）"
    for number, row in table[2:]:
        row += [""] * (len(header) - len(row))
        for name in (SUBJECT, *REQUIRED):
            if BLANK.fullmatch(row[header.index(name)]):
                yield number, f"「{EXCLUDED}」の「{name}」が書かれていない"


def problems(root):
    scopes = set(root.rglob(SCOPE))
    models = sorted(path for path in root.rglob("*") if path.suffix in MODELS and path.is_file())
    if not scopes and not models:
        yield f"{root}: 形式モデルも {SCOPE} も無い"
    for directory in sorted({scope_directory(model.parent, root) for model in models}):
        if directory / SCOPE not in scopes:
            yield f"{directory}: 形式モデルがあるのに {SCOPE} が無い"
    for path in sorted(scopes):
        found = sections(path.read_text(encoding="utf-8"))
        for name in (INCLUDED, EXCLUDED):
            if name not in found:
                yield f"{path}:1: 「{name}」の節が無い"
        for number, message in included_problems(found[INCLUDED]) if INCLUDED in found else ():
            yield f"{path}:{number}: {message}"
        for number, message in excluded_problems(found[EXCLUDED]) if EXCLUDED in found else ():
            yield f"{path}:{number}: {message}"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("command", choices=["check"])
    parser.add_argument("directory", type=Path)
    args = parser.parse_args()
    root = args.directory.resolve()
    if not root.is_dir():
        print(f"{root}: ディレクトリが無い", file=sys.stderr)
        return 2
    try:
        found = list(problems(root))
    except (OSError, UnicodeError) as error:
        print(f"{root}: 資料を読めない: {error}", file=sys.stderr)
        return 2
    for problem in found:
        print(problem, file=sys.stderr)
    return 1 if found else 0


if __name__ == "__main__":
    raise SystemExit(main())
