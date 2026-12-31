#!/usr/bin/env python3
"""永続化の資料（command-data-model）が、イミュータブルデータモデルの型とテーブルの持ち主の決まりに構造上合うかを検査する。

基準資料: この入口の references/logical-tables.md が定める任意の基底イベント規約と
  テーブルの持ち主の決まり。技術処理でどの出来事が要るかは意味評価に残す。
  記法はこの入口の assets/templates/command-data-model.md と references/column-values.md。固定節の見出しは、ひな形と照合する。
入力: check は、引数に並べた永続化の資料のパス。最初の一本が判定する資料（保存した資料）で、残りは重複の照合に読むだけである。
  check-set は、明示された永続化の資料のパス。それぞれを順に判定する資料にし、残りを照合の相手にして同じ判定をする。
  参照の一覧の持ち主のリンクは、判定する資料のディレクトリから解決して読む。
正規化: コードブロックの外で見出し行が「性質 | 論理テーブル | 種類 | 根拠」の表を分類として、
  見出し行が「参照するテーブル | 読む列 | 持ち主の資料」の表を参照として、見出し行が「列 | 型 | NULL | キー | 意味」の表を、
  直前の「### `<テーブル名>`」の見出し（定義）のテーブルの列として読む。
  参照したテーブルの列は、参照の一覧の読む列とする。backtick は外して比べる。
  言語が mermaid で、前置き（--- で囲んで閉じた front matter、空行、%% の行）の次の行が erDiagram のコードブロックを ER 図として読み、
  実体の名前、属性の型・名前・キー、関係の両端を取り出す。accTitle、accDescr（一行と「{」から「}」まで）、direction、classDef、
  class、style の行は描画とアクセシビリティの調整としてデータの形と照合しない。class と style が指す名前は ER 図の実体として扱う。
  画像のリンク先は CommonMark の書き方（山括弧で囲んだ先、空白を含まない先、続く題、バックスラッシュのエスケープ）で読み、
  パーセント符号化を戻して資料のディレクトリから解決する。画像の図（.drawio.svg など）の中身は読まない。
  固定の「## BDD」の見出しから次の第1・第2レベルの見出しまでを BDD の節として読む。
合格述語: ひな形の固定節がすべてあり、当てはまらない節には「該当なし。<理由>」がある。分類の一覧が資料に一つだけあり、参照の一覧は無いか一つだけある。資料の中の画像の参照先はファイルとして実在する。
  分類と定義の見出しが同じテーブルの集合で、分類は一度ずつ。分類したテーブルは、定義の見出しの下に列の一覧を一つだけ持つ。列の一覧は定義の見出しの下にだけある。
  参照したテーブルは定義の見出しを持たない。性質・種類が許可値で、根拠が空でない。
  性質は 業務 か 技術。種類は リソース、イベント、ロングタームイベント、対応表 のどれか。
  分類したテーブルの定義の見出しの下の最初の行は「種類：<種類>。」で始まり、分類の一覧と同じ種類を書く。対応表は「種類：対応表（`<A>` と `<B>` をつなぐ）。」と書き、
  つなぐ相手は二つ以上で、分類か参照にあり、ER 図の関係で結ばれる。ER 図の実体の見出しは `<テーブル>["<テーブル>（<種類>）"]` とする。
  資料が `<!-- 保存規約: 基底イベント -->` を宣言したときだけ、種類がイベントのテーブルの名前が _events で終わることと、次の基底イベント規約を検査する。
  業務の基底イベント（_base_events）と技術イベントは occurred_at の列を持つ。業務の詳細イベントは occurred_at の列を持たない。業務の基底イベントは、対象ごとの確定順の通し番号を表す `version` 列を持ち、ER 図の関係で
  イベント以外の業務のテーブルと結ばれる。業務の各詳細イベントは、ER 図の関係で対応する基底イベントと結ばれる。
  参照したテーブルは、持ち主の資料があれば、持ち主がそのテーブルを分類し、読む列が持ち主の列の一覧に含まれる。
  持ち主の資料が無いことは、どちらのモードでも未確認として報告し、合否に数えない。持ち主の資料の欄が「範囲の外: [持ち主の資料の名前](同じ配布物の中への相対パス)」か「範囲の外: 「名前」（持ち主の資料）」の参照は、
  置かれない持ち主の宣言なので照合せず、未確認にも数えない。テーブル名が「未定」なら読む列も「未定」である。
  持ち主の資料があるのに「未定」が残っていれば違反である。判定する資料が分類したテーブルを、残りの引数の資料が分類していない。
  基底イベント規約を宣言した資料では、同じ基底イベントに結ばれた業務リソースと詳細イベントに、キーでない同名の列があれば警告を出す。
  残りの引数の資料そのものの違反は判定しない。
  列の一覧の各行は、backtick の列名、標準 SQL の型名（英字で始まる語を空白でつないだもの。長さや精度の指定は付けない）、
  NULL の欄の 可 か 不可、キー、意味の5列で、主キーに含む列の NULL は 不可 である。意味の欄に「値：」があれば、その後ろは
  「`<値>`（<業務の言葉>）」を「、」で並べた形で、括弧は省いてよい。
  テーブルや関係の数に関係なく、ER 図がある。分類したテーブルの無い資料だけは、無くてよい。
  ER 図は列と関係を省略しない。分類したテーブルは全列を、FK でつながる参照したテーブルは読む列を、列の一覧と同じ型とキーで載せる。
  FK でつながらない参照したテーブルは載せない。
  属性の説明は、列の一覧の NULL が 可 の列では「NULL可。」、不可 の列では「NOT NULL。」で始まる。参照したテーブルの読む列は、持ち主の資料の列の一覧と照合し、持ち主の資料が無ければ、どちらかで始まることだけを見る。
  列の一覧（参照は持ち主の列の一覧）で「値：」を持つ列は、属性の説明の末尾の「。」の後に、同じ値と業務の言葉「<値>（<業務の言葉>）」を同じ順に「|」で並べる。ほかの列の説明に「|」を書かない。
  ER 図の実体は分類か参照にあるテーブルである。関係は ER 図だけが持ち、FK の列と両向きに照合する（関係の向きは問わない）。
  FK の列は、同じ名前の列が PK か UK のテーブルが図にあれば、その一つと関係で結ばれる。図に無く、図に載せていない参照の読む列に同じ名前があれば違反である。
  どちらにも無ければ、FK の列を持つテーブルが関係を一つ以上持つ（図に載せない「未定」の参照が相手かもしれない資料では見ない）。関係は、両端のどちらかに、その相手を指しうる FK の列を持つ。
  読む列が「未定」の参照は ER 図に載せない。erDiagram の行を含む mermaid のコードブロックは、前置きを読めなければ違反とし、黙って飛ばさない。
  ER 図の行は、関係、実体の属性、上の調整の行のどれかで、複数行の accDescr は閉じる。
  所与の読み取り元の一覧は無いか一つで、読み取り元ごとに名前、読む事実、「範囲の外: [持ち主の資料の名前](同じ配布物の中への相対パス)」か「範囲の外: 「名前」（持ち主の資料）」を置く。
  Before の「**所与: <名前>**」は宣言済みの読み取り元を指し、初期状態の表を持つ。After には置かない。
  資料は BDD の節を一つだけ持ち、節の第3レベルの見出しはすべて「[BDD-」で始まり、BDD が一件以上あるか、「該当なし。<理由>」がある。型で読めない見出しを黙って飛ばさない。
  この資料の BDD は「### [BDD-<業務領域>-<3桁以上の番号>] <データの変化>」の見出しを持ち、<業務領域> は業務領域のディレクトリの README.md が宣言する業務領域ID と一致し、ID が重複しない。
  gherkin と Before / After の表を読み、手順の並びとテーブル名・列、行の構造を照合する。
  分類したテーブルの Before / After の値のうち「―」（NULL）は NULL が 可 の列にだけあり、「値：」で値を並べた列の値はその並びにある。
  「（行なし）」の行と、「〜」を含む範囲のセルは見ない。
  重なりの表（判定に使った事実 | 確定するまでに変わったとき | BDD）の BDD の ID は、この資料の BDD の見出しにある。
  sequenceDiagram の矢印と Note が使う名前は actor か participant で宣言済みで、宣言した名前はやりとりに出る。
  図の BDD の ID はこの資料の見出しにあり、図は ID か「未決」を一つ以上持つ。
  いずれも宣言（表の値、テーブルと列の名前）から一意に決まることだけを見る。列の名前の語尾（_at など）から、
  その列が時点かどうかは判定しない。型名が標準 SQL にあるかは判定しない。
失敗時の診断: {"path", "detail", "howto"} のJSONを1行ずつ標準出力へ。未確認は {"unverified", "detail"}、警告は {"warning", "detail", "howto"} で出し、最後に
  {"status", "subject", "problems", "unverified"} を一行出す。違反があれば終了code 1、未確認だけなら 0。引数が無いかファイルを読めなければ {"error"} と終了code 2。
正例: 共通テスト領域の business-core の fixtures/command-data-model/ の valid.md と、それを持ち主として参照する reader.md。
反例: scripts/test-immutable-model.sh の、旧列名、性質が派生のテーブル、未分類のテーブル、_events で終わらないイベントのテーブル、
  occurred_at の無い技術イベント、occurred_at を持つ詳細イベント、`version` 列の無い基底イベント、
  リソースと結ばれていない基底イベント、持ち主の資料があるのに残った未定、列の一覧の無いテーブル、
  定義の見出しの外の列の一覧、分類の一覧が無いか二つある資料、持ち主の列の一覧に無い読む列、残りの引数の資料も同じテーブルを分類する組、
  実在しない図の参照、ER 図の無い資料、列・型・キー・関係を省いた ER 図、表に無い実体や FK の列の無い関係を載せた ER 図、FK でつながらない参照を載せた ER 図、NULL の欄の無い列の一覧、
  論理の型や長さを付けた型、可・不可でない NULL の欄、NULL を許す主キー、NULL と食い違う ER 図の説明、取りうる値が列の一覧と違う ER 図の説明、読めない取りうる値の並び、
  NULL を許さない列の「―」、並べた値に無い BDD の値、BDD の節で型の形で読めない見出し、BDD の無い資料、BDD の節が無いか二つある資料、
  front matter の後で列を省いた ER 図、閉じていない front matter、表に無い実体を class で描く ER 図、閉じていない accDescr、
  空白を含む山括弧のリンク先や題を付けたリンク先が無い図、許可値でない種類、テーブルの説明か ER 図の見出しに無いか食い違う種類、つなぐ相手の無い対応表。
境界例: 見出しに結論を入れた資料や、固定の「## BDD」のほかの見出しの名前を変えた資料は通る。持ち主の資料がまだ無い参照は未確認として通る。状態・完了日時・削除フラグ・条件付きNULLを含むだけでは拒まない。
  名前が _at で終わる列（詳細イベントの cancelled_at、基底イベントの recorded_at など）も、名前だけでは拒まない。
  値を並べない状態の列（どの列に値を並べるべきかは意味評価）、標準 SQL に無い型名（text など）は通る。
  BDD の中の第4レベルの見出し、front matter や %% の指示を前に置いた ER 図、accTitle・accDescr・direction・classDef・class・style の行、
  山括弧で囲んだリンク先、パーセント符号化したリンク先は通る。
意味評価として残す範囲: 列が事実か業務が与えた値か後から導けない技術上の判断か加工した情報か、発生時点と記録時点の区別が復元に十分か、
  status と current_version が必要か、持つなら本当に状態と、反映済みの最後の通し番号を表すか、種類がそのテーブルの一行に合うか、履歴の持ち方と列が合うか、高々数種類の値に限られる列が値を並べているか、
  型が標準 SQL の型名か、NULL の可否が業務知識の決まりに合うか、保存の単位と種類の選択、どの業務がテーブルを書くべきか、
  技術処理にどの出来事が要るか、名前が相手のキーと違う FK がどのテーブルを指すか、関係の多重度が業務知識の決まりに合うか、ER 図の説明と関係の名前が表の意味に合うか、シーケンス図の順序と値が BDD に合うか、ER 図とシーケンス図以外の図の中身、資料間の意味の整合。
"""

