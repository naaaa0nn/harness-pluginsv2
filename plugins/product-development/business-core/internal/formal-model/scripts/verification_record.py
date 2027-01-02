"""形式検証の資料と記録が、決められた形で書かれ、モデルと対応しているかを判定する。

渡したディレクトリの下にある *.als と *.qnt、形式検証/ の <名前>の形式検証.md（判断する人に渡す資料）と
検証の記録.md（確かめ直す人のための記録）を探し、次を判定する。
  形式モデルか資料のあるディレクトリに、記録がある。動かした検証があれば、資料も一つある。
記録
  「未検証の範囲」のほかは、どの節も一つの検証である。見出しは場面の名前で、番号を付けない。欄がすべて書かれている。まだ動かしていない検証は、モデルの欄が「まだ検証していない。」で始まり、書いたモデルがあれば続けて挙げる。
  道具に Alloy か Quint があり、その道具のモデルを挙げている。形式検証/ の直下のモデルは、どれかの検証に挙がっている。
  二つの例と、違反とみなすことが挙げる名前と、コマンドが使うファイルと名前が、モデルの中にある。
  条件の表の結果が、決めた五つのどれかで、「見つかった」には、外したモデルと落ちた性質の実在する名前と、起きたことがある。
  どの検証にも「見つかった」か「未確認」が一つはあり、_直す前 のモデルにある step… は、どれも記録に挙がり、件数が表と合う。
  「未検証の範囲」の表に空欄が無い。無ければ「該当なし。<理由>」の一行がある。
資料
  六つの節があり、表に空欄が無い。決まりごとに「変えると」と「検証範囲」がある。
  「検証範囲」は、記録の検証の見出しへリンクし、記録のどの検証も、どこかからリンクされている。
  記録へのリンクがあり、モデルのファイル名と、検証の番号が、読む文に無い。
  「確かめない根拠」が「省いた」で始まる行に、引き受けた人と日と理由、残る損がある。検証の節が無くてもよいのは、表のどの行も、省いた行か「順序でも組み合わせでも変わらない：<理由>」のときである。
使い方: python3 -I verification_record.py check <資料のディレクトリ>
検証すべき決まりや失敗を漏れなく挙げたかは、記録と照合する。
使う側が、判断する人が読む部分を記録の初めに置くと定めるときは、資料を探さず、その部分を使う側の検査で判定する。
根拠が妥当か、範囲が十分か、モデルが正しいかは判定しない。
違反があれば終了コード 1、ディレクトリか資料を読めなければ 2。
"""

import argparse
import re
import sys
from pathlib import Path
from urllib.parse import unquote, urlsplit

