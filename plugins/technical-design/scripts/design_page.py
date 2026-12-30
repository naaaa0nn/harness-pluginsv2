"""機能の一枚と全体の一枚の検査が共に使う部品。読めば一つに決まることだけを判定し、判断の中身は見ない。

壊れたらの表の列は FAILURE_COLUMNS。「確かめ方」は、見出しまで指すリンクか、「確かめていない。」で始まる文である。
どの関数も (行番号, 直すこと) を返す。
"""

import re
import sys
from collections import Counter, defaultdict
from pathlib import Path
from urllib.parse import unquote, urlsplit

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "internal/formal-model/scripts"))
from verification_record import BLANK, COMMENT, NONE, anchor, parts, prose, tables  # noqa: E402

SYSTEM, FEATURES = "全体.md", "機能"
FAILURES = "壊れたら、だれに何が起き、だれがどう戻すか"
CHECKED, OPEN = "どう確かめたか", "まだ決まっていないこと"
FAILURE_COLUMNS = ["起きること", "困る人と、困り方", "気づき方と、かかる時間", "戻す人と、戻し方", "確かめ方"]
COMPONENTS, LAYOUT = "部品と、分けた理由", "構成"
PARTNERS = "頼る相手"
UNCHECKED = re.compile(r"確かめていない。\s*(\S.*)")
ACCEPTED = re.compile(r"[^\s、。][^。]*?が、?\S.*を、?引き受け.*")

LINK = re.compile(r"\]\([ \t]*(<[^>\n]+>|(?:[^\s()\\]|\\.|\([^()\n]*\))+)(?:[ \t]+[\"'][^\n]*?[\"'])?[ \t]*\)")
CODE = re.compile(r"(`+)(?!`).*?(?<!`)\1(?!`)")
PLACEHOLDER = re.compile(r"<[^<>`]*[^\x00-\x7f<>`][^<>`]*>")
CODED = re.compile(r"(?<![A-Za-z0-9])(?:RULE|NFR|FAIL|REQ)-[0-9]+")
SERIES = re.compile(r"\s*(?:#{1,6}\s+|[-*+]\s+|[0-9]+[.)]\s+|\|\s*)[*`]*([A-Z]+)-([0-9]+)(?![0-9])")
PARTICIPANT = re.compile(r"^(?:create\s+)?(actor|participant)\s+(\S+?)(?:\s+as\s+(.+))?$")
MESSAGE = re.compile(r"^(\w+?)\s*(?:<<)?--?(?:>>|>|x|\))[+-]?\s*(\w+)\s*:\s*\S")


def spans(path):
    """## の節を (見出し, 見出しの行番号, 次の節の手前の行番号) で返す。"""
    found = [(number, title) for number, title, _ in parts(prose(path), 2)]
    ends = [number - 1 for number, _ in found[1:]] + [len(path.read_text(encoding="utf-8").splitlines())]
    return [(title, number, end) for (number, title), end in zip(found, ends)]


def links(text):
    """インラインコードの外にあるリンクの行き先を返す。"""
    return [match[1].removeprefix("<").removesuffix(">") for match in LINK.finditer(CODE.sub("", text))]


def local(raw):
    url = urlsplit(raw)
    return not url.scheme and not url.netloc


def resolve(path, raw):
    """リンクが指す (ファイル, 見出しのアンカー) を返す。"""
    location, _, fragment = raw.partition("#")
    return ((path.parent / unquote(location)) if location else path).resolve(), unquote(fragment)


def anchors(path):
    found, seen = set(), Counter()
    for _, line in prose(path):
        if match := re.match(r" {0,3}#{1,6}[ \t]+(.*?)[ \t]*#*$", line):
            key = anchor(re.sub(r"!?\[([^\]]*)\]\([^)]*\)", r"\1", match[1]).strip())
            found.add(f"{key}-{seen[key]}" if seen[key] else key)
            seen[key] += 1
    return found


def link_problems(path):
    for number, line in prose(path):
        for raw in links(line):
            if not local(raw):
                continue
            target, fragment = resolve(path, raw)
            if not target.exists():
                yield number + 1, f"リンク先のファイルが無い: {raw}"
            elif fragment and target.suffix == ".md" and fragment not in anchors(target):
                yield number + 1, f"リンク先に見出しが無い: {raw}"