from __future__ import annotations

import json
import re
import sys
from dataclasses import dataclass, field
from pathlib import Path
from urllib.parse import unquote, urlsplit

INTERNAL = Path(__file__).resolve().parents[3] / "internal"
sys.path[:0] = [str(Path(__file__).resolve().parent), str(INTERNAL / "bdd/scripts"), str(INTERNAL / "document-consistency/scripts")]
sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "scripts"))
from bdd_format import (
    BDD_HEADING_START,
    bdd_key,
    domain_problem,
    heading_pattern,
    number_problem,
    readme_declaration,
    scenario_step_problem,
    scenarios,
)
from business_sequence_diagram import business_sequence_problems, owned_bdds
from markdown_text import Problem, cells, split_fences
from persistence_tables import (
    CLASSIFICATION_HEADERS,
    COLUMN_HEADERS,
    GIVEN_LABEL,
    OUTSIDE,
    TABLE_LABEL,
    check_given_snapshot,
    check_given_sources,
    example_table,
    table_rows,
)
from sections import section_problems
from sequence_diagram import BDD_ID

TEMPLATES = [Path(__file__).resolve().parents[1] / "assets/templates/command-data-model.md"]

REFERENCE_HEADERS = ["参照するテーブル", "読む列", "持ち主の資料"]
ALLOWED_NATURES = {"業務", "技術"}
LINK_TABLE = "対応表"
KINDS = ("リソース", "イベント", "ロングタームイベント", LINK_TABLE)
KIND_LINE = re.compile(r"^種類：([^（。]+)(?:（([^）]*)）)?。")
TABLE_HEADING = re.compile(r"^###\s+`([^`|]+)`")
TABLE_CELL = re.compile(r"^`([^`|]+)`$")
COLUMN_LIST = re.compile(r"^`[^`]+`(?:\s*、\s*`[^`]+`)*$")
LINK = re.compile(r"^\[[^\]]*\]\(([^)\s]+)\)$")
OCCURRED_AT = "occurred_at"
PENDING = "未定"
KEYS = re.compile(r"^(?:(?:PK|FK|UK)(?:\s*、\s*(?:PK|FK|UK))*)?$")
NULLABILITY = {"可", "不可"}
NULL_VALUE = "―"
NULL_COMMENT = "NULL可。"
NOT_NULL_COMMENT = "NOT NULL。"
PHYSICAL_TYPE = re.compile(r"^[A-Za-z][A-Za-z0-9_]*(?: [A-Za-z][A-Za-z0-9_]*)*$")
ENUM_MARK = "値："
ENUM_LIST = re.compile(r"^`[^`]+`(?:（[^（）]+）)?(?:、`[^`]+`(?:（[^（）]+）)?)*$")
OVERLAP_HEADERS = ["判定に使った事実", "確定するまでに変わったとき", "BDD"]
# CommonMark の画像のリンク先。山括弧で囲んだ先（空白を含めてよい）か、空白を含まない先に、題を続けてよい。
IMAGE = re.compile(
    r"!\[(?:[^\]\\]|\\.)*\]\(\s*"
    r"(<(?:[^<>\n\\]|\\.)*>|(?:[^\s()\\]|\\.|\((?:[^\s()\\]|\\.)*\))+)"
    r"(?:\s+(?:\"(?:[^\"\\]|\\.)*\"|'(?:[^'\\]|\\.)*'|\((?:[^()\\]|\\.)*\)))?\s*\)"
)
ESCAPED = re.compile(r"\\([!-/:-@\[-`{-~])")
ER_ENTITY = re.compile(r'^([A-Za-z_][A-Za-z0-9_]*)(?:\s*\["([^"]*)"\])?\s*\{$')
ER_ATTRIBUTE = re.compile(r'^(\S+)\s+([A-Za-z_][A-Za-z0-9_]*)((?:\s+(?:PK|FK|UK)(?:\s*,\s*(?:PK|FK|UK))*)?)(?:\s+"([^"]*)")?$')
# ER 図の中で、データの形を変えず描画とアクセシビリティだけを調整する行。
ER_NAMES = r"([A-Za-z_][A-Za-z0-9_]*(?:\s*,\s*[A-Za-z_][A-Za-z0-9_]*)*)"
ER_DISPLAY = re.compile(r"^(?:acc(?:Title|Descr)\s*:.*|direction\s+(?:TB|BT|LR|RL)|classDef\s+\S.*)$")
ER_STYLED = re.compile(rf"^(?:class\s+{ER_NAMES}\s+[A-Za-z_][A-Za-z0-9_-]*|style\s+{ER_NAMES}\s+\S.*)$")
ER_DESCRIPTION_BLOCK = re.compile(r"^accDescr\s*\{(.*)$")
BDD_SECTION = re.compile(r"^##\s+BDD\s*$")
ER_RELATION = re.compile(r'^([A-Za-z_][A-Za-z0-9_]*)\s+[|}o][|o]?(?:--|\.\.)[|o][|{o]?\s+([A-Za-z_][A-Za-z0-9_]*)\s*:\s*(?:"[^"]+"|\S+)$')