SUFFIX, RECORD, DIRECTORY = "の形式検証.md", "検証の記録.md", "形式検証"
TOOLS = {"Alloy": ".als", "Quint": ".qnt"}
RULE, VIOLATION, TOOL, MODELS = "確かめる決まり", "違反とみなすこと", "道具と、選んだ理由", "モデル"
NORMAL, REACHED = "正常に終わった例", "違反が起こりうる場面に届いた例"
PLANNED_FIELDS = (RULE, "検証する根拠", VIOLATION, TOOL, "試す範囲", MODELS)
RUN_FIELDS = (NORMAL, REACHED, "資料の例と同じ答えか", "前提に置いたこと", "省いたこと")
PENDING = "まだ検証していない。"
CONDITIONS = ["条件", "外したモデル", "落ちた性質", "外すと起きたこと", "結果"]
FOUND, PREVENTED, UNKNOWN = "見つかった", "ほかの条件か前提が防ぐ", "未確認"
USELESS, SAME = "どの外し方でも結果が変わらない", "起こりうることが同じ"
RESULTS = (FOUND, PREVENTED, UNKNOWN, USELESS, SAME)
UNCHECKED = "未検証の範囲"
UNCHECKED_RULE = "対象の決まり"
UNCHECKED_COLUMNS = ["確かめていないこと", UNCHECKED_RULE, "確かめない根拠", "分からないまま残ること"]
DECISIONS, RULES, RISKS = "未決事項", "決まりと理由", "残存リスク"
BEFOREHAND, OUTSIDE = "事前の確認事項", "対象外"
TABLES = {
    RISKS: ["だれに何が起きるか", "もう決まっている扱い", "何で気づくか"],
    BEFOREHAND: ["前提にしたこと", "何を見れば確かめられるか", "だれが、いつ確かめるか", "成り立たないと起きること"],
}
RULE_FIELDS = ("変えると", "検証範囲")
NUMBERED = re.compile(r"検証\s*[0-9]+(?:\s.*)?")
FIELD = re.compile(r"(?:-\s+)?\*\*(.+?)\*\*：\s*(.*)")
COUNTS = re.compile(rf"\*\*条件\*\*：([0-9]+)件。{FOUND}([0-9]+)件、{PREVENTED}([0-9]+)件、{UNKNOWN}([0-9]+)件(?:、{USELESS}([0-9]+)件、{SAME}([0-9]+)件)?。")
OMITTED = re.compile(r"省いた：[^\s、。：][^。：]*?が、?[0-9]{4}年[0-9]{1,2}月[0-9]{1,2}日に引き受けた。\s*\S.*")
EXCLUDED = re.compile(r"順序でも組み合わせでも変わらない：\s*[^\s。].*")
NONE = re.compile(r"該当なし。\s*(\S.*)")
NAME = re.compile(r"`([^`]+)`")
MODEL = re.compile(r"[^\s`\"'/]+\.(?:als|qnt)")
STEP = re.compile(r"^\s*action (step\w+)\b(?!\s*\()", re.MULTILINE)
COMMENT = re.compile(r"<!--.*?(?:-->|\Z)", re.DOTALL)
CODE = re.compile(r"^```[^\n]*\n(.*?)^```", re.DOTALL | re.MULTILINE)
HEADING = re.compile(r"^(#{1,6})\s+(\S.*?)\s*$")
# 空欄、横線だけ、だれも決めていないこと、テンプレートの <…> を残したもの。
BLANK = re.compile(r"[-‐–—―ー－\s]*|決まっていない。?|.*<[^<>`]*[^\x00-\x7f][^<>`]*>.*", re.DOTALL)
LINK = re.compile(r"(?<!!)\[([^\]]+)\]\(([^)\s]+)\)")


def prose(path):
    """コメントとコードブロックの外の行を (行番号, 行) で返す。"""
    text = COMMENT.sub(lambda match: "\n" * match[0].count("\n"), path.read_text(encoding="utf-8"))
    found, inside = [], False
    for number, line in enumerate(text.splitlines()):
        if line.strip().startswith("```"):
            inside = not inside
        elif not inside:
            found.append((number, line))
    return found


def parts(lines, level):
    """見出しの階層ごとに (行番号, 見出し, 中の行) を返す。"""
    found = []
    for number, line in lines:
        heading = HEADING.match(line)
        if heading and len(heading[1]) == level:
            found.append((number + 1, heading[2], []))
        elif heading and len(heading[1]) < level:
            found.append((number + 1, None, []))
        elif found:
            found[-1][2].append((number, line))
    return [part for part in found if part[1] is not None]


def fields(lines):
    """欄の名前から、次の欄か表までの文章を返す。"""
    found, current = {}, None
    for _, line in lines:
        if match := FIELD.match(line.strip()):
            current = match[1]
            found[current] = match[2]
        elif line.lstrip().startswith("|"):
            current = None
        elif current is not None and line.strip():
            found[current] += "\n" + line.strip()
    return found


def tables(lines):
    """表を、(行番号, 欄の一覧) の並びとして返す。区切りの行は含めない。"""
    found, inside = [], False
    for number, line in lines:
        if not line.lstrip().startswith("|"):
            inside = False
            continue
        row = [cell.strip() for cell in re.split(r"(?<!\\)\|", line.strip().removeprefix("|").removesuffix("|"))]
        if not inside:
            found.append([])
            inside = True
        if not all(re.fullmatch(r":?-+:?", cell) for cell in row):
            found[-1].append((number + 1, row))
    return found


def targets(path, text):
    """文章のリンクが指す (資料, アンカー) を返す。"""
    for _, link in LINK.findall(text):
        target = urlsplit(link)
        if not target.scheme and target.path:
            yield (path.parent / unquote(target.path)).resolve(), unquote(target.fragment)


