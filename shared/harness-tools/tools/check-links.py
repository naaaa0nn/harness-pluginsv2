#!/usr/bin/env python3
"""追跡している Markdown のリンクが指す、同じリポジトリの中のファイルと見出しの実在を検査する。

入力: Git の作業ツリーのルートの絶対パス。追跡している .md を、作業ツリーの内容で読む。
対象: インラインのリンクと画像、参照の定義。gherkin のコードブロックと HTML コメントの中のリンクも含む。
  HTML コメントの中では、./ か ../ で始まるパスを、リンクの形でなくても読む。
  リポジトリ自身の GitHub の URL は、ルートと main の blob・tree を、同じ作業ツリーのファイルとして読む。
合格述語: 指す先がリポジトリの中にあり、Git が無視していない。.md への # は、その資料の見出しか id と一致する。
綴り: 配布する markdown_text.py の anchor を使う。同じ綴りの二つ目からは -1、-2 を付ける。
見ないもの: 外の URL の到達、.md でないファイルへの #、gherkin のほかのコードブロックとインラインコード、
  コメントの中の ./ や ../ で始まらないパス、ひな形の埋める欄（山括弧の中が説明の言葉か、山括弧の入れ子）、
  リンクの言葉と指す先の意味の一致。
  plugins/shared-knowledge/ の資料は配布先の位置でリンクが成り立つので、plugins/ の複製を代わりに見る。複製が無ければその場で見る。
  資料が一つも無ければ、何も確かめていないので不合格にする。
失敗時の診断: 資料の位置とリンクを一行ずつ示して終了コード 1。
"""

from __future__ import annotations

import argparse
import re
import subprocess
import sys
from collections import Counter
from functools import cache
from pathlib import Path
from urllib.parse import unquote

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "plugins/product-development/business-core/internal/document-consistency/scripts"))
from markdown_text import anchor

REPOSITORY_URL = "https://github.com/naaaa0nn/harness-pluginsv2"
SKIPPED_OR_COMMENT = re.compile(
    r"^[ \t>]*(?:[-+*][ \t]+|[0-9]+[.)][ \t]+)?(?P<fence>`{3,}|~{3,})(?P<info>[^`\n]*)\n.*?(?:^[ \t>]*(?P=fence)[`~]*[ \t]*$|\Z)"
    r"|(?P<comment><!--.*?(?:-->|\Z))"
    r"|(?<![`\\])(?P<code>`+)(?!`)(?:(?!\n[ \t]*\n).)*?(?<!`)(?P=code)(?!`)",
    re.MULTILINE | re.DOTALL,
)
LINK = re.compile(
    r"(?<!\\)\]\([ \t]*(?P<inline><[^\n]*?>(?=[ \t)])|(?:[^\s()\\]|\\.|\([^()\n]*\))+)(?:[ \t]+[\"'][^\n]*?[\"'])?[ \t]*\)"
    r"|^ {0,3}\[[^\]\n]+\]:[ \t]*(?P<definition><[^>\n]+>|\S+)",
    re.MULTILINE,
)
BARE_PATH = re.compile(r"(?<![\w./(<])(?P<path>\.{1,2}/[^\s<>()（）「」『』、。`\"']+)")
ATX = re.compile(r"^ {0,3}#{1,6}[ \t]+(.*?)(?:[ \t]+#+)?[ \t]*$")
QUOTE = re.compile(r"^(?: {0,3}>[ \t]?)+")
SETEXT = re.compile(r"^ {0,3}(?:=+|-+)[ \t]*$")
NOT_PARAGRAPH = re.compile(r"^(?: {4}|\t| {0,3}(?:[-+*>|]|[0-9]+[.)][ \t]|#{1,6}[ \t]))")
HTML_ID = re.compile(r"<\w+\b[^>\n]*?\b(?:id|name)=[\"']([^\"']+)[\"']")
SCHEME = re.compile(r"^(?:[A-Za-z][A-Za-z0-9+.-]*:|//)")


def git_files(root: Path, *arguments: str) -> list[str]:
    output = subprocess.run(["git", "-C", str(root), "ls-files", "-z", *arguments], capture_output=True, check=True)
    return [name for name in output.stdout.decode("utf-8").split("\0") if name]


def blank(text: str) -> str:
    return re.sub(r"[^\n]", " ", text)


