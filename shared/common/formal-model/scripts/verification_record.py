"""形式検証の資料が、決められた形で書かれ、モデルと対応しているかを判定する。

渡したディレクトリの下にある *.als と *.qnt、形式検証/<名前>の形式検証.md を探し、次を判定する。
  形式モデルのあるディレクトリに、形式検証の資料が一つある。
  「検証すること」に、1 から続く「検証N　…か？」の節があり、八つの欄がすべて書かれている。
  使った道具に Alloy か Quint があり、検証した結果が、その道具のモデルのファイルを挙げている。
  「モデル自体の検証」に四つの項目があり、そのうち三つが挙げる実行例や性質の名前が、結果に挙げたモデルの中にある。
  結果がまだ無い節は「まだ検証していない。」と書かれている。形式検証/ の直下のモデルは、どれかの節の結果に挙がっている。
  「検証しないと決めたこと」の各節に、三つの欄がすべて書かれている。無ければ「該当なし。<理由>」の一行がある。
どの決まりや失敗を漏れなく挙げるかは、main に unlisted を渡す側が決める。
根拠が妥当か、範囲が十分か、モデルが正しいかは判定しない。
違反があれば終了コード 1、ディレクトリか資料を読めなければ 2。
"""

import argparse
import re
import sys
from pathlib import Path
from urllib.parse import unquote, urlsplit

SUFFIX, DIRECTORY = "の形式検証.md", "形式検証"
TOOLS = {"Alloy": ".als", "Quint": ".qnt"}
INCLUDED, EXCLUDED = "検証すること", "検証しないと決めたこと"
RULE, TOOL, RESULT, TRUST = "確かめる決まり", "使った道具と、選んだ理由", "検証した結果", "モデル自体の検証"
INCLUDED_FIELDS = (RULE, "検証する根拠", "違反とみなすこと", "試す操作", "試す範囲", TOOL, RESULT, TRUST)
EVIDENCE = ("正常な操作が成功する", "違反が起こりうる場面に達する", "決まりを外すと違反が見つかる")
PREMISE = "前提に置いたこと"
EXCLUDED_RULE = "対象の決まり"
EXCLUDED_FIELDS = (EXCLUDED_RULE, "検証しない根拠", "分からないまま残ること")
PENDING = "まだ検証していない。"
QUESTION = re.compile(r"検証([1-9][0-9]*)\u3000(\S.*か？)")
FIELD = re.compile(r"\*\*(.+?)\*\*：\s*(.*)")
NONE = re.compile(r"該当なし。\s*(\S.*)")
ITEM = re.compile(r"-\s+(.+?)：\s*(.*)")
NAME = re.compile(r"`([^`]+)`")
MODEL = re.compile(r"`([^`]+\.(?:als|qnt))`")
COMMENT = re.compile(r"<!--.*?(?:-->|\Z)", re.DOTALL)
HEADING = re.compile(r"^(#{1,6})\s+(\S.*?)\s*$")
# 空欄、横線だけ、テンプレートの <…> を残したもの。
BLANK = re.compile(r"[-‐–—―ー－\s]*|.*<[^<>`]*[^\x00-\x7f][^<>`]*>.*", re.DOTALL)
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
    """欄の名前から、次の欄までの文章を返す。"""
    found, current = {}, None
    for _, line in lines:
        if match := FIELD.match(line.strip()):
            current = match[1]
            found[current] = match[2]
        elif current is not None and line.strip():
            found[current] += "\n" + line.strip()
    return found


def targets(path, text):
    """文章のリンクが指す (資料, アンカー) を返す。"""
    for _, link in LINK.findall(text):
        target = urlsplit(link)
        if not target.scheme and target.path:
            yield (path.parent / unquote(target.path)).resolve(), unquote(target.fragment)


def field_problems(path, number, title, found, names):
    for name in names:
        if name not in found:
            yield f"{path}:{number}: 「{title}」に「{name}」の欄が無い"
        elif BLANK.fullmatch(found[name]):
            yield f"{path}:{number}: 「{title}」の「{name}」が書かれていない"


def trust_problems(path, number, title, text, models):
    """空の検証でないことの根拠が、実際にモデルの中にあるかを判定する。"""
    items = {match[1]: match[2] for line in text.splitlines() if (match := ITEM.fullmatch(line.strip()))}
    code = "\n".join(model.read_text(encoding="utf-8") for model in models)
    for name in (*EVIDENCE, PREMISE):
        if BLANK.fullmatch(items.get(name, "")):
            yield f"{path}:{number}: 「{title}」の「{TRUST}」に「{name}」が書かれていない"
        elif name in EVIDENCE:
            cited = [item for item in NAME.findall(items[name]) if not MODEL.fullmatch(f"`{item}`")]
            if not cited:
                yield f"{path}:{number}: 「{title}」の「{name}」に、実行例か性質の名前が無い"
            for item in cited:
                if not re.search(rf"(?<!\w){re.escape(item)}(?!\w)", code):
                    yield f"{path}:{number}: 「{title}」の「{name}」が挙げる名前が、結果のモデルに無い: {item}"