def anchor(title):
    """見出しを指すアンカー。"""
    return re.sub(r"[^\w\- ]", "", title.lower().replace("\u3000", "")).replace(" ", "-")


def cited_verifications(path, record, text):
    """文章のリンクが指す、記録の検証のアンカーを返す。"""
    return {fragment for target, fragment in targets(path, text) if target == record.resolve() and fragment and fragment != UNCHECKED}


def field_problems(path, number, title, found, names):
    for name in names:
        if name not in found:
            yield f"{path}:{number}: 「{title}」に「{name}」の欄が無い"
        elif BLANK.fullmatch(found[name]):
            yield f"{path}:{number}: 「{title}」の「{name}」が書かれていない"


def table_problems(path, number, title, lines, columns):
    """見出しの合う表が一つあり、空欄が無いか。無ければ「該当なし。<理由>」の一行があるか。"""
    found = tables(lines)
    if not found:
        if not any((match := NONE.fullmatch(line.strip())) and not BLANK.fullmatch(match[1]) for _, line in lines):
            yield f"{path}:{number}: 「{title}」に、表も「該当なし。<理由>」の一行も無い"
        return
    if len(found) > 1 or found[0][0][1] != columns or len(found[0]) == 1:
        yield f"{path}:{number}: 「{title}」に、「{'｜'.join(columns)}」の表が一つだけあり、行があるようにする"
        return
    for line, row in found[0][1:]:
        if len(row) != len(columns):
            yield f"{path}:{line}: 「{title}」の表の欄の数が違う"
        for column, cell in zip(columns, row):
            if BLANK.fullmatch(cell):
                yield f"{path}:{line}: 「{title}」の表の「{column}」が書かれていない"


def names_in(text):
    return [name for name in NAME.findall(text) if not MODEL.fullmatch(name)]


def missing(names, code):
    return [name for name in names if not re.search(rf"(?<!\w){re.escape(name)}(?!\w)", code)]


def condition_problems(path, number, title, lines, code):
    """外した条件ごとに、結果と、その証拠があるか。"""
    found = [table for table in tables(lines) if table[0][1] == CONDITIONS]
    if len(found) != 1 or len(found[0]) == 1:
        yield f"{path}:{number}: 「{title}」に、外した条件の表が一つだけあり、行があるようにする"
        return
    for line, row in found[0][1:]:
        if len(row) != len(CONDITIONS):
            yield f"{path}:{line}: 条件の表の欄の数が違う"
            continue
        condition, model, broken, event, result = row
        kind, _, reason = result.partition("：")
        if BLANK.fullmatch(condition):
            yield f"{path}:{line}: 外した条件が書かれていない"
        if kind not in RESULTS or (kind == FOUND) != (not reason) or kind != FOUND and BLANK.fullmatch(reason):
            yield f"{path}:{line}: 結果が「{FOUND}」「{PREVENTED}：<何が>」「{UNKNOWN}：<理由>」「{USELESS}：<残すかを決める人か、残す理由>」「{SAME}：<理由>」のどれでもない: {result}"
        needed = {FOUND: [("外したモデル", model), ("落ちた性質", broken)], **dict.fromkeys((PREVENTED, USELESS, SAME), [("外したモデル", model)])}.get(kind, [])
        for column, cell in needed:
            if not NAME.findall(cell):
                yield f"{path}:{line}: 「{kind}」の条件に、{column}の名前が無い"
        if kind == FOUND and BLANK.fullmatch(event):
            yield f"{path}:{line}: 「{FOUND}」の条件に、外すと起きたことが無い"
        for name in missing(names_in(model + broken), code):
            yield f"{path}:{line}: 条件の表が挙げる名前が、モデルに無い: {name}"
    if not any(row[-1].partition("：")[0] in (FOUND, UNKNOWN) for _, row in found[0][1:]):
        yield f"{path}:{number}: 「{title}」に、「{FOUND}」の条件も「{UNKNOWN}」の条件も無い（違反が一件も出なければ、検査が違反を見つけるかは「{UNKNOWN}：<理由>」と書く）"