def number_problems(path):
    """RULE、NFR、FAIL、REQ と、行の頭で続きの番号になっている別の記号を挙げる。BDD の例と、AZ の名前は除く。"""
    series = defaultdict(dict)
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        for name in dict.fromkeys(CODED.findall(line)):
            yield number, f"番号で指している。名前と、見出しへのリンクにする: {name}"
        if (match := SERIES.match(line)) and match[1] not in ("BDD", "AZ", "RULE", "NFR", "FAIL", "REQ"):
            series[match[1]].setdefault(int(match[2]), number)
    for prefix, found in series.items():
        if any(value + 1 in found for value in found):
            yield min(found.values()), f"別の記号で番号を付けている。名前にする: {prefix}-{min(found)}"


def written(text):
    """リンクの行き先を除いた文が、空でも、テンプレートの欄のままでもないか。"""
    return not BLANK.fullmatch(LINK.sub("]", text))


def section_problems(path, names):
    """題名の下の文と、固定の見出しが一つずつあり、中身があるか。"""
    lines = prose(path)
    raw = COMMENT.sub(lambda match: "\n" * match[0].count("\n"), path.read_text(encoding="utf-8")).splitlines()
    first = next((number for number, line in lines if line.startswith("## ")), len(raw))
    if not any(line.strip() and not line.startswith("# ") for number, line in lines if number < first):
        yield 1, "題名の下に、最優先すること、譲ること、選んだ作り方が無い"
    chapters = spans(path)
    for name in names:
        found = [(number, end) for title, number, end in chapters if title == name]
        if len(found) != 1:
            yield (found[1][0] if found else 1), f"「{name}」の節が{'二つ以上ある' if found else '無い'}"
            continue
        number, end = found[0]
        body = [line.strip() for line in raw[number:end] if line.strip()]
        if not any(not line.startswith("#") for line in body):
            yield number, f"「{name}」に中身が無い"
        elif body[0].startswith("該当なし") and not ((match := NONE.fullmatch(body[0])) and written(match[1])):
            yield number, f"「{name}」の「該当なし。」に理由が無い"


def placeholder_problems(path):
    for number, line in prose(path):
        for name in PLACEHOLDER.findall(CODE.sub("", LINK.sub("]", line))):
            yield number + 1, f"テンプレートの欄が残っている: {name}"


def cell_problems(path):
    """どの表にも、空の升が無いか。壊れたらの表は failure_problems が見る。"""
    for table in tables(prose(path)):
        if table and table[0][1] != FAILURE_COLUMNS:
            for number, row in table[1:]:
                if not all(row) or len(row) != len(table[0][1]):
                    yield number, "表に空の升がある"


def failure_tables(path):
    return [table for table in tables(prose(path)) if table and table[0][1][0] == FAILURE_COLUMNS[0]]


def check_problem(cell):
    """「確かめ方」の升が、決めた形のどれでもなければ、理由を返す。"""
    if not written(cell):
        return "「確かめ方」が書かれていない"
    if match := UNCHECKED.fullmatch(cell):
        if not written(match[1]):
            return "「確かめていない。」の後に、引き受けた人と失うものか、いつ何をするかが無い"
        if "引き受け" in match[1] and not ACCEPTED.search(match[1]):
            return "「引き受けた」に、だれが、何を失うことをかが無い"
        return None
    if any(local(raw) and raw.partition("#")[2] for raw in links(cell)):
        return None
    return "「確かめ方」が、見出しへのリンクでも、「確かめていない。」で始まる文でもない"


def failure_rows(path):
    """壊れたらの表の行を (行番号, 起きること, 確かめ方の升) で返す。"""
    for table in failure_tables(path):
        for number, row in table[1:]:
            yield number, row[0], row[-1] if len(row) == len(FAILURE_COLUMNS) else ""


def failure_problems(path):
    seen = {}
    for table in failure_tables(path):
        number, columns = table[0]
        if columns != FAILURE_COLUMNS or len(table) == 1:
            yield number, f"「{'｜'.join(FAILURE_COLUMNS)}」の表にし、行を書く"
            continue
        for number, row in table[1:]:
            if len(row) != len(columns):
                yield number, "表の升の数が違う"
                continue
            for column, cell in zip(columns[:-1], row):
                if not written(cell):
                    yield number, f"「{column}」が書かれていない"
            if problem := check_problem(row[-1]):
                yield number, problem
            if row[0] in seen and written(row[0]):
                yield number, f"{seen[row[0]]} 行目と同じことが起きている: {row[0]}"
            seen.setdefault(row[0], number)


