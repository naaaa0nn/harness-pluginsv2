#!/usr/bin/env python3
"""RDB物理設計が、コマンドデータモデルの業務制約の一つずつを、同じ名前の物理制約か分離性の判断で守るかを検査する。

基準資料: この入口の assets/templates/rdb-physical-design.md の「検査が読む目印」と、SKILL.md の入力の契約。
目印: コマンドデータモデル資料の `#### 業務制約: <名前>` の見出し（入力の契約が求める）と、
  物理設計資料の `### 物理制約: <名前>` と `### 分離性判断: <名前>` の見出し。ほかの見出しの文言は読まない。
入力: --command-model-file にコマンドデータモデル資料、--design-file に物理設計資料の絶対パス。
合格述語: どの業務制約にも、同じ名前の物理制約か分離性判断の見出しがちょうど一つある。物理制約の見出しはどれも業務制約の名前である。
  業務制約に当たらない分離性判断の見出しは問わない。名前は前後の空白と backtick を除いて比べる。
失敗時の診断: {"problem"} の JSON を1行ずつ標準出力へ出し、終了コード 1。入力を読めなければ {"error"} と終了コード 2。
正例: 共通テスト領域にある rdb-design の library-lending fixture と物理制約を持つテンプレート。
反例: 判断の欠落・重複、入力に無い物理制約、同名で同一性を識別できない業務制約。
境界例: コードブロック・引用・コメント中の見出しは読まない。
意味評価として残す範囲: 物理制約が業務制約を本当に守るか、外部キーの削除時、物理写像、index と Read、分離レベルと繰り返しの回数、検証状態の妥当性。
"""

import argparse
from collections import Counter, defaultdict
import json
import os
import re

BUSINESS_CONSTRAINT = re.compile(r"^ {0,3}####[ \t]+業務制約:\s*(.+?)\s*$")
PHYSICAL_CONSTRAINT = re.compile(r"^ {0,3}###[ \t]+物理制約:\s*(.+?)\s*$")
ISOLATION_DECISION = re.compile(r"^ {0,3}###[ \t]+分離性判断:\s*(.+?)\s*$")

FENCE = re.compile(r"^ {0,3}(`{3,}|~{3,})(.*)$")


LIST_ITEM = re.compile(r"^ {0,3}(?:[-+*]|[0-9]{1,9}[.)]) {1,4}(?=\S)")
BLOCK_START = re.compile(r"^ {0,3}(?:#{1,6}(?:\s|$)|>|<!--|(?:[-*_] *){3,}$|=+ *$)")
INLINE = re.compile(r"\\[\\`<]|(`+)|<!--|-->")


def emit(value):
    print(json.dumps(value, ensure_ascii=False))


def read_text(path, label):
    if not os.path.isabs(path) or os.path.islink(path) or not os.path.isfile(path):
        emit({"error": f"{label}は symlink でない既存ファイルの絶対パスにする: {path}"})
        raise SystemExit(2)
    try:
        with open(path, encoding="utf-8") as stream:
            return stream.read()
    except (OSError, UnicodeError) as error:
        emit({"error": f"{label}を読めない: {path}: {error}"})
        raise SystemExit(2) from error


def code_span_end(lines, row, column, delimiter, *, paragraph, base):
    """同じインライン範囲内で、同じ長さの backtick の終端を探す。"""
    closing = re.compile(r"(?<!`)" + delimiter + r"(?!`)")
    for index in range(row, len(lines)):
        line = lines[index]
        if index != row:
            content = line.expandtabs(4)[base:]
            if not paragraph or not content.strip() or BLOCK_START.match(content) or FENCE.match(content) or LIST_ITEM.match(content):
                break
        match = closing.search(line, column if index == row else 0)
        if match:
            return index, match.start(), match.end()
    return None


