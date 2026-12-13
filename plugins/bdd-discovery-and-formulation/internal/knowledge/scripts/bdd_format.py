"""同梱書式で資料やテストが読み取る BDD の構造。"""

import re
from collections import Counter
from urllib.parse import unquote, urlsplit


HEADING = re.compile(r"^(#{1,6})\s+")
BDD_HEADING_START = re.compile(r"^#{1,6}\s+\[BDD-")
TABLE_LABEL = re.compile(r"^\*\*`([^`|]+)`\*\*$")
LINK = re.compile(r"^\[([^\]]+)\]\(([^)\s]+)\)$")
BDD_ID = re.compile(r"BDD-([A-Z]+)-([0-9]{3,})")
STEP = re.compile(r"(Given|When|Then):\s*\S")
NOTE = re.compile(r"(?:NOTE|Reason):")
SEPARATOR = re.compile(r":?-+:?")
CELL_SEPARATOR = re.compile(r"(?<!\\)\|")


def heading_pattern(kind, level):
    return re.compile(rf"^{'#' * level}\s+\[(BDD-{kind}-[0-9]+)\]\s+\S")


def bdd_key(identifier, kind=None):
    match = BDD_ID.fullmatch(identifier)
    if match:
        prefix, digits = match.groups()
        number = digits.lstrip("0")
        if number and (kind is None or prefix == kind):
            return prefix, number
    return None


def number_problem(identifier, numbers, line, kind, subject="BDD"):
    prefix = subject + (" " if subject == "BDD" else "")
    key = bdd_key(identifier, kind)
    if key is None:
        if re.fullmatch(rf"BDD-{kind}-0{{3,}}", identifier):
            return f"{prefix}の番号が 0 である"
        return f"{prefix}の見出しが3桁以上の番号を持っていない"
    if key in numbers:
        return f"{prefix}の番号が {numbers[key]} 行目と重複している（{identifier} が資料の中で重複している）"
    numbers[key] = line
    return None


def step_problem(body):
    lines = [line.strip() for line in body if line.strip()]
    if sum(line.startswith("When:") for line in lines) > 1:
        return "一つの BDD に When が二つ以上ある"
    steps = [STEP.match(line) for line in lines[:3]]
    if len(steps) != 3 or any(step is None for step in steps):
        return "Given、When、Then をこの順に内容を伴う各一行で書く"
    if [step[1] for step in steps] != ["Given", "When", "Then"]:
        return "Given、When、Then をこの順に各一行で書く"
    if any(not NOTE.match(line) for line in lines[3:]):
        return "Then の後には注記だけを置く。And は使わない"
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
            pattern = re.compile(r"^#{1,6}\s+\[(BDD-[A-Z]+-[0-9]+)\]\s+\S")
            cache[path] = Counter(
                key for _, line in prose if (match := pattern.match(line))
                if (key := bdd_key(match[1]))
            )
    return cache[path]
