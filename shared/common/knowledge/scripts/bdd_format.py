"""同梱書式で資料やテストが読み取る BDD の構造。"""

import json
import re
from collections import Counter
from dataclasses import dataclass
from urllib.parse import unquote, urlsplit


HEADING = re.compile(r"^(#{1,6})\s+")
BDD_HEADING_START = re.compile(r"^#{1,6}\s+\[BDD-")
CLASSIFICATION_HEADERS = ["性質", "論理テーブル", "保存表現", "根拠"]
COLUMN_HEADERS = ["列", "型", "NULL", "キー", "意味"]
GIVEN_HEADERS = ["所与の読み取り元", "読む事実", "持ち主"]
GIVEN_LABEL = re.compile(r"^\*\*所与:\s*(.+?)\*\*\s*$")
# 範囲の外の持ち主は、同じ配布物にあればリンク、別の配布物にあれば「名前」（持ち主の資料）で指す。
# 配布物は version ごとのディレクトリに入るので、またいでリンクすると version を焼き付ける。
# 別の配布物にある資料は「名前」（資料の見本〈題〉）で指す。リンクにすると version を焼き付けるため。
OUTSIDE_NAME = re.compile(r"^「[^」]+」（[^）]+）$")
OUTSIDE = re.compile(r"^範囲の外:\s*(?:\[[^\]]*\]\([^)\s]+\)|「[^」]+」（[^）]+）)$")
TABLE_LABEL = re.compile(r"^\*\*`([^`|]+)`\*\*$")
LINK = re.compile(r"^\[([^\]]+)\]\(([^)\s]+)\)$")
DOMAIN = r"[A-Z]+(?:-[A-Z]+)*"
BDD_ID = re.compile(rf"BDD-({DOMAIN})-([0-9]{{3,}})")
# 資料の種類を表す略号は ID に入れないので、業務領域の語としても受けない。
KIND_CODES = {"BK", "BC", "UJ", "CDM", "QDM"}
DOMAIN_LINE = re.compile(rf"^業務領域ID:[ \t]*`({DOMAIN})`[ \t]*$", re.MULTILINE)
STEP = re.compile(r"(Given|When|Then|And):\s*\S")
NOTE = re.compile(r"(?:NOTE|Reason):")
SEPARATOR = re.compile(r":?-+:?")
CELL_SEPARATOR = re.compile(r"(?<!\\)\|")


@dataclass
class Problem:
    path: str
    detail: str
    howto: str

    def emit(self) -> str:
        return json.dumps(self.__dict__, ensure_ascii=False)


def heading_pattern(level):
    return re.compile(rf"^{'#' * level}\s+\[(BDD-[^\]\s]+)\]\s+\S")


def bdd_key(identifier):
    """ID を (業務領域, 番号) にする。番号は桁が違っても同じ数なら同じ番号にする。"""
    match = BDD_ID.fullmatch(identifier)
    if match:
        domain, digits = match.groups()
        number = digits.lstrip("0")
        if number and not KIND_CODES.intersection(domain.split("-")):
            return domain, number
    return None


def domain_lines(text):
    """コードブロックとコメントの外にある業務領域ID の宣言。"""
    text = re.sub(r"<!--.*?(?:-->|\Z)", "", text, flags=re.DOTALL)
    prose, _ = split_fences(text.splitlines())
    return set(DOMAIN_LINE.findall("\n".join(line for _, line in prose)))


def readme_declaration(path):
    """資料の親へたどって最初に宣言を持つ README.md と、その語。無ければ (None, 空)。"""
    for directory in path.resolve().parents:
        readme = directory / "README.md"
        try:
            found = domain_lines(readme.read_text(encoding="utf-8"))
        except (OSError, UnicodeError):
            found = set()
        if found:
            return readme, found
        if (directory / ".git").exists():
            break
    return None, set()


def declared_domains(path, text):
    """資料自身の宣言と、親の README.md の宣言を合わせたもの。"""
    return domain_lines(text) | readme_declaration(path)[1]


