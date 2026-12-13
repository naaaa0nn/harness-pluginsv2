#!/usr/bin/env python3
"""RDB物理設計が、コマンドデータモデルの業務制約の一つずつを、同じ名前の物理制約か分離性の判断で守るかを検査する。

基準資料: この入口の assets/templates/rdb-physical-design.md の「検査が読む目印」と、SKILL.md の入力の契約。
目印: コマンドデータモデル資料の `#### 業務制約: <名前>` の見出し（入力の契約が求める）と、
  物理設計資料の `### 物理制約: <名前>` と `### 分離性判断: <名前>` の見出し。ほかの見出しの文言は読まない。
入力: --command-model-file にコマンドデータモデル資料、--design-file に物理設計資料の絶対パス。
合格述語: どの業務制約にも、同じ名前の物理制約か分離性判断の見出しがちょうど一つある。物理制約の見出しはどれも業務制約の名前である。
  業務制約に当たらない分離性判断の見出しは問わない。名前は前後の空白と backtick を除いて比べる。
失敗時の診断: {"problem"} の JSON を1行ずつ標準出力へ出し、終了コード 1。入力を読めなければ {"error"} と終了コード 2。
正例: self-test の sample と、repository の tests/fixtures/library-lending（見本と同じ題材の抜粋）。
  self-test は、テンプレートが物理制約の見出しを持つことも確かめる。
反例: self-test の、どちらの見出しも無い業務制約、業務制約に無い物理制約、同じ名前の物理制約が二つある資料、
  同じ業務制約に物理制約と分離性判断の両方がある資料。
境界例: コードブロックの中の見出しは読まない。
意味評価として残す範囲: 物理制約が業務制約を本当に守るか、外部キーの削除時、物理写像、index と Read、分離レベルと繰り返しの回数、検証状態の妥当性。
"""

import argparse
import json
import os
import re

BUSINESS_CONSTRAINT = re.compile(r"^####\s+業務制約:\s*(.+?)\s*$")
PHYSICAL_CONSTRAINT = re.compile(r"^###\s+物理制約:\s*(.+?)\s*$")
ISOLATION_DECISION = re.compile(r"^>?\s*###\s+分離性判断:\s*(.+?)\s*$")


def emit(value):
    print(json.dumps(value, ensure_ascii=False))


def read_text(path, label):
    if not os.path.isabs(path) or os.path.islink(path) or not os.path.isfile(path):
        emit({"error": f"{label}は symlink でない既存ファイルの絶対パスにする: {path}"})
        raise SystemExit(2)
    with open(path, encoding="utf-8") as stream:
        return stream.read()


def prose_lines(text):
    """コードブロックの外の行を返す。"""
    lines, fenced = [], False
    for line in text.splitlines():
        if line.strip().startswith("```"):
            fenced = not fenced
            continue
        if not fenced:
            lines.append(line)
    return lines


def business_constraints(text):
    return {m.group(1).replace("`", "").strip() for line in prose_lines(text) if (m := BUSINESS_CONSTRAINT.match(line))}


def headings(text, pattern):
    return [m.group(1).replace("`", "").strip() for line in prose_lines(text) if (m := pattern.match(line))]


def physical_constraints(text, problems):
    names = headings(text, PHYSICAL_CONSTRAINT)
    problems += [f"物理制約『{n}』の見出しが{names.count(n)}個ある（1個にする）" for n in sorted(set(names)) if names.count(n) > 1]
    return set(names)


def check(model_text, design_text):
    problems = []
    business = business_constraints(model_text)
    physical = physical_constraints(design_text, problems)
    isolation = set(headings(design_text, ISOLATION_DECISION))
    problems += [f"コマンドデータモデルの業務制約『{n}』を守る物理制約か分離性判断の見出しが無い" for n in sorted(business - physical - isolation)]
    problems += [f"業務制約『{n}』に物理制約と分離性判断の両方の見出しがある（どちらか一つにする）" for n in sorted(business & physical & isolation)]
    problems += [f"物理制約『{n}』はコマンドデータモデルの業務制約に無い" for n in sorted(physical - business)]
    return problems


def self_test():
    model = "# コマンドデータモデル\n### `reservation`\n#### 業務制約: 同じ利用枠に有効な予約は一つ\n"
    constraint = "### 物理制約: 同じ利用枠に有効な予約は一つ\n\n- 対象: reservation\n- 実現方法: 排他制約\n"
    design = "# 物理\n## 重複予約は排他制約で拒む\n" + constraint
    versioned = "#### 業務制約: 予約の版は最後の変更の版\n"
    isolation = "### 分離性判断: 予約の版は最後の変更の版\n"
    assert check(model, design) == []
    assert check(model + versioned, design + isolation + "### 分離性判断: 別の判断\n") == []
    assert check(model + versioned, design)
    assert check(model, design.replace("物理制約: 同じ利用枠に有効な予約は一つ", "物理制約: 予約は重ならない"))
    assert check(model, design + constraint)
    assert check(model, design + "### 分離性判断: 同じ利用枠に有効な予約は一つ\n")
    assert check(model, "# 物理\n```markdown\n" + constraint + "```\n")
    template = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "templates", "rdb-physical-design.md")
    with open(template, encoding="utf-8") as stream:
        problems = []
        assert physical_constraints(stream.read(), problems), "テンプレートに物理制約の見出しが無い"
        assert problems == [], problems
    emit({"self_test": "passed", "cases": 8})


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--command-model-file")
    parser.add_argument("--design-file")
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        self_test()
        return
    if not args.command_model_file or not args.design_file:
        emit({"error": "--command-model-file と --design-file を渡す"})
        raise SystemExit(2)
    problems = check(read_text(args.command_model_file, "コマンドデータモデル資料"), read_text(args.design_file, "物理設計資料"))
    for problem in problems:
        emit({"problem": problem})
    raise SystemExit(1 if problems else 0)


if __name__ == "__main__":
    main()