def diagrams(path):
    """mermaid のブロックを、行番号付きの行の一覧で返す。"""
    text = COMMENT.sub(lambda match: "\n" * match[0].count("\n"), path.read_text(encoding="utf-8"))
    found, block, language = [], None, ""
    for number, line in enumerate(text.splitlines(), 1):
        line = line.strip()
        if line.startswith("```"):
            if block is None:
                block, language = [], line[3:].strip()
            else:
                found += [block] if language == "mermaid" and block else []
                block = None
        elif block is not None:
            block.append((number, line))
    return found


def plain(text):
    return re.sub(r"[`*]", "", LINK.sub("]", text)).replace("[", "").replace("]", "").strip()


class Components:
    """全体の一枚の「部品と、分けた理由」と「構成」が挙げる名前と、部品の表の「頼る相手」。"""

    def __init__(self, path):
        self.names, self.partners = [], None
        for title, start, end in spans(path):
            if title not in (COMPONENTS, LAYOUT):
                continue
            lines = [(number, line) for number, line in prose(path) if start <= number < end]
            for table in tables(lines):
                header, *rows = [[plain(cell) for cell in row] for _, row in table]
                self.names += [cell for row in rows for cell in row]
                if title == COMPONENTS and PARTNERS in header:
                    column = header.index(PARTNERS)
                    self.partners = (self.partners or []) + [(row[0], row[column]) for row in rows if len(row) > column]
            for _, line in lines:
                self.names += [plain(bold or code) for bold, code in re.findall(r"\*\*(.+?)\*\*|`([^`]+)`", line)]
            for block in diagrams(path):
                if start < block[0][0] <= end:
                    self.names += [re.sub(r"<br\s*/?>", "", name) for _, line in block for name in re.findall(r"\"([^\"]+)\"", line)]

    def knows(self, name):
        return any(name in known for known in self.names)

    def talk(self, one, other):
        """どちらかの「頼る相手」に、もう片方があるか。"""
        return any(a in name and b in partners for name, partners in self.partners for a, b in ((one, other), (other, one)))


def sequence_problems(path, components):
    """シーケンス図の相手が宣言され、全体の一枚にあり、やり取りが「頼る相手」と合うか。"""
    for block in diagrams(path):
        if not any(line == "sequenceDiagram" for _, line in block):
            continue
        names, people = {}, set()
        for number, line in block:
            if match := PARTICIPANT.match(line):
                kind, alias, label = match.groups()
                names[alias] = plain(label or alias)
                if kind == "actor":
                    people.add(alias)
                elif components and not components.knows(names[alias]):
                    yield number, f"図の相手が、全体の「{COMPONENTS}」にも「{LAYOUT}」にも無い: {names[alias]}"
            elif match := MESSAGE.match(line):
                ends = match.groups()
                missing = [end for end in ends if end not in names]
                for end in missing:
                    yield number, f"図の相手が actor にも participant にも宣言されていない: {end}"
                if missing or people.intersection(ends) or ends[0] == ends[1] or not components or components.partners is None:
                    continue
                pair = [names[end] for end in ends]
                if all(components.knows(name) for name in pair) and not components.talk(*pair):
                    yield number, f"図のやり取りが、全体の部品の表の「{PARTNERS}」に無い: {' と '.join(pair)}"


def page_problems(path, sections, components):
    yield from section_problems(path, sections)
    yield from placeholder_problems(path)
    yield from cell_problems(path)
    yield from failure_problems(path)
    yield from sequence_problems(path, components)


def notes(path, components):
    """合格しても、照らせていないことを返す。"""
    if any(line == "sequenceDiagram" for block in diagrams(path) for _, line in block):
        if components is None:
            yield f"{SYSTEM} が無いので、シーケンス図の相手は照らしていない"
        elif components.partners is None:
            yield f"全体の部品の表に「{PARTNERS}」の列が無いので、シーケンス図のやり取りは照らしていない"


def main(description, name, check):
    """check(資料) は (直すことの一覧, 照らせていないことの一覧) を返す。直すことは (資料, 行番号, 文)。"""
    if len(sys.argv) != 2:
        print(f"usage: {Path(sys.argv[0]).name} <{name}の絶対パス>\n\n{description}", file=sys.stderr)
        return 2
    path = Path(sys.argv[1])
    if not path.is_absolute() or not path.is_file():
        print(f"実在する資料を絶対パスで渡す: {path}", file=sys.stderr)
        return 2
    try:
        found, unseen = check(path.resolve())
    except (OSError, UnicodeError) as error:
        print(f"資料を読めない: {error}", file=sys.stderr)
        return 2
    for source, number, message in found:
        print(f"{source}:{number}: {message}", file=sys.stderr)
    if found:
        return 1
    print(f"OK: {path}")
    for message in unseen:
        print(f"未確認: {message}")
    return 0