def command_problems(path, number, title, commands, models):
    if not commands.strip():
        yield f"{path}:{number}: 「{title}」に、もう一度動かすコマンドが無い"
    for command in commands.splitlines():
        files = MODEL.findall(command)
        for name in files:
            if name not in models:
                yield f"{path}:{number}: 「{title}」のコマンドが使うモデルが無い: {name}"
        code = "\n".join(models[name].read_text(encoding="utf-8") for name in files if name in models)
        words = re.sub(r"\"[^\"]*\"", " ", command).replace("=", " ").split()
        named, option = [], None
        for word in words:
            if word.startswith("--"):
                option = word
            elif option in ("--invariants", "--invariant", "--step", "--init", "--temporal"):
                named += word.split(",")
        for name in missing([name for name in named if re.fullmatch(r"\w+", name)], code) if code else []:
            yield f"{path}:{number}: 「{title}」のコマンドが挙げる名前が、モデルに無い: {name}"


def verifications(path, front=()):
    """記録の検証を (行番号, 見出し, 欄, 行, コマンド) で返す。front は、検証でない初めの節の見出し。"""
    raw = path.read_text(encoding="utf-8").splitlines()
    sections = [(number, title, inner) for number, title, inner in parts(prose(path), 2)]
    starts = [number for number, _, _ in sections] + [len(raw) + 1]
    for index, (number, title, inner) in enumerate(sections):
        if title != UNCHECKED and title not in front:
            text = "\n".join(raw[number:starts[index + 1] - 1]) + "\n"
            yield number, title, fields(inner), inner, "".join(CODE.findall(text))


def pending(found):
    return found.get(MODELS, "").startswith(PENDING)


def unchecked_rows(path):
    """「未検証の範囲」の表の行を (行番号, 行) で返す。"""
    for _, title, inner in parts(prose(path), 2):
        if title == UNCHECKED:
            for table in tables(inner):
                for number, row in table[1:]:
                    if len(row) == len(UNCHECKED_COLUMNS):
                        yield number, row