def number_problem(identifier, numbers, line, subject="BDD", *, domains):
    prefix = subject + (" " if subject == "BDD" else "")
    key = bdd_key(identifier)
    if key is None:
        if re.fullmatch(rf"BDD-{DOMAIN}-0{{3,}}", identifier):
            return f"{prefix}の番号が 0 である"
        return f"{prefix}の見出しが BDD-<業務領域>-<3桁以上の番号> の ID を持っていない"
    if not domains:
        return f"{prefix}の業務領域ID の宣言が無い（資料の業務領域のディレクトリの README.md に「業務領域ID: `<語>`」の行を置く）"
    if len(domains) > 1:
        return f"業務領域ID の宣言が食い違っている: {'、'.join(sorted(domains))}"
    domain = next(iter(domains))
    if key[0] != domain:
        return f"{identifier} の業務領域が宣言の {domain} と一致しない"
    if key in numbers:
        return f"{prefix}の番号が {numbers[key]} 行目と重複している（{identifier} が資料の中で重複している）"
    numbers[key] = line
    return None


def step_problem(body):
    """Given、When、Then の順と、And が直前の種類に属することを確かめる。"""
    lines = [line.strip() for line in body if line.strip()]
    if sum(line.startswith("When:") for line in lines) > 1:
        return "一つの BDD に When が二つ以上ある"
    kinds = []
    for line in lines:
        if NOTE.match(line):
            if "Then" not in kinds:
                return "注記は Then の後に置く"
            kinds.append("NOTE")
            continue
        step = STEP.match(line)
        if step is None:
            return "Given、When、Then、And の各行を、キーワードとコロンに続けて内容を伴う一行で書く"
        if kinds and kinds[-1] == "NOTE":
            return "注記の後にステップを置かない。注記は Then とその And の後にまとめる"
        if step[1] == "And":
            if not kinds:
                return "BDD を And で始めない。最初の行は Given にする"
            if kinds[-1] == "When":
                return "When の後に And を置かない。When には一つの要求か出来事だけを書く"
            kinds.append(kinds[-1])
        elif kinds and kinds[-1] == step[1]:
            return f"{step[1]} を続けて書かない。同じ種類の二つ目からは And で書く"
        else:
            kinds.append(step[1])
    order = [kind for index, kind in enumerate(kinds) if kind != "NOTE" and (index == 0 or kinds[index - 1] != kind)]
    if order != ["Given", "When", "Then"]:
        return "Given、When、Then をこの順に書く。Given と Then に続く事実は And で書く"
    return None


def split_fences(lines):
    prose = []
    fences = []
    start = None
    for number, line in enumerate(lines):
        stripped = line.strip()
        if stripped.startswith("```"):
            if start is None:
                start, language, body = number, stripped[3:].strip(), []
            else:
                fences.append((start, language, body))
                start = None
        elif start is None:
            prose.append((number, line))
        else:
            body.append(line)
    return prose, fences


def scenarios(prose, fences):
    """BDD 見出しから次の同階層以上の見出しまでを切り出す。"""
    headings = [(index, HEADING.match(line)) for index, (_, line) in enumerate(prose)]
    headings = [(index, match) for index, match in headings if match]
    for position, (index, heading) in enumerate(headings):
        number, line = prose[index]
        if not BDD_HEADING_START.match(line):
            continue
        end = next(
            (i for i, h in headings[position + 1:] if len(h[1]) <= len(heading[1])),
            len(prose),
        )
        end_line = prose[end][0] if end < len(prose) else float("inf")
        blocks = [body for start, language, body in fences if number < start < end_line and language == "gherkin"]
        yield number, line, prose[index + 1:end], blocks


def scenario_step_problem(blocks):
    if len(blocks) != 1:
        return "一件の BDD に gherkin のブロックを一つ置く"
    return step_problem(blocks[0])


def cells(line):
    cells = CELL_SEPARATOR.split(line.strip())
    if cells[0] == "":
        cells.pop(0)
    if cells and cells[-1] == "":
        cells.pop()
    return [cell.strip() for cell in cells]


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


def local_reference(document, link):
    """ローカルで照合できる資料のパスを返す。外部の URI は開かない。"""
    try:
        target = urlsplit(link)
    except ValueError:
        return None
    if not target.scheme and not target.netloc and target.path:
        return (document.parent / unquote(target.path)).resolve()
    return None


