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
OUTSIDE = re.compile(r"^範囲の外:\s*(?:\[[^\]]*\]\([^)\s]+\)|「[^」]+」（[^）]+）)$")
TABLE_LABEL = re.compile(r"^\*\*`([^`|]+)`\*\*$")
LINK = re.compile(r"^\[([^\]]+)\]\(([^)\s]+)\)$")
DOMAIN = r"[A-Z]+(?:-[A-Z]+)*"
BDD_ID = re.compile(rf"BDD-({DOMAIN})-([0-9]{{3,}})")
# 資料の種類を表す略号は ID に入れないので、業務領域の語としても受けない。
KIND_CODES = {"BK", "BC", "UJ", "CDM"}
DOMAIN_LINE = re.compile(rf"^業務領域ID:[ \t]*`({DOMAIN})`[ \t]*$", re.MULTILINE)
# 業務領域に属さず、自分の名前で番号を付ける資料。
OWN_NAMES = ("ユースケース", "業務連携")
OWN_NAME_LINES = {kind: re.compile(rf"^{kind}ID:[ \t]*`({DOMAIN})`[ \t]*$", re.MULTILINE) for kind in OWN_NAMES}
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


def domain_lines(text, pattern=DOMAIN_LINE):
    """コードブロックとコメントの外にある業務領域ID の宣言。pattern を渡すと、その宣言。"""
    text = re.sub(r"<!--.*?(?:-->|\Z)", "", text, flags=re.DOTALL)
    prose, _ = split_fences(text.splitlines())
    return set(pattern.findall("\n".join(line for _, line in prose)))


def own_names(text, kind):
    """コードブロックとコメントの外にある、ユースケースID か業務連携ID の宣言。"""
    return domain_lines(text, OWN_NAME_LINES[kind])


def own_name_problems(path, text, kind):
    """業務領域をまたぐ資料は、業務領域のディレクトリの外に置き、自分の名前だけを宣言する。"""
    if readme := readme_declaration(path)[0]:
        yield 1, f"{kind}が業務領域のディレクトリの中にある（業務領域ID を宣言する {readme} の下から出す）"
    if len(own_names(text, kind)) != 1:
        yield 1, f"{kind}ID の宣言が一つ必要（表題の下に「{kind}ID: `<語>`」の行を置く）"
    if domain_lines(text):
        yield 1, f"{kind}に業務領域ID を宣言している（自分の名前を {kind}ID で宣言する）"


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


def domain_problem(path, text):
    """業務領域の資料が業務領域のディレクトリに置かれ、宣言が README.md だけにあるかを見る。"""
    if domain_lines(text):
        return "業務領域ID を資料の本文に宣言している（業務領域のディレクトリの README.md にだけ書く）"
    domains = readme_declaration(path)[1]
    if not domains:
        return "業務領域のディレクトリの外にある（上のどの README.md にも「業務領域ID: `<語>`」の宣言が無い）"
    if len(domains) > 1:
        return f"業務領域ID の宣言が食い違っている: {'、'.join(sorted(domains))}"
    return None


def number_problem(identifier, numbers, line, subject="BDD", *, names, owner="業務領域"):
    """names は宣言した語。一つに決まらないことは宣言の検査が知らせるので、ここでは語を照合しない。"""
    prefix = subject + (" " if subject == "BDD" else "")
    key = bdd_key(identifier)
    if key is None:
        if re.fullmatch(rf"BDD-{DOMAIN}-0{{3,}}", identifier):
            return f"{prefix}の番号が 0 である"
        return f"{prefix}の見出しが BDD-<{owner}>-<3桁以上の番号> の ID を持っていない"
    if len(names) == 1 and key[0] not in names:
        return f"{identifier} の{owner}が宣言の {next(iter(names))} と一致しない"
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