def prose_lines(text):
    """コード例とコメントを除き、本文の行番号を保持する。"""
    fence = ""
    fence_indent = 0
    in_comment = False
    paragraph = False
    list_indents = []
    lines = text.splitlines()
    code_row, code_column = -1, 0
    for row, line in enumerate(lines):
        expanded = line.expandtabs(4)
        indent = len(expanded) - len(expanded.lstrip(" "))
        if fence:
            if not expanded.strip() or indent >= fence_indent:
                marker = FENCE.match(expanded[fence_indent:])
                if marker and marker[1].startswith(fence) and not marker[2].strip():
                    fence = ""
                continue
            fence = ""
        if not in_comment:
            if not expanded.strip():
                paragraph = False
                continue
            while list_indents and list_indents[-1] > indent:
                list_indents.pop()
            base = list_indents[-1] if list_indents else 0
            content = expanded[base:]
            if indent - base >= 4 and not paragraph:
                continue
            item = LIST_ITEM.match(content)
            if item:
                base += item.end()
                list_indents.append(base)
                content = expanded[base:]
            marker = FENCE.match(content)
            if marker and (marker[1][0] == "~" or "`" not in marker[2]):
                fence = marker[1]
                fence_indent = base
                paragraph = False
                continue
            paragraph = not BLOCK_START.match(content)

        # コメントの位置を残し、後ろの文字が行頭の見出しになるのを防ぐ。
        started_in_comment = in_comment
        visible = list(line)
        position = len(line) if row < code_row else code_column if row == code_row else 0
        while position < len(line):
            if in_comment:
                closing = line.find("-->", position)
                end = len(line) if closing < 0 else closing + 3
                visible[position:end] = " " * (end - position)
                in_comment = closing < 0
                position = end
                continue
            token = INLINE.search(line, position)
            if not token:
                break
            position = token.end()
            if token[0] == "<!--":
                visible[token.start():position] = " " * len(token[0])
                in_comment = True
            elif token[1]:
                closing = code_span_end(lines, row, position, token[1], paragraph=paragraph, base=base)
                if closing:
                    code_row, _, code_column = closing
                    position = code_column if code_row == row else len(line)
        if not started_in_comment:
            yield row + 1, "".join(visible)



def headings(lines, pattern):
    for number, line in lines:
        match = pattern.match(line)
        if match:
            yield number, match[1].strip().strip("`").strip()


def check(model_text, design_text):
    problems = []
    business = defaultdict(list)
    for line, name in headings(prose_lines(model_text), BUSINESS_CONSTRAINT):
        business[name].append(line)
    for name, lines in sorted(business.items()):
        if len(lines) > 1:
            occurrences = "、".join(str(line) for line in lines)
            problems.append(f"業務制約『{name}』の同一性が不明（入力の {occurrences} 行）。別名で区別するか、定義を一つにして参照する")

    design = list(prose_lines(design_text))
    physical = Counter(name for _, name in headings(design, PHYSICAL_CONSTRAINT))
    isolation = Counter(name for _, name in headings(design, ISOLATION_DECISION))
    decisions = physical + isolation
    for name in sorted(business):
        count = decisions[name]
        if count == 0:
            problems.append(f"コマンドデータモデルの業務制約『{name}』を守る物理制約か分離性判断の見出しが無い")
        elif count > 1:
            problems.append(f"業務制約『{name}』に対応する判断の見出しが{count}個ある（1個にする）")
    for name in sorted(physical.keys() - business.keys()):
        problems.append(f"物理制約『{name}』はコマンドデータモデルの業務制約に無い")
    return problems


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--command-model-file")
    parser.add_argument("--design-file")
    args = parser.parse_args()
    if not args.command_model_file or not args.design_file:
        emit({"error": "--command-model-file と --design-file を渡す"})
        raise SystemExit(2)
    problems = check(read_text(args.command_model_file, "コマンドデータモデル資料"), read_text(args.design_file, "物理設計資料"))
    for problem in problems:
        emit({"problem": problem})
    raise SystemExit(1 if problems else 0)


if __name__ == "__main__":
    main()
