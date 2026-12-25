#!/usr/bin/env python3
"""業務の目的の結果と、それを指す決まりの辿りが両向きに閉じているかを判定する。

使い方: python3 -I outcome_links.py <資料のディレクトリ>...
渡したディレクトリの下（下の階層を含む）の *.md を読み、次の二つを判定する。
  外向き: 判定を一つ決める名前付きの決まりに、解決できるアンカー付きの「満たす結果」のリンクが一つ以上ある。
  内向き: 業務の目的の各結果が、どこかの決まりから一つ以上指されている。
違反があれば終了コード 1、ディレクトリが無いか読めなければ 2。
"""

import argparse
import json
import re
import sys
import unicodedata
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from bdd_format import Problem, cells, local_reference, split_fences

COMMENT = re.compile(r"<!--.*?(?:-->|\Z)", re.DOTALL)
HEADING = re.compile(r"^(#{1,6})\s+(\S.*?)\s*$")
OUTCOME = re.compile(r"^###\s+(結果[0-9]+(?:\s|\u3000).*?)\s*$")
LINK = re.compile(r"(?<!!)\[([^\]]+)\]\(([^)\s]+)\)")
FIELD = "満たす結果"
# 名前を持つ決まりは、この章の直下の第2レベルの見出しである。
RULE_CHAPTERS = ("状態不変条件", "導出", "行為と反応", "使われ方")
CONSTRAINT = re.compile(r"^####\s+業務制約:\s*(\S.*?)\s*$")
SKIPPED = {".git", "node_modules", "__pycache__"}


def anchor(text):
    """GitHub の見出しのアンカー。小文字にし、Unicode の約物と空白を落とす。"""
    return "".join(
        character for character in text.lower()
        if not (unicodedata.category(character).startswith("P") or unicodedata.category(character) == "Zs")
    )


def documents(roots):
    seen = set()
    for root in roots:
        for path in sorted(root.rglob("*.md")):
            if not path.is_file() or SKIPPED.intersection(path.relative_to(root).parts):
                continue
            if path.resolve() not in seen:
                seen.add(path.resolve())
                yield path


def field_links(prose):
    """「満たす結果」の欄にあるリンクを (行番号, ラベル, リンク) で返す。欄は一行か、表の列である。"""
    column = None
    for number, line in prose:
        stripped = line.lstrip()
        if stripped.startswith("|"):
            row = cells(line)
            if FIELD in row:
                column = row.index(FIELD)
                continue
            if column is not None and column < len(row):
                for label, link in LINK.findall(row[column]):
                    yield number + 1, label, link
            continue
        column = None
        if FIELD in line:
            for label, link in LINK.findall(line):
                yield number + 1, label, link


def rule_headings(prose):
    """判定を一つ決める名前付きの決まりを (行番号, 名前, その決まりの下の行) で返す。"""
    levels = [(index, len(match[1])) for index, (_, line) in enumerate(prose) if (match := HEADING.match(line))]
    found = []
    chapter = ""
    for index, (number, line) in enumerate(prose):
        if constraint := CONSTRAINT.match(line):
            found.append((index, 4, number + 1, constraint[1]))
            continue
        match = HEADING.match(line)
        if not match:
            continue
        level, title = len(match[1]), match[2]
        if level == 1:
            chapter = title
        elif level == 2 and chapter.startswith(RULE_CHAPTERS):
            found.append((index, 2, number + 1, title))
    for index, level, number, title in found:
        end = next((position for position, depth in levels if position > index and depth <= level), len(prose))
        yield number, title, prose[index + 1:end]


def outcomes(path, prose):
    for number, line in prose:
        if match := OUTCOME.match(line):
            yield anchor(match[1]), f"{path}:{number + 1}", match[1]


def read(paths, problems):
    """定義された結果と、決まりが指した結果を集める。"""
    defined, references = {}, []
    for path in paths:
        text = COMMENT.sub(lambda match: "\n" * match[0].count("\n"), path.read_text(encoding="utf-8"))
        prose = split_fences(text.splitlines())[0]
        for key, place, title in outcomes(path, prose):
            defined[(path.resolve(), key)] = (place, title)
        for number, title, body in rule_headings(prose):
            if not list(field_links(body)):
                problems.append(Problem(f"{path}:{number}", f"「{title}」に {FIELD} のリンクが無い",
                                        f"{FIELD}：[結果<番号>　<名前>](<業務の目的の資料>#<アンカー>) を置く"))
        for number, _, link in field_links(prose):
            references.append((f"{path}:{number}", path, link))
    return defined, references


def resolve(defined, references, scanned, problems, unverified):
    """指した結果が実在するかを判定し、渡した資料の外は未確認にする。指した結果の集合を返す。"""
    pointed = set()
    for where, path, link in references:
        target, _, fragment = link.partition("#")
        resolved = local_reference(path, target) if target else path.resolve()
        if resolved is None or not Path(resolved).is_file():
            problems.append(Problem(where, f"{FIELD} が指す資料が無い: {link}", "リンク先を実在する資料にする"))
        elif not fragment:
            problems.append(Problem(where, f"{FIELD} のリンクにアンカーが無い: {link}",
                                    "リンク先の見出しのアンカーを # に続けて書く"))
        elif (Path(resolved), fragment) in defined:
            pointed.add((Path(resolved), fragment))
        elif Path(resolved) not in scanned:
            unverified.append({"unverified": str(resolved), "detail": f"{where} が指す結果を照合する資料を渡していない"})
        else:
            problems.append(Problem(where, f"{FIELD} が指す結果が無い: {link}",
                                    "業務の目的にある結果の見出しのアンカーを書く"))
    return pointed


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("documents", type=Path, nargs="+")
    args = parser.parse_args()
    for root in args.documents:
        if not root.is_dir():
            parser.exit(2, f"ディレクトリが無い: {root}\n")
    problems: list[Problem] = []
    unverified: list[dict] = []
    try:
        paths = list(documents(args.documents))
        defined, references = read(paths, problems)
    except (OSError, UnicodeError) as error:
        parser.exit(2, f"読めない: {error}\n")
    if not defined:
        parser.exit(2, f"結果の見出しを持つ資料が無い: {' '.join(map(str, args.documents))}\n")

    pointed = resolve(defined, references, {path.resolve() for path in paths}, problems, unverified)
    for (path, key), (place, title) in sorted(defined.items(), key=lambda item: item[1][0]):
        if (path, key) not in pointed:
            problems.append(Problem(place, f"「{title}」を指す決まりが無い",
                                    f"この結果を満たす決まりに {FIELD} を書くか、結果を業務の責任の「他の業務に委ねること」へ移す"))
    for problem in problems:
        print(problem.emit())
    for item in unverified:
        print(json.dumps(item, ensure_ascii=False))
    print(json.dumps({"status": "ng" if problems else "ok", "documents": len(paths), "outcomes": len(defined),
                      "problems": len(problems), "unverified": len(unverified)}, ensure_ascii=False))
    return 1 if problems else 0


if __name__ == "__main__":
    raise SystemExit(main())
