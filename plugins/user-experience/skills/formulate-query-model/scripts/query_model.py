#!/usr/bin/env python3
"""クエリの資料（query-data-model）の BDD が読むテーブルと列が、永続化の資料に実在するかを検査する。

基準資料: この入口の assets/templates/query-data-model.md の「検査が読む目印」と、永続化資料の目印（分類の一覧と列の一覧）。見出しの文言は読まない。
入力: check は、判定するクエリの資料（保存した資料）のパス一本。check-set は、明示されたクエリの資料のパスで、それぞれを同じく判定する。読むテーブルの一覧の持ち主のリンクは、その資料のディレクトリから解決して読む。
正規化: クエリの資料では、コードブロックの外で見出し行が「読むテーブル | 持ち主の資料」の表を読むテーブルとして、
  「### [BDD-<業務領域>-<数字>]」の見出しから次の見出しまでを一件の BDD として、その中の「**`<テーブル名>`**」の行に続く表の見出し行を読む列として、
  「**取得結果**」の行を取得結果の目印として読む。持ち主の永続化の資料では、見出し行が
  「性質 | 論理テーブル | 保存表現 | 根拠」の表の論理テーブルの欄と、見出し行が「列 | 型 | NULL | キー | 意味」の表の列の欄を、
  直前の「### `<テーブル名>`」の見出しのテーブルの列として読む。backtick は外して比べる。
合格述語: 読むテーブルの一覧が一つだけあり、各行は backtick のテーブル名と相対 Markdown リンクで、同じテーブルは一行だけである。
  分類の一覧と列の一覧を持たない。BDD の見出しは「### [BDD-<業務領域>-<3桁以上の数字>] <本文>」で、<業務領域> は資料か親の README.md が宣言する業務領域ID と一致し、番号は資料の中で一意である。
  見出し行が「所与の読み取り元 | 読む事実 | 持ち主」の表は無いか一つで、各行の持ち主は「範囲の外: [持ち主の資料の名前](同じ配布物の中への相対パス)」か「範囲の外: 「名前」（持ち主の資料）」の形である。
  BDD の「**所与: <名前>**」の名前は、その表にある。所与の読み取り元だけを読む資料は、読むテーブルの一覧を持たなくてよい。
  各 BDD の gherkin、Before の入力表、取得結果表の構造を検査する。BDD に出たテーブルはすべて読むテーブルの一覧にあり、
  リンク先の資料があれば、そのテーブルを分類しており、BDD の表の見出しの列名はすべて、持ち主のそのテーブルの列の一覧にある。
  リンク先の資料が無いことは、どちらのモードでも未確認として報告し、合否に数えない。
  見出し行が「読み取りの根拠 | この資料のBDD」の対応の表を置く場合は一つとし、各行の左は Markdown リンク（リンク先の重複なし）、右は BDD-<業務領域>-<番号> を「、」で
  区切ったものか 対象外・要照合・未決・未着手 で、右に書いた BDD はこの資料の「### [BDD-<業務領域>-<番号>]」の見出しにある。
失敗時の診断: {"path", "detail", "howto"} のJSONを1行ずつ標準出力へ。未確認は {"unverified", "detail"} で出し、最後に
  {"status", "subject", "problems", "unverified"} を一行出す。違反があれば終了code 1、未確認だけなら 0。引数が無いかファイルを読めなければ {"error"} と終了code 2。
正例: 共通テスト領域の business-core の fixtures/query-data-model/valid.md（持ち主は fixtures/command-data-model/valid.md）。
反例: scripts/test-query-model.sh の、持ち主の列の一覧に無い列、読むテーブルの一覧に無いテーブル、持ち主が分類していないテーブル、
  取得結果の無い BDD と二つある BDD、BDD 番号の重複、分類の一覧を持つ資料、列の一覧を持つ資料、リンクでない根拠、根拠の重複、
  許されない対応の欄、この資料に無い BDD を指す対応。
意味評価として残す範囲: 根拠のリンクが必要な計算や場面を指すか、取得結果が計算と場面に合うか、範囲の行の書き方が正しいか、読み取りが本当に実現できるか、
  境界の例が足りるか、保存の形の関心が混ざっていないか。
"""

from __future__ import annotations

import json
import re
import sys
from dataclasses import dataclass
from pathlib import Path


sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "internal/knowledge/scripts"))
from bdd_format import (
    CLASSIFICATION_HEADERS,
    COLUMN_HEADERS,
    GIVEN_LABEL,
    OUTSIDE_NAME,
    TABLE_LABEL,
    Problem,
    check_given_snapshot,
    check_given_sources,
    check_mapping,
    declared_domains,
    example_table,
    heading_pattern,
    number_problem,
    scenario_step_problem,
    scenarios,
    split_fences,
)


READ_HEADERS = ["読むテーブル", "持ち主の資料"]
TABLE_CELL = re.compile(r"^`([^`|]+)`$")
LINK = re.compile(r"^\[[^\]]*\]\(([^)\s]+)\)$")
BDD = heading_pattern(3)
RESULT_LABEL = "**取得結果**"
DEFINITION = re.compile(r"^###\s+`([^`|]+)`")
SECTION = re.compile(r"^#{1,3}\s")


