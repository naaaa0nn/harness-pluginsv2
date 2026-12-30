#!/usr/bin/env python3
"""固定の節、番号の重複、ローカルのリンクと画像ファイルを検査する。"""
import argparse
import re
import sys
from pathlib import Path

INTERNAL = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(INTERNAL / "wireframe-figure/scripts"))

from wireframe_assets import IMAGE, links, local_target, markdown_lines

SKILLS = INTERNAL.parent / "skills"
TEMPLATES = {
    "day": SKILLS / "formulate-experience/assets/templates/終わりまでの一日.md",
    "touchpoint": SKILLS / "formulate-touchpoint/assets/templates/届くもの.md",
    "evidence": SKILLS / "explore-user-experience/assets/templates/賭けと反例.md",
}


def check(document, kind):
    source = document.read_text(encoding="utf-8")
    template = TEMPLATES[kind].read_text(encoding="utf-8")
    expected = {line[3:].strip() for line in template.splitlines() if line.startswith("## ")}
    lines = list(markdown_lines(source))
    found = {line[3:].strip() for _, line, heading in lines if heading and line.startswith("## ")}
    problems = [(1, f"「{title}」の節が無い") for title in expected - found]
    prefix = {"day": "D", "touchpoint": "T"}.get(kind)
    seen = set()
    for number, line, heading in lines:
        if prefix and heading:
            match = re.match(rf"^###\s+\[({prefix}[0-9]+)\](?:\s|$)", line)
            if match:
                identifier = int(match[1][1:])
                if identifier in seen:
                    problems.append((number, f"番号 {match[1]} が重複している"))
                seen.add(identifier)
        images = {match[2] or match[3] for match in IMAGE.finditer(line)}
        for link in links(line):
            target = local_target(document, link)
            if target is None:
                continue
            if not target.exists() or (link in images and not target.is_file()):
                problems.append((number, f"参照先が無い: {target}"))
    return sorted(problems)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("document", type=Path)
    parser.add_argument("--kind", required=True, choices=TEMPLATES)
    args = parser.parse_args()
    if not args.document.is_absolute():
        parser.error("資料を絶対パスで指定する")
    try:
        problems = check(args.document, args.kind)
    except (OSError, UnicodeError) as error:
        parser.exit(2, f"{error}\n")
    for number, problem in problems:
        print(f"{args.document}:{number}: {problem}", file=sys.stderr)
    return int(bool(problems))


if __name__ == "__main__":
    sys.exit(main())