@cache
def anchors(path: Path) -> frozenset[str]:
    text = path.read_text(encoding="utf-8")
    text = re.sub(r"\A---\n.*?\n---(?=\n|\Z)", lambda match: blank(match[0]), text, flags=re.DOTALL)
    # インラインコードは見出しの文字になるので残す。
    text = SKIPPED_OR_COMMENT.sub(lambda match: match[0] if match["code"] else blank(match[0]), text)
    found, seen, previous = set(HTML_ID.findall(text)), Counter(), ""
    for line in text.splitlines():
        # 引用の中の見出しにもアンカーが付く。
        line = QUOTE.sub("", line)
        heading = ATX.match(line)
        title = heading[1] if heading else None
        if title is None and previous.strip() and SETEXT.match(line) and not NOT_PARAGRAPH.match(previous):
            title = previous
        if title is not None:
            key = anchor(title)
            found.add(f"{key}-{seen[key]}" if seen[key] else key)
            seen[key] += 1
        previous = "" if title is not None else line
    return frozenset(found)


def destinations(text: str):
    """リンクの行番号と行き先を返す。"""
    comments = []

    def keep(match):
        if match["comment"]:
            comments.append((match.start(), match[0]))
            return match[0]
        if match["fence"] and match["info"].strip().split()[:1] == ["gherkin"]:
            return match[0]
        return blank(match[0])

    visible = SKIPPED_OR_COMMENT.sub(keep, text)
    for match in LINK.finditer(visible):
        raw = match["inline"] or match["definition"]
        if raw.startswith("<"):
            raw = raw[1:-1]
            if "<" in raw or ">" in raw or not re.search(r"[./#]", raw):
                continue
        yield visible.count("\n", 0, match.start()) + 1, raw
    for start, comment in comments:
        # リンクの形の行き先は上で読んだ。
        for match in BARE_PATH.finditer(LINK.sub(lambda link: blank(link[0]), comment)):
            yield text.count("\n", 0, start + match.start()) + 1, match["path"]


def problem(root: Path, source: Path, raw: str, known: set[str]) -> str | None:
    base = source.parent
    if re.match(re.escape(REPOSITORY_URL) + r"(?=[/#]|$)", raw):
        rest = raw[len(REPOSITORY_URL):]
        place, mark, fragment = rest.partition("#")
        inside = re.fullmatch(r"/(?:blob|tree)/main/(.+)", place)
        if not inside and place.strip("/"):
            return None
        raw, base = (inside[1] if inside else "README.md") + mark + fragment, root
    elif SCHEME.match(raw):
        return None
    location, _, fragment = raw.partition("#")
    location, fragment = unquote(location.partition("?")[0]), unquote(fragment)
    target = source
    if location.startswith("/"):
        target = root / location.lstrip("/")
    elif location:
        target = base / location
    target = target.resolve()
    if not target.is_relative_to(root):
        return "指す先がリポジトリの外"
    if not target.exists():
        return "指す先のファイルが無い"
    if target != root and target.relative_to(root).as_posix() not in known:
        return "指す先を Git が無視しているか、綴りの大文字と小文字が違う"
    if fragment and target.suffix == ".md" and fragment not in anchors(target):
        return "指す先に見出しが無い"
    return None


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("repository", type=Path)
    root = parser.parse_args().repository.resolve()
    failures = links = documents = 0
    try:
        known = set(git_files(root, "--cached", "--others", "--exclude-standard"))
        known |= {parent.as_posix() for name in known for parent in Path(name).parents}
        for name in git_files(root):
            source = root / name
            if source.suffix != ".md" or not source.is_file():
                continue
            parts = Path(name).parts
            if parts[:2] == ("plugins", "shared-knowledge") and any(root.glob(f"plugins/*/*/internal/{'/'.join(parts[2:])}")):
                continue
            documents += 1
            for line, raw in destinations(source.read_text(encoding="utf-8")):
                links += 1
                if detail := problem(root, source, raw, known):
                    failures += 1
                    print(f"FAIL: {source}:{line}: {detail}: {raw}", file=sys.stderr)
    except (OSError, UnicodeError, subprocess.CalledProcessError) as error:
        print(f"FAIL: 読めない: {error}", file=sys.stderr)
        return 1
    if not documents:
        print(f"FAIL: 検査する資料が無い: {root}", file=sys.stderr)
        return 1
    if failures:
        print(f"リンク: {failures} 件が不合格", file=sys.stderr)
        return 1
    print(f"リンク: {documents} 資料の {links} 件が合格")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
