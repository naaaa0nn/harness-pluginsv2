"""永続化の資料の表と、所与の読み取り元の一覧と、BDD に置く Before の表を読む部品。"""

import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "internal/document-consistency/scripts"))
from markdown_text import Problem, cells

CLASSIFICATION_HEADERS = ["性質", "論理テーブル", "保存表現", "根拠"]
COLUMN_HEADERS = ["列", "型", "NULL", "キー", "意味"]
GIVEN_HEADERS = ["所与の読み取り元", "読む事実", "持ち主"]
GIVEN_LABEL = re.compile(r"^\*\*所与:\s*(.+?)\*\*\s*$")
# 範囲の外の持ち主は、同じ配布物にあればリンク、別の配布物にあれば「名前」（持ち主の資料）で指す。
# 配布物は version ごとのディレクトリに入るので、またいでリンクすると version を焼き付ける。
OUTSIDE = re.compile(r"^範囲の外:\s*(?:\[[^\]]*\]\([^)\s]+\)|「[^」]+」（[^）]+）)$")
TABLE_LABEL = re.compile(r"^\*\*`([^`|]+)`\*\*$")
SEPARATOR = re.compile(r":?-+:?")


def table_rows(prose: list[tuple[int, str]], headers: list[str]) -> list[list[tuple[int, list[str]]]]:
    """見出し行が headers の表を探し、表ごとに (行番号, セル) の列を返す。"""
    tables: list[list[tuple[int, list[str]]]] = []
    starts = [i for i, (_, line) in enumerate(prose) if line.lstrip().startswith("|") and cells(line) == headers]
    for start in starts:
        rows: list[tuple[int, list[str]]] = []
        for number, line in prose[start + 2:]:
            if not line.lstrip().startswith("|"):
                break
            rows.append((number, cells(line)))
        tables.append(rows)
    return tables


def example_table(lines):
    """直後にあるデータ表の列名と残りの行を返す。"""
    table = []
    end = len(lines)
    for index, line in enumerate(lines):
        if not table and not line.strip():
            continue
        if not line.lstrip().startswith("|"):
            end = index
            break
        table.append(cells(line))
    if len(table) < 3:
        return None
    headers, separator, *rows = table
    columns = [header.strip("`") for header in headers]
    if not columns or not all(columns) or len(set(columns)) != len(columns):
        return None
    if len(separator) != len(headers) or not all(SEPARATOR.fullmatch(cell) for cell in separator):
        return None
    if any(len(row) != len(headers) for row in rows):
        return None
    return columns, lines[end:]


def check_given_sources(label, prose, problems):
    given: set[str] = set()
    tables = table_rows(prose, GIVEN_HEADERS)
    if len(tables) > 1:
        problems.append(Problem(f"{label}.given_sources", f"所与の読み取り元の一覧が{len(tables)}個ある", "所与の読み取り元の一覧は資料に一つだけ置く"))
    for number, row in (tables[0] if tables else []):
        where = f"{label}.given_sources.line[{number + 1}]"
        if len(row) != 3 or not row[0].strip("`") or not row[1] or not OUTSIDE.fullmatch(row[2]):
            problems.append(Problem(where, "所与の読み取り元の行が、名前、読む事実、「範囲の外: [持ち主の資料の名前](パスかURL)」の3列になっていない", "範囲の外の持ち主が持つ読み取り元を、名前と読む事実と持ち主の資料で書く"))
            continue
        name = row[0].strip("`")
        if name in given:
            problems.append(Problem(where, f"同じ所与の読み取り元が二行ある: {name}", "読み取り元の名前ごとに一行にする"))
        given.add(name)
    return given


def check_given_snapshot(where, name, lines, given, problems):
    if name not in given:
        problems.append(Problem(f"{where}.所与.{name}", "BDD の所与の読み取り元が、所与の読み取り元の一覧に無い", "所与の読み取り元の一覧に、名前と読む事実と持ち主の資料を書く"))
    if example_table(lines) is None:
        problems.append(Problem(f"{where}.{name}", "Before の表を読み取れない", "見出し行、区切り行、列数の合う値の行を置く"))