def cells(line: str) -> list[str]:
    return [cell.strip() for cell in line.strip().strip("|").split("|")]


def header_rows(prose: list[tuple[int, str]], headers: list[str]) -> list[int]:
    return [i for i, (_, line) in enumerate(prose) if line.lstrip().startswith("|") and cells(line) == headers]


@dataclass
class Owner:
    classified: set[str]
    columns: dict[str, set[str]]


def read_owner(path: Path) -> Owner | None:
    try:
        text = path.read_text(encoding="utf-8")
    except OSError:
        return None
    prose, _ = split_fences(text.splitlines())
    classified: set[str] = set()
    for start in header_rows(prose, CLASSIFICATION_HEADERS):
        for _, line in prose[start + 2:]:
            if not line.lstrip().startswith("|"):
                break
            row = cells(line)
            if len(row) == len(CLASSIFICATION_HEADERS):
                match = TABLE_CELL.fullmatch(row[CLASSIFICATION_HEADERS.index("論理テーブル")])
                if match:
                    classified.add(match.group(1))
    columns: dict[str, set[str]] = {}
    current = None
    for start, (_, line) in enumerate(prose):
        if SECTION.match(line):
            definition = DEFINITION.match(line)
            current = definition.group(1) if definition else None
            continue
        if current is None or not (line.lstrip().startswith("|") and cells(line) == COLUMN_HEADERS):
            continue
        for _, row_line in prose[start + 2:]:
            if not row_line.lstrip().startswith("|"):
                break
            name = TABLE_CELL.fullmatch(cells(row_line)[0])
            if name:
                columns.setdefault(current, set()).add(name.group(1))
    return Owner(classified, columns)


def check(path: Path, text: str, owners: dict[Path, Owner | None], problems: list[Problem], unverified: list[dict]) -> None:
    label = str(path)
    prose, fences = split_fences(text.splitlines())
    if header_rows(prose, CLASSIFICATION_HEADERS):
        problems.append(Problem(f"{label}.classification", "クエリの資料が分類の一覧を持っている", "テーブルは永続化の資料にだけ定義し、この資料では読むテーブルの一覧で指す"))
    if header_rows(prose, COLUMN_HEADERS):
        problems.append(Problem(f"{label}.columns", "クエリの資料が列の一覧を持っている", "テーブルの列は永続化の資料の列の一覧にだけ書く"))

    given = check_given_sources(label, prose, problems)
    domains = declared_domains(path, text)

    starts = header_rows(prose, READ_HEADERS)
    reads: dict[str, str] = {}
    if len(starts) > 1 or (not starts and not given):
        problems.append(Problem(f"{label}.read_tables", f"見出し行が『| {' | '.join(READ_HEADERS)} |』の表が{len(starts)}個ある", "読むテーブルの一覧を資料に一つだけ置く（所与の読み取り元だけを読む資料なら置かなくてよい）"))
    elif starts:
        for number, line in prose[starts[0] + 2:]:
            if not line.lstrip().startswith("|"):
                break
            row = cells(line)
            where = f"{label}.read_tables.line[{number + 1}]"
            table = TABLE_CELL.fullmatch(row[0]) if len(row) == 2 else None
            link = LINK.fullmatch(row[1]) if len(row) == 2 else None
            named = OUTSIDE_NAME.fullmatch(row[1]) if len(row) == 2 and not link else None
            if not table or not (link or named):
                problems.append(Problem(where, "読むテーブルの行が、backtick のテーブル名と、持ち主の資料への相対 Markdown リンクか「名前」（資料の見本〈題〉）の2列になっていない", "同じ配布物の中はリンク、またぐときは名前で書く"))
                continue
            if table.group(1) in reads:
                problems.append(Problem(where, "同じテーブルが二行ある", "一つのテーブルは一行で書く"))
                continue
            reads[table.group(1)] = link.group(1) if link else None

    used: dict[str, set[str]] = {}
    numbers = {}
    for number, line, section, blocks in scenarios(prose, fences):
        where = f"{label}.line[{number + 1}]"
        heading = BDD.match(line)
        if not heading:
            problems.append(Problem(where, "BDD の見出しが「### [BDD-<業務領域>-<3桁以上の数字>] <本文>」の形ではない", "BDD-<業務領域>- に続けて3桁以上の番号を置き、閉じ括弧の後に返る結果を書く"))
            continue
        if issue := number_problem(heading[1], numbers, number + 1, domains=domains):
            problems.append(Problem(where, issue, "宣言した業務領域ID を使い、番号は1以上、3桁以上で、領域の中で一意にする"))
        if issue := scenario_step_problem(blocks):
            problems.append(Problem(f"{where}.Gherkin", issue, "Given、When、Then をこの順に書き、Given と Then の二つ目からの事実は And で一行に一つずつ書く"))
        check_bdd_tables(f"{label}.{heading[1]}", section, given, used, problems)

    check_mapping(path, prose, numbers, problems, unverified, headers=MAPPING_HEADERS)
    for table, columns in sorted(used.items()):
        where = f"{label}.{table}"
        if table not in reads:
            problems.append(Problem(where, "BDD に出たテーブルが読むテーブルの一覧に無い", "読むテーブルの一覧に、そのテーブルと持ち主の永続化の資料へのリンクを書く"))
            continue
        if reads[table] is None:
            unverified.append({"unverified": f"{label}.{table}", "detail": f"持ち主が別の配布物にあるので、`{table}` の列を照合していない"})
            continue
        target = (path.parent / reads[table]).resolve()
        if target not in owners:
            owners[target] = read_owner(target)
        owner = owners[target]
        if owner is None:
            unverified.append({"unverified": str(target), "detail": f"持ち主の資料がまだ無いので、`{table}` の列を照合していない"})
            continue
        if table not in owner.classified:
            problems.append(Problem(where, f"持ち主の資料がこのテーブルを分類していない: {target}", "リンクを、このテーブルを定義した永続化の資料に直す"))
            continue
        missing = sorted(columns - owner.columns.get(table, set()))
        if missing:
            problems.append(Problem(where, f"持ち主の列の一覧に無い列を読んでいる: {missing}", "持ち主の列の一覧の列名を使う。列が本当に無いなら、永続化の資料の欠けとして差し戻す"))