@dataclass
class Model:
    classification: dict[str, dict[str, str]] = field(default_factory=dict)
    references: dict[str, tuple[list[str], str]] = field(default_factory=dict)
    columns: dict[str, list[dict]] = field(default_factory=dict)
    relations: list[tuple[str, str]] = field(default_factory=list)
    headings: list[str] = field(default_factory=list)
    kind_lines: dict[str, str] = field(default_factory=dict)
    er_titles: dict[str, str] = field(default_factory=dict)

def split_cells(line: str) -> list[str]:
    return [cell.strip() for cell in line.strip().strip("|").split("|")]

def prose_lines(lines: list[str]) -> list[tuple[int, str]]:
    return split_fences(lines)[0]

def parse_classification(label: str, prose: list[tuple[int, str]], problems: list[Problem]) -> dict[str, dict[str, str]]:
    tables = table_rows(prose, CLASSIFICATION_HEADERS)
    if len(tables) != 1:
        problems.append(Problem(f"{label}.classification", f"見出し行が『| {' | '.join(CLASSIFICATION_HEADERS)} |』の分類の一覧が{len(tables)}個ある", "分類の一覧を資料に一つだけ置く"))
        return {}
    rows: dict[str, dict[str, str]] = {}
    for line_number, cells in tables[0]:
        if len(cells) != len(CLASSIFICATION_HEADERS):
            problems.append(Problem(f"{label}.classification.line[{line_number + 1}]", "列数が分類の一覧の見出しと一致しない", "各行を4列にする"))
            continue
        row = dict(zip(CLASSIFICATION_HEADERS, cells))
        match = TABLE_CELL.fullmatch(row["論理テーブル"])
        if not match:
            problems.append(Problem(f"{label}.classification.line[{line_number + 1}].論理テーブル", "単一のテーブル名をbacktickで囲んでいない", "1行に1テーブルを書く"))
            continue
        name = match.group(1)
        if name in rows:
            problems.append(Problem(f"{label}.classification.{name}", "分類が重複している", "各テーブルを一度だけ分類する"))
            continue
        rows[name] = row
    return rows

def parse_references(label: str, prose: list[tuple[int, str]], problems: list[Problem]) -> dict[str, tuple[list[str], str]]:
    tables = table_rows(prose, REFERENCE_HEADERS)
    if len(tables) > 1:
        problems.append(Problem(f"{label}.references", f"見出し行が『| {' | '.join(REFERENCE_HEADERS)} |』の参照の一覧が{len(tables)}個ある", "参照の一覧は資料に一つだけ置く"))
    references: dict[str, tuple[list[str], str]] = {}
    for line_number, cells in (tables[0] if tables else []):
        where = f"{label}.references.line[{line_number + 1}]"
        if len(cells) != len(REFERENCE_HEADERS):
            problems.append(Problem(where, "列数が参照の一覧の見出しと一致しない", "各行を3列にする"))
            continue
        table, columns, owner = cells
        pending_table = table.strip("`") == PENDING
        match = TABLE_CELL.fullmatch(table)
        if not (match or pending_table) or not (COLUMN_LIST.fullmatch(columns) or columns == PENDING) or not (LINK.fullmatch(owner) or OUTSIDE.fullmatch(owner)):
            problems.append(Problem(where, "参照の行が、backtick のテーブル名か「未定」、backtick の列名を「、」で区切った並びか「未定」、持ち主の資料への相対 Markdown リンクか「範囲の外: [持ち主の資料の名前](同じ配布物の中への相対パス)」か「範囲の外: 「名前」（持ち主の資料）」になっていない", "参照するテーブル、読む列、持ち主の資料をこの形で書く"))
            continue
        if pending_table and columns != PENDING:
            problems.append(Problem(where, f"テーブル名が「{PENDING}」なのに読む列が書かれている", f"持ち主が決めるテーブル名が分からないなら、読む列も「{PENDING}」にする"))
            continue
        name = f"{PENDING}@line{line_number + 1}" if pending_table else match.group(1)
        if name in references:
            problems.append(Problem(where, "同じテーブルの参照が二行ある", "一つのテーブルは一行で参照する"))
            continue
        link = LINK.fullmatch(owner)
        references[name] = ([PENDING] if columns == PENDING else re.findall(r"`([^`]+)`", columns), link.group(1) if link else "")
    return references