def document_bdd_counts(path, cache):
    if path not in cache:
        try:
            text = path.read_text(encoding="utf-8")
        except (OSError, UnicodeError):
            cache[path] = None
        else:
            text = re.sub(r"<!--.*?(?:-->|\Z)", "", text, flags=re.DOTALL)
            prose, _ = split_fences(text.splitlines())
            pattern = re.compile(r"^#{1,6}\s+\[(BDD-[^\]\s]+)\]\s+\S")
            cache[path] = Counter(
                key for _, line in prose if (match := pattern.match(line))
                if (key := bdd_key(match[1]))
            )
    return cache[path]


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


def check_mapping(path, prose, own, problems, unverified, *, headers):
    """対応の表があれば、欄の形と、指した BDD が実在するかを見る。"""
    label = str(path)
    words = {"対象外", "要照合", "未決", "未着手"}
    tables = table_rows(prose, headers)
    if not tables:
        return
    if len(tables) > 1:
        problems.append(Problem(f"{label}.mapping", f"見出し行が『| {' | '.join(headers)} |』の対応の表が{len(tables)}個ある", "対応表は一つにまとめる"))
        return
    seen = set()
    sources = {}
    for number, row in tables[0]:
        where = f"{label}.mapping.line[{number + 1}]"
        source = LINK.fullmatch(row[0]) if len(row) == 2 else None
        named = OUTSIDE_NAME.fullmatch(row[0]) if len(row) == 2 and not source else None
        if not source and not named:
            problems.append(Problem(where, "対応の行が、根拠への Markdown リンクか「名前」（資料の見本〈題〉）と、この資料のBDDの欄の2列になっていない", "同じ配布物の中はリンク、またぐときは名前で一行に一つ書く"))
            continue
        if named:
            if row[0] in seen:
                problems.append(Problem(where, f"根拠の {row[0]} が二行ある", "同じ根拠は一行にまとめる"))
            seen.add(row[0])
            unverified.append({"unverified": row[0], "detail": "根拠が別の配布物にあるので、BDD の実在を照合していない"})
            if row[1] not in words:
                own_targets = [x.strip() for x in row[1].split("、")]
                own_keys = [bdd_key(x) for x in own_targets]
                if None in own_keys:
                    problems.append(Problem(where, f"この資料のBDDの欄が許された形ではない: {row[1]}", f"BDD-<業務領域>-<番号> を「、」で区切ったものか、{'・'.join(sorted(words))} のどれかにする。理由は表の後の本文に書く"))
                else:
                    for x, k in zip(own_targets, own_keys):
                        if k not in own:
                            problems.append(Problem(where, f"この資料に {x} が無い", "この資料にある BDD の番号を書く"))
            continue
        identifier, link = source.groups()
        target = local_reference(path, link)
        key = bdd_key(identifier)
        if identifier.startswith("BDD-") and (key is None or target is None):
            problems.append(Problem(where, "BDD の根拠に資料と有効な ID が必要", "左欄を [BDD の ID](資料への相対パス) とする"))
            continue
        if key:
            reference = (target, key)
        elif target:
            reference = (target, unquote(urlsplit(link).fragment))
        else:
            reference = link
        if reference in seen:
            problems.append(Problem(where, f"根拠の {identifier} が二行ある: {link}", "同じ根拠は一行にまとめる"))
        elif key:
            ids = document_bdd_counts(target, sources)
            if ids is None:
                unverified.append({"unverified": str(target), "detail": f"{identifier} を照合する根拠資料が読めない"})
            elif key not in ids:
                problems.append(Problem(where, f"参照した資料に {identifier} が無い", "リンク先の資料にある BDD の番号を書く"))
            elif ids[key] > 1:
                problems.append(Problem(where, f"参照した資料で {identifier} が重複している", "資料内の番号を一意にする"))
        seen.add(reference)
        if row[1] in words:
            continue
        targets = [target.strip() for target in row[1].split("、")]
        keys = [bdd_key(target) for target in targets]
        if None in keys:
            problems.append(Problem(where, f"この資料のBDDの欄が許された形ではない: {row[1]}", f"BDD-<業務領域>-<番号> を「、」で区切ったものか、{'・'.join(sorted(words))} のどれかにする。理由は表の後の本文に書く"))
            continue
        for target, key in zip(targets, keys):
            if key not in own:
                problems.append(Problem(where, f"この資料に {target} が無い", "この資料にある BDD の番号を書く"))