def check_bdd_tables(where, section, given, used, problems):
    lines = [line.strip() for _, line in section]
    results = [index for index, line in enumerate(lines) if line == RESULT_LABEL]
    if len(results) != 1:
        problems.append(Problem(f"{where}.取得結果", f"「{RESULT_LABEL}」の行が{len(results)}個ある", "一件の BDD に取得結果を一つだけ置き、返る項目と順を表で書く"))
    else:
        result = example_table(lines[results[0] + 1:])
        if result is None or any(line.startswith("|") for line in result[1]):
            problems.append(Problem(f"{where}.取得結果", "取得結果には読み取れる表が一つ必要", "見出し行、区切り行、列数の合う値の行を置く。0件なら（行なし）と書く"))

    before = [index for index, line in enumerate(lines) if line == "**Before**"]
    if len(before) != 1 or (results and before[0] >= results[0]):
        problems.append(Problem(f"{where}.Before", "取得結果の前に Before が一つ必要", "Before にクエリが読む事実を表で示す"))
        return
    sources = 0
    end = results[0] if results else len(lines)
    for index in range(before[0] + 1, end):
        line = lines[index]
        table = TABLE_LABEL.fullmatch(line)
        source = GIVEN_LABEL.fullmatch(line)
        if not (table or source or line == "**必要な事実**"):
            continue
        sources += 1
        if source:
            check_given_snapshot(where, source[1], lines[index + 1:end], given, problems)
            continue
        name = table[1] if table else "必要な事実"
        snapshot = example_table(lines[index + 1:end])
        if snapshot is None:
            problems.append(Problem(f"{where}.{name}", "Before の表を読み取れない", "見出し行、区切り行、列数の合う値の行を置く"))
        elif table:
            used.setdefault(name, set()).update(snapshot[0])
    if not sources:
        problems.append(Problem(f"{where}.Before", "Before に入力の表が無い", "テーブル、所与の読み取り元、または必要な事実の表を置く"))


MAPPING_HEADERS = ["読み取りの根拠", "この資料のBDD"]


def main() -> int:
    if len(sys.argv) < 3 or sys.argv[1] not in {"check", "check-set"} or (sys.argv[1] == "check" and len(sys.argv) != 3):
        print(json.dumps({"error": "usage: query_model.py check <保存した資料のパス> | check-set <照合するクエリの資料のパス>..."}, ensure_ascii=False))
        return 2
    paths = [Path(arg).resolve() for arg in sys.argv[2:]]
    texts: dict[Path, str] = {}
    for path in paths:
        try:
            texts[path] = path.read_text(encoding="utf-8")
        except OSError as error:
            print(json.dumps({"error": f"読めない: {path}: {error}"}, ensure_ascii=False))
            return 2
    owners: dict[Path, Owner | None] = {}
    if sys.argv[1] == "check":
        problems: list[Problem] = []
        unverified: list[dict] = []
        check(paths[0], texts[paths[0]], owners, problems, unverified)
        for problem in problems:
            print(problem.emit())
        for item in unverified:
            print(json.dumps(item, ensure_ascii=False))
        print(json.dumps({"status": "ng" if problems else "ok", "subject": str(paths[0]), "problems": len(problems), "unverified": len(unverified)}, ensure_ascii=False))
        return 1 if problems else 0
    total = 0
    unverified_count = 0
    for path in paths:
        problems = []
        unverified = []
        check(path, texts[path], owners, problems, unverified)
        for problem in problems:
            print(problem.emit())
        for item in unverified:
            print(json.dumps(item, ensure_ascii=False))
        total += len(problems)
        unverified_count += len(unverified)
    print(json.dumps({"status": "ng" if total else "ok", "documents": len(paths), "problems": total, "unverified": unverified_count}, ensure_ascii=False))
    return 1 if total else 0


if __name__ == "__main__":
    raise SystemExit(main())
