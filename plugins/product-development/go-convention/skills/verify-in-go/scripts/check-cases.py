#!/usr/bin/env python3
"""Go のテストの識別を検査する。

外部テスト package の各テスト関数に、スライスか配列のケース表を置く。
テスト関数の名前には _ を入れない。
ケースには id、name、description を書く。id と name は空にせず、同じディレクトリ内でそれぞれ一意にする。
コード内の文字列値で比較するので、行の折り方やエスケープ表記は判定に影響しない。

使い方: check-cases.py <dir>
違反は終了コード 1、入力が無いか読めない場合は 2。
"""

from __future__ import annotations

import sys
from pathlib import Path

sys.dont_write_bytecode = True
from go_test_cases import read_test_files, test_files


def check_file(path: Path, parsed: dict, seen: dict[str, dict[str, str]]) -> list[str]:
    problems = []
    if not parsed["package"].endswith("_test"):
        problems.append(f"{path}:1: package が {{pkg}}_test でない")
    for function in parsed["tests"] or []:
        if "_" in function["name"]:
            problems.append(f"{path}:{function['line']}: {function['name']} の名前に _ がある")
        if not function["cases"]:
            problems.append(f"{path}:{function['line']}: {function['name']} に id: を持つケースが無い")
        for case in function["cases"] or []:
            if "description" not in case["fields"]:
                problems.append(f"{path}:{case['line']}: description の文字列リテラルが無い")
            for key, occurrences in seen.items():
                field = case["fields"].get(key)
                if field is None:
                    problems.append(f"{path}:{case['line']}: {key} の文字列リテラルが無い")
                    continue
                where = f"{path}:{field['line']}"
                value = field["value"]
                if not value.strip():
                    problems.append(f"{where}: {key} が空")
                elif value in occurrences:
                    problems.append(f"{where}: {key} {value!r} がディレクトリ内で重複（初出 {occurrences[value]}）")
                else:
                    occurrences[value] = where
    return problems


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print("usage: check-cases.py <dir>", file=sys.stderr)
        return 2
    files = test_files(Path(argv[1]))
    if not files:
        print(f"{argv[1]}: *_test.go が無い", file=sys.stderr)
        return 2
    try:
        parsed_files = read_test_files(files)
    except ValueError as error:
        print(error, file=sys.stderr)
        return 2
    problems = []
    by_dir: dict[Path, dict[str, dict[str, str]]] = {}
    for path, parsed in zip(files, parsed_files, strict=True):
        seen = by_dir.setdefault(path.parent, {"id": {}, "name": {}})
        problems.extend(check_file(path, parsed, seen))
    for problem in problems:
        print(problem)
    if problems:
        return 1
    print(f"check-cases: {len(files)} files, 違反なし")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