def record_problems(path, unlisted, front):
    models = {model.name: model for model in path.parent.rglob("*") if model.suffix in TOOLS.values()}
    direct = {model.name for model in path.parent.iterdir() if model.suffix in TOOLS.values()}
    subjects, used, results = [], set(), []
    items = list(verifications(path, front))
    unchecked = list(unchecked_rows(path))
    omitted = [(number, row) for number, row in unchecked if row[2].startswith("省いた")]
    for number, row in omitted:
        if not OMITTED.fullmatch(row[2]):
            yield f"{path}:{number}: 省いた根拠が「省いた：<だれ>が<年月日>に引き受けた。<理由>」でない: {row[2]}"
        if re.fullmatch(r"(?:無い|該当なし)。?", row[3]):
            yield f"{path}:{number}: 省いたのに、引き受けた損が書かれていない"
    unexplained = [row[2] for _, row in unchecked if not (row[2].startswith("省いた") or EXCLUDED.fullmatch(row[2]))]
    if not items and (not unchecked or unexplained):
        yield f"{path}:1: 検証の節が無い（どの候補も検証しないなら、根拠を「順序でも組み合わせでも変わらない：<理由>」か「省いた：…」と書く）"
    for number, title, found, inner, commands in items:
        if BLANK.fullmatch(title) or NUMBERED.fullmatch(title):
            yield f"{path}:{number}: 検証の見出しが、場面の名前でない: {title}"
        yield from field_problems(path, number, title, found, PLANNED_FIELDS if pending(found) else PLANNED_FIELDS + RUN_FIELDS)
        subjects.append(found.get(RULE, ""))
        suffixes = {suffix for tool, suffix in TOOLS.items() if tool in found.get(TOOL, "")}
        if TOOL in found and not suffixes:
            yield f"{path}:{number}: 「{title}」の道具が Alloy でも Quint でもない"
        named = {name for name in NAME.findall(found.get(MODELS, "")) if MODEL.fullmatch(name)}
        used |= named
        for name in sorted(named - models.keys()):
            yield f"{path}:{number}: 「{title}」が挙げるモデルが無い: {name}"
        if pending(found):
            continue
        if MODELS in found and not named:
            yield f"{path}:{number}: 「{title}」に、モデルのファイル名が無い（まだなら「{PENDING}」と書く）"
        if suffixes and {Path(name).suffix for name in named} - suffixes:
            yield f"{path}:{number}: 「{title}」が、選んだ道具でないモデルを挙げている"
        code = "\n".join(models[name].read_text(encoding="utf-8") for name in sorted(named & models.keys()))
        for name in (VIOLATION, NORMAL, REACHED):
            cited = names_in(found.get(name, ""))
            if not cited and name in found and not BLANK.fullmatch(found[name]):
                yield f"{path}:{number}: 「{title}」の「{name}」に、実行例か性質の名前が無い"
            for item in missing(cited, code):
                yield f"{path}:{number}: 「{title}」の「{name}」が挙げる名前が、モデルに無い: {item}"
        yield from command_problems(path, number, title, commands, models)
        yield from condition_problems(path, number, title, inner, code)
        results += [row[-1].partition("：")[0] for table in tables(inner) if table[0][1] == CONDITIONS for _, row in table[1:]]
    for name in sorted(direct - used):
        yield f"{path}:1: どの検証にも挙がっていないモデルがある: {name}"
    text = path.read_text(encoding="utf-8")
    for name in sorted(used & models.keys()):
        if models[name].stem.endswith("_直す前"):
            for step in missing(STEP.findall(models[name].read_text(encoding="utf-8")), text):
                yield f"{path}:1: {name} の {step} が、記録に無い"
    if results:
        counted = [len(results)] + [results.count(kind) for kind in RESULTS]
        written = COUNTS.search(text)
        if not written or [int(value or 0) for value in written.groups()] != counted:
            yield f"{path}:1: 「**条件**：」の件数が、表の {counted[0]}件（{FOUND}{counted[1]}、{PREVENTED}{counted[2]}、{UNKNOWN}{counted[3]}、{USELESS}{counted[4]}、{SAME}{counted[5]}）と合わない"
    section = next(((number, inner) for number, title, inner in parts(prose(path), 2) if title == UNCHECKED), None)
    if section is None:
        yield f"{path}:1: 「{UNCHECKED}」の節が無い"
    else:
        yield from table_problems(path, section[0], UNCHECKED, section[1], UNCHECKED_COLUMNS)
        subjects += [row[1] for table in tables(section[1]) for _, row in table[1:] if len(row) > 1]
    if unlisted is not None:
        for source, name in unlisted(path, subjects):
            yield f"{path}:1: 検証するとも、しないとも書かれていないものがある: {source.name} の「{name}」"


def items_problems(path, number, name, inner):
    """箇条書きがあるか。無ければ「該当なし。<理由>」の一行があるか。"""
    items = [line for _, line in inner if re.match(r"(?:[0-9]+\.|-)\s", line)]
    reason = any((match := NONE.fullmatch(line.strip())) and not BLANK.fullmatch(match[1]) for _, line in inner)
    if any(BLANK.fullmatch(line) for line in items) or not items and not reason:
        yield f"{path}:{number}: 「{name}」が書かれていない"


