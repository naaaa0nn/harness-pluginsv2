"""BDD の見出し、ID と語の宣言、Gherkin のステップを読む部品。"""

import re
import sys
from collections import Counter
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "document-consistency/scripts"))
from markdown_text import split_fences


HEADING = re.compile(r"^(#{1,6})\s+")
BDD_HEADING_START = re.compile(r"^#{1,6}\s+\[BDD-")
DOMAIN = r"[A-Z]+(?:-[A-Z]+)*"
BDD_ID = re.compile(rf"BDD-({DOMAIN})-([0-9]{{3,}})")
# 資料の種類を表す略号は ID に入れないので、業務領域の語としても受けない。
KIND_CODES = {"BK", "BC", "CDM"}
DOMAIN_LINE = re.compile(rf"^業務領域ID:[ \t]*`({DOMAIN})`[ \t]*$", re.MULTILINE)
# 業務領域をまたぐ資料が、自分の名前を「<資料の種類>ID: `<語>`」で宣言する行。
OWN_NAME_LINE = re.compile(rf"^(?!業務領域ID:)([^\s:`]+)ID:[ \t]*`({DOMAIN})`[ \t]*$", re.MULTILINE)
STEP = re.compile(r"(Given|When|Then|And):\s*\S")
NOTE = re.compile(r"(?:NOTE|Reason):")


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


def declared_names(text):
    """コードブロックとコメントの外にある、業務領域ID のほかの宣言を (資料の種類, 語) で返す。"""
    return domain_lines(text, OWN_NAME_LINE)


def own_names(text, kind):
    """kind の資料が宣言した語。"""
    return {word for declared, word in declared_names(text) if declared == kind}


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
