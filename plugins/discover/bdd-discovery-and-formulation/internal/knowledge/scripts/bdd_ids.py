#!/usr/bin/env python3
"""資料の集まりの BDD の ID を業務領域ごとにまとめ、重複と、指定したテストとの食い違いを一覧にする。

使い方: python3 -I bdd_ids.py <資料のディレクトリ>... [--tests <テストのディレクトリ>]...
定義は資料のディレクトリの下（下の階層を含む）の *.md の BDD の見出しを読む。ID は渡したすべてのディレクトリを通して一意とする。
テストは言語に依らず、ファイルの中の ID の文字列を名乗りとする。
一覧を出すコマンドなので、重複や漏れがあっても終了コードは 0。ディレクトリか BDD の見出しが無いか読めなければ 2。
"""

import argparse
import re
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from bdd_format import bdd_key, domain_lines, readme_declaration, split_fences

HEADING = re.compile(r"^#{1,6}\s+\[(BDD-[^\]]*)\]")
MENTION = re.compile(r"(?<![A-Za-z0-9-])BDD-(?:[A-Z]+-)*[0-9]{3,}(?![0-9])")
SKIPPED = {".git", "node_modules", "__pycache__"}


def files(roots, pattern):
    """roots の下のファイル。ディレクトリが重なって渡されても一度だけ返す。"""
    seen = set()
    for root in roots:
        for path in sorted(root.rglob(pattern)):
            if not path.is_file() or SKIPPED.intersection(path.relative_to(root).parts):
                continue
            if path.resolve() not in seen:
                seen.add(path.resolve())
                yield path


def definitions(roots):
    """(ID ごとの定義, 業務領域の語ごとの宣言の場所, 形が違う見出し) を返す。"""
    found, declared, malformed = {}, {}, []
    for path in files(roots, "*.md"):
        text = path.read_text(encoding="utf-8")
        readme, words = readme_declaration(path)
        for word in words:
            declared.setdefault(word, set()).add(readme)
        if path.name != "README.md":
            for word in domain_lines(text):
                declared.setdefault(word, set()).add(path.resolve())
        text = re.sub(r"<!--.*?(?:-->|\Z)", lambda m: "\n" * m[0].count("\n"), text, flags=re.DOTALL)
        for number, line in split_fences(text.splitlines())[0]:
            if match := HEADING.match(line):
                place = f"{path}:{number + 1}"
                if key := bdd_key(match[1]):
                    found.setdefault(key, []).append((match[1], place))
                else:
                    malformed.append(f"{match[1]} {place}")
    return found, declared, malformed


def mentions(roots):
    for path in files(roots, "*"):
        try:
            text = path.read_text(encoding="utf-8")
        except UnicodeError:
            continue
        for number, line in enumerate(text.splitlines(), 1):
            for identifier in MENTION.findall(line):
                yield identifier, f"{path}:{number}"


def section(level, title, items):
    return [f"{level} {title}", "", *(f"- {item}" for item in items), ""]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("documents", type=Path, nargs="+")
    parser.add_argument("--tests", type=Path, action="append", default=[])
    args = parser.parse_args()
    for root in [*args.documents, *args.tests]:
        if not root.is_dir():
            parser.exit(2, f"ディレクトリが無い: {root}\n")
    try:
        found, declared, malformed = definitions(args.documents)
        claims = list(mentions(args.tests))
    except (OSError, UnicodeError) as error:
        parser.exit(2, f"読めない: {error}\n")
    if not found and not malformed:
        parser.exit(2, f"BDD の見出しを持つ資料が無い: {' '.join(map(str, args.documents))}\n")

    claimed = {bdd_key(identifier) for identifier, _ in claims}
    # 資料の本文に書いた宣言は単独の資料のためのものなので、重なりは README.md どうしだけを見る。
    overlaps = [
        f"{word} {' '.join(map(str, readmes))}"
        for word, places in sorted(declared.items())
        if len(readmes := sorted(place for place in places if place.name == "README.md")) > 1
    ]
    lines, duplicated_count, uncovered_count = [], 0, 0
    for domain in sorted({domain for domain, _ in found} | set(declared)):
        ids = sorted((int(number), places) for (word, number), places in found.items() if word == domain)
        duplicated = [
            f"{places[0][0]} {' '.join(place for _, place in places)}" for _, places in ids if len(places) > 1
        ]
        duplicated_count += len(duplicated)
        lines += [
            f"## {domain}",
            "",
            f"宣言: {' '.join(map(str, sorted(declared.get(domain, [])))) or 'なし'}",
            f"ID の数 {len(ids)} / 最大の番号 {f'{ids[-1][0]:03d}' if ids else 'なし'}",
            "",
            *section("###", "重複した ID", duplicated),
        ]
        if args.tests:
            uncovered = [
                f"{places[0][0]} {places[0][1]}" for number, places in ids if (domain, str(number)) not in claimed
            ]
            uncovered_count += len(uncovered)
            lines += section("###", "テストが名乗っていない BDD", uncovered)

    summary = [
        f"資料の BDD {len(found)}",
        f"重複 {duplicated_count}",
        f"宣言の重なり {len(overlaps)}",
        f"形が違う見出し {len(malformed)}",
    ]
    lines += [*section("##", "宣言の重なり", overlaps), *section("##", "形が違う見出し", malformed)]
    if args.tests:
        unknown = [f"{identifier} {place}" for identifier, place in claims if bdd_key(identifier) not in found]
        summary += [f"テストが名乗っていない BDD {uncovered_count}", f"資料に無い ID の名乗り {len(unknown)}"]
        lines += section("##", "資料に無い ID の名乗り", unknown)
    print("\n".join([" / ".join(summary), "", *lines]).rstrip())
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