def document_problems(path, unlisted):
    chapters = {title: (number, inner) for number, title, inner in parts(prose(path), 2)}
    subjects, used = [], set()
    models = {model.name: model for model in path.parent.rglob("*") if model.suffix in TOOLS.values()}
    direct = {model.name for model in path.parent.iterdir() if model.suffix in TOOLS.values()}
    for name in (INCLUDED, EXCLUDED):
        if name not in chapters:
            yield f"{path}:1: 「{name}」の節が無い"
    number, inner = chapters.get(INCLUDED, (1, []))
    questions = parts(inner, 3)
    if INCLUDED in chapters and not questions:
        yield f"{path}:{number}: 「{INCLUDED}」に、検証の節が無い"
    for expected, (number, title, body) in enumerate(questions, 1):
        match = QUESTION.fullmatch(title)
        if not match or BLANK.fullmatch(match[2]):
            yield f"{path}:{number}: 見出しが「検証N　…か？」の問いでない: {title}"
        elif int(match[1]) != expected:
            yield f"{path}:{number}: 検証の番号が 1 からの連番でない: {title}"
        found = fields(body)
        yield from field_problems(path, number, title, found, INCLUDED_FIELDS)
        subjects.append(found.get(RULE, ""))
        suffixes = {suffix for tool, suffix in TOOLS.items() if tool in found.get(TOOL, "")}
        if TOOL in found and not suffixes:
            yield f"{path}:{number}: 「{title}」の道具が Alloy でも Quint でもない"
        named = set(MODEL.findall(found.get(RESULT, "")))
        used |= named
        for model in sorted(named - models.keys()):
            yield f"{path}:{number}: 「{title}」の結果が挙げるモデルが無い: {model}"
        if RESULT in found and not named and found[RESULT].strip() != PENDING:
            yield f"{path}:{number}: 「{title}」の結果に、モデルのファイル名が無い（まだなら「{PENDING}」と書く）"
        if named and suffixes and {Path(model).suffix for model in named} - suffixes:
            yield f"{path}:{number}: 「{title}」の結果が、選んだ道具でないモデルを挙げている"
        if named and TRUST in found:
            yield from trust_problems(path, number, title, found[TRUST], [models[name] for name in sorted(named & models.keys())])
    for model in sorted(direct - used):
        yield f"{path}:1: どの検証の結果にも挙がっていないモデルがある: {model}"
    number, inner = chapters.get(EXCLUDED, (1, []))
    skipped = parts(inner, 3)
    if EXCLUDED in chapters and not skipped:
        if not any((match := NONE.fullmatch(line.strip())) and not BLANK.fullmatch(match[1]) for _, line in inner):
            yield f"{path}:{number}: 「{EXCLUDED}」に、節も「該当なし。<理由>」の一行も無い"
    for number, title, body in skipped:
        if BLANK.fullmatch(title):
            yield f"{path}:{number}: 検証しない事柄の見出しが書かれていない"
        found = fields(body)
        yield from field_problems(path, number, title, found, EXCLUDED_FIELDS)
        subjects.append(found.get(EXCLUDED_RULE, ""))
    for source, name in unlisted(path, subjects):
        yield f"{path}:1: 検証するとも、しないとも書かれていないものがある: {source.name} の「{name}」"


def place(model):
    """モデルを分割してディレクトリに置いたときも、形式検証/ を置き場とする。"""
    return next((parent for parent in model.parents if parent.name == DIRECTORY), model.parent)


def problems(root, unlisted):
    documents = sorted(path for path in root.rglob(f"*{SUFFIX}") if path.parent.name == DIRECTORY)
    models = sorted(path for path in root.rglob("*") if path.suffix in TOOLS.values() and path.is_file())
    if not documents and not models:
        yield f"{root}: 形式モデルも、形式検証の資料も無い"
    places = [path.parent for path in documents]
    for directory in sorted({place(model) for model in models} - set(places)):
        yield f"{directory}: 形式モデルがあるのに、{DIRECTORY}/<名前>{SUFFIX} が無い"
    for directory in sorted({item for item in places if places.count(item) > 1}):
        yield f"{directory}: 形式検証の資料が二つ以上ある"
    for path in documents:
        yield from document_problems(path, unlisted)


def main(description, unlisted):
    """unlisted(資料, 確かめる決まりと対象の決まりの欄の一覧) は、どちらの欄にも挙がっていない (資料, 名前) を返す。"""
    parser = argparse.ArgumentParser(description=description, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("command", choices=["check"])
    parser.add_argument("directory", type=Path)
    args = parser.parse_args()
    root = args.directory.resolve()
    if not root.is_dir():
        print(f"{root}: ディレクトリが無い", file=sys.stderr)
        return 2
    try:
        found = list(problems(root, unlisted))
    except (OSError, UnicodeError) as error:
        print(f"{root}: 資料を読めない: {error}", file=sys.stderr)
        return 2
    for problem in found:
        print(problem, file=sys.stderr)
    return 1 if found else 0