def parse_columns(label: str, prose: list[tuple[int, str]], problems: list[Problem]) -> dict[str, list[dict]]:
    """見出し行が COLUMN_HEADERS の表を、直前の ### `テーブル名` の見出しのテーブルの列として読む。"""
    columns: dict[str, list[dict]] = {}
    owner: str | None = None
    for index, (number, line) in enumerate(prose):
        if re.match(r"^#{1,3}\s", line):
            heading = TABLE_HEADING.match(line)
            owner = heading.group(1) if heading else None
            continue
        if not (line.lstrip().startswith("|") and split_cells(line) == COLUMN_HEADERS):
            continue
        where = f"{label}.columns.line[{number + 1}]"
        if owner is None:
            problems.append(Problem(where, "列の一覧がテーブルの定義の見出しの下に無い", "列の一覧は、そのテーブルの ### `名前` の見出しの下に置く"))
            continue
        if owner in columns:
            problems.append(Problem(f"{label}.columns.{owner}", "一つのテーブルに列の一覧が二つある", "テーブルの全列を一つの列の一覧に書く"))
            continue
        rows: list[dict] = []
        for row_number, row_line in prose[index + 2:]:
            if not row_line.lstrip().startswith("|"):
                break
            row = split_cells(row_line)
            name = TABLE_CELL.fullmatch(row[0]) if len(row) == len(COLUMN_HEADERS) else None
            if not name or not row[1] or row[2] not in NULLABILITY or not KEYS.fullmatch(row[3]):
                problems.append(Problem(f"{label}.columns.line[{row_number + 1}]", "列の行が、backtick の列名、型、可か不可の NULL、空か PK・FK・UK を「、」で区切ったキー、意味の5列になっていない", "列の一覧の行をこの形で書く"))
                continue
            where = f"{label}.columns.{owner}.{name.group(1)}"
            if any(r["name"] == name.group(1) for r in rows):
                problems.append(Problem(where, "同じ列が二行ある", "一つの列は一行で書く"))
                continue
            if not PHYSICAL_TYPE.fullmatch(row[1]):
                problems.append(Problem(f"{where}.型", f"型が SQL の型名の形になっていない: {row[1]}", "標準 SQL の型名を、長さや精度の指定を付けずに書く"))
            if "PK" in key_set(row[3]) and row[2] != "不可":
                problems.append(Problem(f"{where}.NULL", "主キーの列が NULL を許している", "主キーに含む列の NULL は「不可」にする"))
            values = None
            listing = []
            if ENUM_MARK in row[4]:
                listed = row[4].split(ENUM_MARK, 1)[1].strip()
                if ENUM_LIST.fullmatch(listed):
                    values = set(re.findall(r"`([^`]+)`", listed))
                    listing = [value + word for value, word in re.findall(r"`([^`]+)`(（[^（）]+）)?", listed)]
                else:
                    problems.append(Problem(f"{where}.意味", f"取りうる値の並びを読めない: {listed}", "意味の欄の末尾に「値：`<値>`（<業務の言葉>）、`<値>`（<業務の言葉>）」の形で、取りうる値をすべて並べる"))
            rows.append({"name": name.group(1), "type": row[1], "nullable": row[2] == "可", "key": bool(row[3]), "keys": row[3], "comment": row[4], "values": values, "listing": listing})
        columns[owner] = rows
    return columns

def image_path(destination: str) -> str | None:
    """画像のリンク先から、資料のディレクトリから解決するローカルのパスを返す。外部の URI と資料の中の位置は None。"""
    if destination.startswith("<"):
        destination = destination[1:-1]
    target = urlsplit(ESCAPED.sub(r"\1", destination))
    if target.scheme or target.netloc or not target.path:
        return None
    return unquote(target.path)

def check_figures(label: str, path: Path, lines: list[str], problems: list[Problem]) -> None:
    """資料の中の画像の参照先がファイルとして実在するかを見る。"""
    prose = [line for _, line in prose_lines(lines)]
    for destination in (d for line in prose for d in IMAGE.findall(line)):
        target = image_path(destination)
        if target is not None and not (path.parent / target).is_file():
            problems.append(Problem(f"{label}.figure.{target}", "図の参照先のファイルが無い", "参照した画像をそのパスに置くか、Markdown 本文の Mermaid の図にする"))

def key_set(text: str) -> set[str]:
    return {key for key in re.split(r"[、,\s]+", text) if key}

def diagram_start(body: list[str]) -> int | None:
    """front matter（--- で囲む）、空行、%% の行を前置きとして飛ばし、erDiagram の行の位置を返す。ER 図でなければ None。"""
    index = 0
    while index < len(body) and not body[index].strip():
        index += 1
    if index < len(body) and body[index].strip() == "---":
        close = next((i for i in range(index + 1, len(body)) if body[i].strip() == "---"), None)
        if close is None:
            return None
        index = close + 1
    while index < len(body) and (not body[index].strip() or body[index].strip().startswith("%%")):
        index += 1
    return index if index < len(body) and body[index].strip() == "erDiagram" else None

def read_er(label: str, fences, problems: list[Problem], titles: dict[str, str] | None = None):
    """言語が mermaid の ER 図から、実体の属性、関係、class と style が指す実体を読む。ER 図が無ければ None。

    前置きと、描画とアクセシビリティだけを調整する行はデータの形を変えないので照合しない。
    erDiagram の行を含むのに前置きを読めないブロックは、黙って飛ばさずに違反にする。
    """
    diagrams = []
    for start, language, body in fences:
        if language != "mermaid":
            continue
        begin = diagram_start(body)
        if begin is not None:
            diagrams.append(body[begin:])
        elif any(line.strip() == "erDiagram" for line in body):
            problems.append(Problem(f"{label}.er.line[{start + 1}]", "ER 図の前置きを読めない", "erDiagram の前には、--- で囲んで閉じた front matter、空行、%% の行だけを置く"))
    if not diagrams:
        return None
    entities: dict[str, list[tuple[str, str, set[str], str]]] = {}
    relations: list[tuple[str, str]] = []
    styled: set[str] = set()
    for body in diagrams:
        current = None
        describing = False
        for raw in body[1:]:
            line = raw.strip()
            if describing:
                describing = "}" not in line
                continue
            if not line or line.startswith("%%"):
                continue
            if current is not None:
                if line == "}":
                    current = None
                elif attribute := ER_ATTRIBUTE.fullmatch(line):
                    entities[current].append((attribute[2], attribute[1], key_set(attribute[3]), attribute[4] or ""))
                else:
                    problems.append(Problem(f"{label}.er.{current}", f"ER 図の属性を読めない: {line}", "属性は「<型> <列名> <キー> \"<説明>\"」の形で一行に一つ書く"))
            elif block := ER_DESCRIPTION_BLOCK.fullmatch(line):
                describing = "}" not in block[1]
            elif entity := ER_ENTITY.fullmatch(line):
                current = entity[1]
                if current in entities:
                    problems.append(Problem(f"{label}.er.{current}", "ER 図に同じ実体の属性が二度ある", "一つの実体の属性は一か所にまとめる"))
                entities[current] = []
                if titles is not None:
                    titles[current] = entity[2] or ""
            elif relation := ER_RELATION.fullmatch(line):
                relations.append((relation[1], relation[2]))
            elif ER_DISPLAY.fullmatch(line):
                continue
            elif names := ER_STYLED.fullmatch(line):
                styled |= set(re.split(r"\s*,\s*", names[1] or names[2]))
            else:
                problems.append(Problem(f"{label}.er", f"ER 図の行を読めない: {line}", "関係は「<実体> <多重度>--<多重度> <実体> : \"<関係の名前>\"」、実体は「<名前> {」から「}」までに書く。描画の調整は accTitle、accDescr、direction、classDef、class、style の行で書く"))
        if describing:
            problems.append(Problem(f"{label}.er", "ER 図の accDescr の「{」が閉じていない", "複数行の accDescr は「}」で閉じる"))
    return entities, relations, styled