def document_problems(path, record):
    lines = prose(path)
    text = "\n".join(line for _, line in lines)
    chapters = {title: (number, inner) for number, title, inner in parts(lines, 2)}
    for name in (DECISIONS, RULES, RISKS, BEFOREHAND, OUTSIDE):
        if name not in chapters:
            yield f"{path}:1: 「{name}」の節が無い"
    opening = [line for _, line in lines[1:next((i for i, (_, line) in enumerate(lines) if line.startswith("## ")), len(lines))] if line.strip()]
    if not opening or any(BLANK.fullmatch(line) for line in opening):
        yield f"{path}:1: 何を調べたかと結論が書かれていない"
    for name in (DECISIONS, OUTSIDE):
        if name in chapters:
            yield from items_problems(path, chapters[name][0], name, chapters[name][1])
    number, inner = chapters.get(RULES, (1, []))
    rules = parts(inner, 3)
    if RULES in chapters and not rules:
        yield f"{path}:{number}: 「{RULES}」に、決まりの節が無い"
    for number, title, body in rules:
        if BLANK.fullmatch(title):
            yield f"{path}:{number}: 決まりの見出しが書かれていない"
        yield from field_problems(path, number, title, fields(body), RULE_FIELDS)
        if not cited_verifications(path, record, fields(body).get(RULE_FIELDS[1], "")):
            yield f"{path}:{number}: 「{title}」の「{RULE_FIELDS[1]}」に、記録の検証の見出しへのリンクが無い"
    for name, columns in TABLES.items():
        if name in chapters:
            yield from table_problems(path, chapters[name][0], name, chapters[name][1], columns)
    cited = cited_verifications(path, record, text)
    known = {anchor(title): title for _, title, _, _, _ in verifications(record)}
    for name in sorted(known.keys() - cited):
        yield f"{path}:1: 資料のどこからもリンクされていない検証が、記録にある: {known[name]}"
    for name in sorted(cited - known.keys()):
        yield f"{path}:1: 資料がリンクする検証が、記録に無い: {name}"
    for name in sorted(set(re.findall(r"検証\s*[0-9]+(?![0-9])", LINK.sub(lambda link: link[1], text)))):
        yield f"{path}:1: 判断する人に渡す資料の読む文に、検証の番号がある: {name}"
    if (record.resolve(), "") not in set(targets(path, text)):
        yield f"{path}:1: {RECORD} へのリンクが無い"
    for name in sorted(set(MODEL.findall(LINK.sub("", text)))):
        yield f"{path}:1: 判断する人に渡す資料に、モデルのファイル名がある: {name}"


def place(model):
    """モデルを分割してディレクトリに置いたときも、形式検証/ を置き場とする。"""
    return next((parent for parent in model.parents if parent.name == DIRECTORY), model.parent)


def problems(root, unlisted, front, check_front):
    documents = [] if check_front else sorted(path for path in root.rglob(f"*{SUFFIX}") if path.parent.name == DIRECTORY)
    records = sorted(path for path in root.rglob(RECORD) if path.parent.name == DIRECTORY)
    models = sorted(path for path in root.rglob("*") if path.suffix in TOOLS.values() and path.is_file())
    if not documents and not models and not records:
        yield f"{root}: 形式モデルも、形式検証の資料も無い"
    places = [path.parent for path in documents]
    recorded = {path.parent for path in records}
    for directory in sorted(({place(model) for model in models} | set(places)) - recorded):
        yield f"{directory}: 形式モデルか資料があるのに、{DIRECTORY}/{RECORD} が無い"
    for directory in sorted({item for item in places if places.count(item) > 1}):
        yield f"{directory}: 「<名前>{SUFFIX}」が二つ以上ある"
    for path in records:
        yield from record_problems(path, unlisted, front)
        if check_front:
            yield from check_front(path)
        elif path.parent not in places and any(not pending(found) for _, _, found, _, _ in verifications(path)):
            yield f"{path.parent}: 動かした検証があるのに、{DIRECTORY}/<名前>{SUFFIX} が無い"
    for path in documents:
        if path.parent in recorded:
            yield from document_problems(path, path.parent / RECORD)


def main(description, unlisted=None, front=(), check_front=None):
    """unlisted(記録, 確かめる決まりと対象の決まりの欄の一覧) は、どちらの欄にも挙がっていない (資料, 名前) を返す。

    判断する人が読む部分を記録の初めに置くときは、その節の見出しを front に、その検査を check_front(記録) に渡す。
    """
    parser = argparse.ArgumentParser(description=description, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("command", choices=["check"])
    parser.add_argument("directory", type=Path)
    args = parser.parse_args()
    root = args.directory.resolve()
    if not root.is_dir():
        print(f"{root}: ディレクトリが無い", file=sys.stderr)
        return 2
    try:
        found = list(problems(root, unlisted, front, check_front))
    except (OSError, UnicodeError) as error:
        print(f"{root}: 資料を読めない: {error}", file=sys.stderr)
        return 2
    for problem in found:
        print(problem, file=sys.stderr)
    return 1 if found else 0


if __name__ == "__main__":
    raise SystemExit(main(__doc__))