def values_problem(where: str, comment: str, listing: list[str]) -> Problem | None:
    """ER 図の説明の末尾に並べた取りうる値と業務の言葉が、列の一覧の「値：」と同じかを見る。"""
    if listing and not comment.endswith("。" + "|".join(listing)):
        return Problem(where, f"ER 図の説明の末尾が、列の一覧の取りうる値と違う: {'|'.join(listing)}", "説明の末尾の「。」の後に、列の一覧の「値：」の値と業務の言葉を「<値>（<業務の言葉>）」の形で、同じ順に「|」で区切って並べる")
    if not listing and "|" in comment:
        return Problem(where, "列の一覧に取りうる値が無いのに、ER 図の説明に「|」がある", "取りうる値が限られる列なら、列の一覧の意味の欄にも「値：」で並べる。そうでなければ「|」を使わない")
    return None

def check_foreign_keys(label: str, model: Model, entities, relations: list[tuple[str, str]], problems: list[Problem]) -> None:
    """ER 図の関係と FK の列を両向きに照合する。FK の相手は、同じ名前の列が PK か UK のテーブルとして探す。"""
    linked: dict[str, set[str]] = {}
    for left, right in relations:
        linked.setdefault(left, set()).add(right)
        linked.setdefault(right, set()).add(left)
    unique = {name: {column for column, _, keys, _ in rows if keys & {"PK", "UK"}} for name, rows in entities.items()}
    # FK の列ごとの、相手になりうるテーブル。名前から決まらなければ空にする。
    targets = {
        name: {column: {other for other in entities if other != name and column in unique[other]} for column, _, keys, _ in rows if "FK" in keys}
        for name, rows in entities.items()
    }
    undecided = any(read == [PENDING] for read, _ in model.references.values())
    for name in sorted(set(model.classification) & set(entities)):
        for column, candidates in targets[name].items():
            where = f"{label}.er.{name}.{column}"
            absent = sorted(other for other, (read, _) in model.references.items() if other not in entities and column in read)
            if candidates and not candidates & linked.get(name, set()):
                problems.append(Problem(where, f"FK の列があるのに、相手との関係が ER 図に無い: {sorted(candidates)}", "FK の相手との関係を、両端の多重度と関係の名前を付けて載せる。相手を指さない列なら、キーから FK を外す"))
            elif not candidates and absent:
                problems.append(Problem(where, f"FK の相手になる参照が ER 図に無い: {absent}", "FK でつながる参照したテーブルを、読む列と関係とともに載せる"))
            elif not candidates and not linked.get(name) and not undecided:
                problems.append(Problem(where, "FK の列があるのに、テーブルの関係が ER 図に一つも無い", "FK の相手を分類か参照の一覧に載せ、ER 図で結ぶ。相手がこの資料に無いなら、キーから FK を外す"))
    for left, right in sorted(set(relations)):
        if not any(not candidates or other in candidates for name, other in ((left, right), (right, left)) for candidates in targets.get(name, {}).values()):
            problems.append(Problem(f"{label}.er.relation", f"ER 図の関係に対応する FK の列が無い: {sorted((left, right))}", "相手を指す列のキーに FK を書く。FK でつながらないなら、関係を ER 図から外す"))
    for name in sorted(set(model.references) & set(entities) - set(linked)):
        problems.append(Problem(f"{label}.er.{name}", "FK でつながらない参照を ER 図に載せている", "ER 図から外す。読む列と持ち主は参照の一覧に残す"))

def check_er(label: str, model: Model, er, problems: list[Problem]) -> None:
    """ER 図が、列の一覧と参照の一覧を省かずに転記し、関係が FK の列と合っているかを見る。"""
    entities, relations, styled = er
    pending = {n for n, (read, _) in model.references.items() if read == [PENDING]}
    named = {n for pair in relations for n in pair} | set(entities) | styled
    for name in sorted(named):
        if name in pending:
            problems.append(Problem(f"{label}.er.{name}", f"読む列が「{PENDING}」の参照を ER 図に載せている", "持ち主の資料ができるまで、そのテーブルは図に載せない"))
        elif name not in model.classification and name not in model.references:
            problems.append(Problem(f"{label}.er.{name}", "ER 図の実体が分類の一覧にも参照の一覧にも無い", "ER 図には、分類か参照に載せたテーブルだけを書く"))
    for name in sorted(set(model.classification) | (named & set(model.references)) - pending):
        if name not in entities:
            problems.append(Problem(f"{label}.er.{name}", "ER 図にテーブルの属性が無い", "分類したテーブルは全列を、FK でつながる参照したテーブルは読む列を、属性として載せる"))
            continue
        drawn = {attribute: (kind, keys, comment) for attribute, kind, keys, comment in entities[name]}
        if name in model.references:
            expected = {column: None for column in model.references[name][0]}
        else:
            expected = {a["name"]: (a["type"], key_set(a["keys"]), a["nullable"], a["listing"]) for a in model.columns.get(name, [])}
        missing = [column for column in expected if column not in drawn]
        extra = [column for column in drawn if column not in expected]
        if missing:
            problems.append(Problem(f"{label}.er.{name}", f"ER 図に無い列がある: {missing}", "列を省略せず、列の一覧か読む列の全列を属性として載せる"))
        if extra:
            problems.append(Problem(f"{label}.er.{name}", f"列の一覧か読む列に無い属性がある: {extra}", "ER 図の属性を、列の一覧か参照の一覧の読む列に合わせる"))
        for column, want in expected.items():
            if column not in drawn:
                continue
            kind, keys, comment = drawn[column]
            if not comment.startswith((NULL_COMMENT, NOT_NULL_COMMENT)):
                problems.append(Problem(f"{label}.er.{name}.{column}", f"ER 図の説明が「{NULL_COMMENT}」でも「{NOT_NULL_COMMENT}」でも始まらない", f"NULL を許す列は「{NULL_COMMENT}」、許さない列は「{NOT_NULL_COMMENT}」で説明を始める"))
            elif want is not None and comment.startswith(NULL_COMMENT) != want[2]:
                problems.append(Problem(f"{label}.er.{name}.{column}", "ER 図の説明の頭が列の一覧の NULL と違う", f"列の一覧の NULL が「可」の列は「{NULL_COMMENT}」、「不可」の列は「{NOT_NULL_COMMENT}」で説明を始める"))
            if want is None:
                continue
            if issue := values_problem(f"{label}.er.{name}.{column}", comment, want[3]):
                problems.append(issue)
            if kind != want[0].replace(" ", "_") or keys != want[1]:
                problems.append(Problem(f"{label}.er.{name}.{column}", "ER 図の型かキーが列の一覧と違う", "属性の型とキー（PK、FK、UK とその組）を列の一覧と同じにする"))
    check_foreign_keys(label, model, entities, relations, problems)

def read_model(label: str, markdown: str, problems: list[Problem]) -> Model:
    lines = markdown.splitlines()
    prose = prose_lines(lines)
    model = Model()
    model.classification = parse_classification(label, prose, problems)
    model.references = parse_references(label, prose, problems)
    model.columns = parse_columns(label, prose, problems)
    model.headings = [m.group(1) for m in (TABLE_HEADING.match(line) for _, line in prose) if m]
    owner = None
    for _, line in prose:
        if heading := TABLE_HEADING.match(line):
            owner = heading[1]
        elif owner and line.strip():
            model.kind_lines.setdefault(owner, line.strip())
            owner = None
    return model

def columns_of(model: Model, name: str) -> list[str]:
    """分類したテーブルは列の一覧の列、参照したテーブルは読む列を返す。"""
    if name in model.references:
        return model.references[name][0]
    return [a["name"] for a in model.columns.get(name, [])]

def check_kind(label: str, name: str, model: Model, related: set[str], problems: list[Problem]) -> None:
    """分類の一覧の種類が、テーブルの説明の一行目と、ER 図の実体の見出しにも書かれているかを見る。"""
    kind = model.classification[name]["種類"]
    if kind not in KINDS:
        problems.append(Problem(f"{label}.{name}.種類", f"許可値ではない: {kind or '（空）'}", f"分類の一覧の「種類」列を{'・'.join(KINDS)}のいずれかにする。どれとも言えなければ、概念を見落としていないかを確かめる"))
        return
    if name in model.headings:
        found = KIND_LINE.match(model.kind_lines.get(name, ""))
        want = f"種類：{kind}（`<A>` と `<B>` をつなぐ）。" if kind == LINK_TABLE else f"種類：{kind}。"
        if not found or found[1] != kind:
            problems.append(Problem(f"{label}.definitions.{name}", f"テーブルの説明の最初の行が、分類の一覧と同じ種類「{kind}」で始まらない", f"定義の見出しの下を「{want}」で始める"))
        elif kind == LINK_TABLE:
            joined = set(re.findall(r"`([^`]+)`", found[2] or ""))
            if len(joined) < 2 or not joined <= set(model.classification) | set(model.references) or not joined <= related:
                problems.append(Problem(f"{label}.definitions.{name}", "対応表がつなぐ二つ以上のテーブルが書かれていないか、分類にも参照にも無いか、ER 図の関係で結ばれていない", f"「{want}」と書き、つなぐ相手のそれぞれと ER 図の関係で結ぶ"))
    if name in model.er_titles and model.er_titles[name] != f"{name}（{kind}）":
        problems.append(Problem(f"{label}.er.{name}", "ER 図の実体の見出しに、分類の一覧と同じ種類が無い", f'実体を `{name}["{name}（{kind}）"] {{` と書く'))

def check_model(label: str, model: Model, problems: list[Problem], *, base_events: bool) -> None:
    classification = model.classification
    classified, referenced = set(classification), set(model.references)
    defined, listed = set(model.headings), {n for n, rows in model.columns.items() if rows}
    for name in sorted(classified & referenced):
        problems.append(Problem(f"{label}.references.{name}", "同じテーブルを分類と参照の両方に載せている", "書くテーブルは分類に、ほかの資料が書くテーブルは参照にだけ載せる"))
    for name in sorted(defined - classified - referenced):
        problems.append(Problem(f"{label}.classification.{name}", "定義したテーブルが分類の一覧にも参照の一覧にも無い", "書くテーブルは分類に、ほかの資料が書くテーブルは参照に載せる"))
    for name in sorted(classified - defined):
        problems.append(Problem(f"{label}.definitions.{name}", "分類したテーブルの ### `名前` の見出しが無い", "何を一つの行にまとめるかを書く節を置く"))
    for name in sorted((classified & defined) - listed):
        problems.append(Problem(f"{label}.columns.{name}", "分類したテーブルに列の一覧が無い", f"定義の見出しの下に、見出し行が『| {' | '.join(COLUMN_HEADERS)} |』の表で全列を書く"))
    for name in sorted(referenced & defined):
        problems.append(Problem(f"{label}.definitions.{name}", "参照したテーブルに ### `名前` の定義の見出しがある", "定義は持ち主の資料にだけ置く"))
    related: dict[str, set[str]] = {}
    for left, right in model.relations:
        related.setdefault(left, set()).add(right)
        related.setdefault(right, set()).add(left)

    for name in sorted(classified & listed):
        row = classification[name]
        prefix = f"{label}.{name}"
        if row["性質"] not in ALLOWED_NATURES:
            problems.append(Problem(f"{prefix}.性質", f"許可値ではない: {row['性質']}", "業務か技術にする"))
        check_kind(label, name, model, related.get(name, set()), problems)
        if not row["根拠"]:
            problems.append(Problem(f"{prefix}.根拠", "分類の一覧の根拠の欄が空である", "保存を必要とする決まりの名前か要求の出どころを書く"))
        if not base_events or row["種類"] != "イベント":
            continue
        column_names = columns_of(model, name)
        is_business_base = row["性質"] == "業務" and name.endswith("_base_events")
        if is_business_base:
            if "version" not in column_names:
                problems.append(Problem(f"{prefix}.version", "基底イベントに、確定順の通し番号を表す `version` 列が無い", "基底イベントに、対象ごとの確定順の通し番号を列 `version` として置く"))
            resources = sorted(r for r in related.get(name, set()) if r in classification and classification[r]["種類"] != "イベント" and classification.get(r, {}).get("性質") == "業務")
            if not resources:
                problems.append(Problem(f"{prefix}.resource", "基底イベントが ER 図の関係でイベント以外の業務のテーブルと結ばれていない", "ER 図に、リソースと <対象>_base_events を結ぶ関係を書く"))
        if not name.endswith("_events"):
            problems.append(Problem(f"{prefix}.name", "イベントのテーブル名が _events で終わらない", "<対象>_base_events、<対象>_<過去分詞>_events、<処理>_<過去分詞>_eventsのどれかにする"))
            continue
        occurred = [a for a in model.columns.get(name, []) if a["name"] == OCCURRED_AT]
        if row["性質"] == "業務" and not name.endswith("_base_events"):
            if occurred:
                problems.append(Problem(f"{prefix}.時刻", f"詳細イベントが {OCCURRED_AT} の列を持つ", f"出来事の時点は基底イベントの {OCCURRED_AT} にだけ置く"))
            continue
        if not occurred:
            problems.append(Problem(f"{prefix}.{OCCURRED_AT}", f"{OCCURRED_AT} の列が無い", f"出来事が起きた時点を {OCCURRED_AT} として置く"))

    if base_events:
        business_events = {
            name for name, row in classification.items()
            if row["種類"] == "イベント" and row["性質"] == "業務" and name.endswith("_events")
        }
        business_bases = {name for name in business_events if name.endswith("_base_events")}
        for detail in sorted(business_events - business_bases):
            if not related.get(detail, set()) & business_bases:
                problems.append(Problem(f"{label}.base_events.{detail}", "詳細イベントに対応する基底イベントとの関係が無い", "ER 図の関係で、詳細イベントと対応する業務の基底イベントを結ぶ"))

BDD_HEADING = heading_pattern(3)

def snapshot_rows(lines: list[str]) -> tuple[list[str], list[list[str]]]:
    """直後にあるデータ表の列名と値の行を返す。表の形は example_table が確かめる。"""
    table = []
    for line in lines:
        if not table and not line.strip():
            continue
        if not line.lstrip().startswith("|"):
            break
        table.append(cells(line))
    if len(table) < 2:
        return [], []
    return [header.strip("`") for header in table[0]], table[2:]

def check_bdd_values(where: str, name: str, lines: list[str], model: Model, problems: list[Problem]) -> None:
    """定義したテーブルの値が、列の一覧の NULL と取りうる値に合うかを見る。範囲の行のセルは見ない。"""
    if name in model.references:
        return
    definitions = {a["name"]: a for a in model.columns.get(name, [])}
    headers, rows = snapshot_rows(lines)
    for row in rows:
        if len(row) != len(headers) or (row and row[0].replace("**", "").strip() == "（行なし）"):
            continue
        for header, cell in zip(headers, row):
            column = definitions.get(header)
            value = cell.replace("**", "").strip()
            if column is None or "〜" in value:
                continue
            if value == NULL_VALUE:
                if not column["nullable"]:
                    problems.append(Problem(f"{where}.{name}.{header}", f"NULL を許さない列に「{NULL_VALUE}」がある", f"列の一覧の NULL を「可」にするか、値を書く"))
            elif column["values"] is not None and value not in column["values"]:
                problems.append(Problem(f"{where}.{name}.{header}", f"取りうる値に無い値がある: {value or '（空）'}", "列の一覧の意味の欄に並べた値のどれかを書く。NULL なら「―」と書く"))

def check_bdd_tables(where, section, model, given, problems):
    lines = [line.strip() for _, line in section]
    before = [index for index, line in enumerate(lines) if line == "**Before**"]
    after = [index for index, line in enumerate(lines) if line == "**After**"]
    if len(before) != 1:
        problems.append(Problem(f"{where}.Before", "Before が一つ必要", "変更前のデータを Before に置く"))
    if len(after) != 1:
        problems.append(Problem(f"{where}.After", "After が一つ必要", "変更後のデータを After に置く"))
    if len(before) != 1 or len(after) != 1:
        return
    if before[0] >= after[0]:
        problems.append(Problem(f"{where}.After", "After が Before より前にある", "Before、After の順に置く"))
        return

    groups = []
    for phase, block in (("Before", lines[before[0] + 1:after[0]]), ("After", lines[after[0] + 1:])):
        tables = []
        for index, line in enumerate(block):
            if source := GIVEN_LABEL.fullmatch(line):
                if phase == "Before":
                    check_given_snapshot(where, source[1], block[index + 1:], given, problems)
                else:
                    problems.append(Problem(f"{where}.After.所与.{source[1]}", "After に所与の読み取り元がある", "所与の読み取り元の一覧は Before にだけ置く"))
                continue
            if table := TABLE_LABEL.fullmatch(line):
                name = table[1]
                snapshot = example_table(block[index + 1:])
                expected = columns_of(model, name)
                if not expected or expected == [PENDING] or snapshot is None or set(snapshot[0]) != set(expected):
                    problems.append(Problem(f"{where}.{phase}.{name}", "表の構造または列がテーブル定義と一致しない", "定義の全列か参照する全列を見出しにし、区切り行と値の行を置く"))
                else:
                    check_bdd_values(f"{where}.{phase}", name, block[index + 1:], model, problems)
                tables.append(name)
        if not tables or len(set(tables)) != len(tables):
            problems.append(Problem(f"{where}.{phase}", "テーブルが無いか同じテーブルが二つある", "比較する各テーブルを一度ずつ置く"))
        groups.append(tables)
    if groups[0] != groups[1]:
        problems.append(Problem(f"{where}.After", "Before と After のテーブルの並びが異なる", "同じテーブルを同じ順に置く"))

def check_bdd_section(label: str, prose: list[tuple[int, str]], problems: list[Problem]) -> None:
    """固定の「## BDD」の節を一つ持ち、節の第3レベルの見出しがすべて BDD の見出しで、BDD が一件以上あるか「該当なし。<理由>」があるかを見る。理由の有無は固定節の照合が見る。

    型で読めない見出しを黙って飛ばすと、BDD を一件も照合せずに合格させるからである。
    「[BDD-」で始まる見出しの形の誤りは check_bdds が報告するので、ここでは数えるだけにする。
    """
    sections = [index for index, (_, line) in enumerate(prose) if BDD_SECTION.fullmatch(line.rstrip())]
    if len(sections) != 1:
        problems.append(Problem(f"{label}.bdd", f"BDD の節（見出し『## BDD』）が{len(sections)}個ある", "資料の末尾に『## BDD』の節を一つ置き、BDD をその下に一件ずつ置く"))
        return
    start = sections[0]
    end = next((index for index in range(start + 1, len(prose)) if re.match(r"^#{1,2}\s", prose[index][1])), len(prose))
    count = 0
    for number, line in prose[start + 1:end]:
        if not re.match(r"^###\s", line):
            continue
        if BDD_HEADING_START.match(line):
            count += 1
        else:
            problems.append(Problem(f"{label}.line[{number + 1}]", f"BDD の節の第3レベルの見出しを BDD として読めない: {line.strip()}", "BDD の見出しを「### [BDD-<業務領域>-<3桁以上の番号>] <データの変化>」の形にする。BDD でない内容は BDD の節の外に置く"))
    if count == 0 and not any(line.startswith("該当なし") for _, line in prose[start + 1:end]):
        problems.append(Problem(f"{label}.bdd", "BDD の節に BDD が一件も無い", "文だけでは結果を取り違える一件があれば BDD を置く。無ければ「該当なし。<理由>」と書く"))

def check_bdds(label, prose, fences, model, given, domains, problems):
    numbers = {}
    for number, line, section, blocks in scenarios(prose, fences):
        where = f"{label}.line[{number + 1}]"
        heading = BDD_HEADING.match(line)
        if not heading:
            problems.append(Problem(where, "BDD の見出しが「### [BDD-<業務領域>-<3桁以上の番号>] <データの変化>」の形ではない", "BDD-<業務領域>- に続けて3桁以上の番号を置く"))
            continue
        if issue := number_problem(heading[1], numbers, number + 1, names=domains):
            problems.append(Problem(where, issue, "宣言した業務領域ID を使い、番号は1以上、3桁以上で、領域の中で一意にする"))
        if issue := scenario_step_problem(blocks):
            problems.append(Problem(f"{where}.Gherkin", issue, "Given、When、Then をこの順に書き、Given と Then の二つ目からの事実は And で一行に一つずつ書く"))
        check_bdd_tables(where, section, model, given, problems)
    return numbers

def check_overlaps(label: str, prose, fences, problems: list[Problem]) -> None:
    """重なりの表とシーケンス図が指す BDD が、この資料にあるかを見る。"""
    owned = owned_bdds(prose)
    for table in table_rows(prose, OVERLAP_HEADERS):
        for number, row in table:
            for identifier in BDD_ID.findall(row[-1]):
                if bdd_key(identifier) not in owned:
                    problems.append(Problem(f"{label}.overlap.line[{number + 1}]", f"重なりの表の {identifier} がこの資料に無い", "この資料の BDD の番号を書く。BDD にしない行は「—」、結果が決まっていなければ「未決」と書く"))
    for line, issue in business_sequence_problems(prose, fences):
        problems.append(Problem(f"{label}.sequence.line[{line}]", issue, "図の名前を宣言と、BDD の ID か「」で囲んだ名前をこの資料の見出しとそろえる。結果が決まっていなければ「未決」と書く"))

def find_copies(model: Model) -> list[dict]:
    """リソースとその詳細イベントの両方にある、キーでない同じ名前の列を警告として返す。"""
    classification = model.classification
    related: dict[str, set[str]] = {}
    for left, right in model.relations:
        related.setdefault(left, set()).add(right)
        related.setdefault(right, set()).add(left)
    warnings: list[dict] = []
    for base in sorted(n for n, r in classification.items() if r["種類"] == "イベント" and r["性質"] == "業務" and n.endswith("_base_events")):
        resources = [r for r in related.get(base, set()) if r in classification and classification[r]["種類"] != "イベント"]
        details = [d for d in related.get(base, set()) if d != base and d.endswith("_events") and d in classification and classification[d]["種類"] == "イベント" and classification[d]["性質"] == "業務"]
        for resource in resources:
            names = {a["name"] for a in model.columns.get(resource, []) if not a["key"]}
            for detail in details:
                for column in sorted(names & {a["name"] for a in model.columns.get(detail, []) if not a["key"]}):
                    warnings.append({"warning": f"{resource}.{column}", "detail": f"同じ名前の列がリソースと詳細イベント {detail} の両方にある", "howto": "今の業務知識の行いに要る複製かを読み直す。先回りした複製なら片方だけにする"})
    return warnings

def check_references(path: Path, model: Model, models: dict[Path, Model | None], entities, problems: list[Problem], unverified: list[dict]) -> None:
    for name, (read, link) in sorted(model.references.items()):
        if not link:
            continue
        target = (path.parent / link).resolve()
        if target not in models:
            try:
                models[target] = read_model(str(target), target.read_text(encoding="utf-8"), [])
            except OSError:
                models[target] = None
        owner = models[target]
        where = f"{path}.references.{name}"
        if owner is None:
            unverified.append({"unverified": str(target), "detail": f"持ち主の資料がまだ無いので、`{name}` の読む列を照合していない"})
            continue
        if read == [PENDING]:
            problems.append(Problem(where, f"持ち主の資料があるのに「{PENDING}」のまま残っている: {target}", "同じ入口で深めて、持ち主の列に替える"))
            continue
        if name not in owner.classification:
            problems.append(Problem(where, f"持ち主の資料がこのテーブルを分類していない: {target}", "リンクを、このテーブルへ書く業務の永続化の資料に直す"))
            continue
        missing = [c for c in read if c not in columns_of(owner, name)]
        if missing:
            problems.append(Problem(where, f"読む列が持ち主の列の一覧に無い: {missing}", "持ち主の列の一覧にある列名を使う。列が足りなければ持ち主の資料への変更案として返す"))
        definitions = {a["name"]: a for a in owner.columns.get(name, [])}
        for column, _, _, comment in entities.get(name, []):
            if column not in definitions:
                continue
            if issue := values_problem(f"{path}.er.{name}.{column}", comment, definitions[column]["listing"]):
                problems.append(issue)
            if comment.startswith((NULL_COMMENT, NOT_NULL_COMMENT)) and comment.startswith(NULL_COMMENT) != definitions[column]["nullable"]:
                problems.append(Problem(f"{path}.er.{name}.{column}", "ER 図の説明の頭が持ち主の列の一覧の NULL と違う", f"持ち主の NULL が「可」の列は「{NULL_COMMENT}」、「不可」の列は「{NOT_NULL_COMMENT}」で説明を始める"))

def judge(subject: Path, others: list[Path], texts: dict[Path, str]) -> tuple[list[Problem], list[dict], list[dict]]:
    """subject だけを判定し、others は重複の照合に読む。"""
    label = str(subject)
    problems: list[Problem] = []
    unverified: list[dict] = []
    models: dict[Path, Model | None] = {}
    model = read_model(label, texts[subject], problems)
    models[subject] = model
    if issue := domain_problem(subject, texts[subject]):
        problems.append(Problem(label, issue, "業務の約束、業務知識、永続化は業務領域のディレクトリに置き、業務領域ID はその README.md に一度だけ宣言する"))
    prose, fences = split_fences(texts[subject].splitlines())
    given = check_given_sources(label, prose, problems)
    for line, issue in section_problems(TEMPLATES, texts[subject]):
        problems.append(Problem(f"{label}.line[{line}]", issue, "ひな形の固定節は名前を変えずにすべて残す"))
    check_bdd_section(label, prose, problems)
    check_bdds(label, prose, fences, model, given, readme_declaration(subject)[1], problems)
    check_overlaps(label, prose, fences, problems)
    er = read_er(label, fences, problems, model.er_titles)
    if er is not None:
        model.relations = er[1]
        check_er(label, model, er, problems)
    elif model.classification and not any(line.strip() == "erDiagram" for _, language, body in fences if language == "mermaid" for line in body):
        problems.append(Problem(f"{label}.er", "ER 図が無い", "テーブルや関係の数に関係なく、論理テーブルの節に Mermaid の erDiagram を置く"))
    base_events = any(line.strip() == "<!-- 保存規約: 基底イベント -->" for _, line in prose)
    check_model(label, model, problems, base_events=base_events)
    check_figures(label, subject, texts[subject].splitlines(), problems)
    for path in others:
        if path == subject:
            continue
        other = read_model(str(path), texts[path], [])
        models[path] = other
        for name in sorted(set(model.classification) & set(other.classification)):
            problems.append(Problem(f"{label}.classification.{name}", f"同じテーブルをほかの資料も分類している: {path}", "テーブルは、そこへ書く業務の資料一本だけが分類する。分け方の一覧で自分が持ち主なら相手への変更案として返し、そうでなければ参照の一覧に移動する"))
    check_references(subject, model, models, er[0] if er else {}, problems, unverified)
    return problems, unverified, find_copies(model) if base_events else []

def main() -> int:
    if len(sys.argv) < 3 or sys.argv[1] not in {"check", "check-set"}:
        print(json.dumps({"error": "usage: immutable_model.py check <保存した資料のパス> [<ほかの永続化の資料のパス>...] | check-set <照合する永続化の資料のパス>..."}, ensure_ascii=False))
        return 2
    paths = [Path(arg).resolve() for arg in sys.argv[2:]]
    texts: dict[Path, str] = {}
    for path in paths:
        try:
            texts[path] = path.read_text(encoding="utf-8")
        except OSError as error:
            print(json.dumps({"error": f"読めない: {path}: {error}"}, ensure_ascii=False))
            return 2
        if not texts[path].strip():
            print(json.dumps({"error": f"資料が空である: {path}"}, ensure_ascii=False))
            return 2
    if sys.argv[1] == "check":
        problems, unverified, warnings = judge(paths[0], paths[1:], texts)
        for problem in problems:
            print(problem.emit())
        for item in unverified + warnings:
            print(json.dumps(item, ensure_ascii=False))
        print(json.dumps({"status": "ng" if problems else "ok", "subject": str(paths[0]), "problems": len(problems), "unverified": len(unverified), "warnings": len(warnings)}, ensure_ascii=False))
        return 1 if problems else 0
    total = 0
    unverified_count = 0
    for subject in paths:
        problems, unverified, warnings = judge(subject, paths, texts)
        for problem in problems:
            print(problem.emit())
        for item in unverified:
            print(json.dumps(item, ensure_ascii=False))
        for item in warnings:
            print(json.dumps(item, ensure_ascii=False))
        total += len(problems)
        unverified_count += len(unverified)
    print(json.dumps({"status": "ng" if total else "ok", "documents": len(paths), "problems": total, "unverified": unverified_count}, ensure_ascii=False))
    return 1 if total else 0

if __name__ == "__main__":
    raise SystemExit(main())
