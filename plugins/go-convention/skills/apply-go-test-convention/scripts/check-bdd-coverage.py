#!/usr/bin/env python3
"""Go のケース表と Markdown の BDD の対応を照合する。

資料の第2・第3レベルの ATX 見出しは [BDD-<業務領域>-<3桁以上の番号>] 見出し
または [BDD-<3桁以上の番号>] 見出しとし、本文は同じ節の gherkin フェンスに置く。
ケースの id、name、description はそれぞれ ID、見出し本文、フェンス内の文字列と照合する。
各 ID は、宣言した資料のケース表かファイル末尾の理由付き列挙にちょうど一度現れる。
`vendor` と `.git` を除き、root 配下の *_test.go を走査する。
--stopped の理由付き一覧にある ID は、どちらにも現れないことを確かめ、別に出力する。

使い方: check-bdd-coverage.py [--stopped <止めた BDD の一覧>] <repository root> <資料.md>...
違反は終了コード 1、入力が無いか読めない場合は 2。資料と一覧のパスは root 基準。
"""

from __future__ import annotations

import re
import sys
from pathlib import Path
from dataclasses import dataclass

sys.dont_write_bytecode = True
from go_test_cases import read_test_files, test_files

BDD_ID = r"BDD-(?:[A-Z]+-)+[0-9]{3,}"
ATX_HEADING_RE = re.compile(r"^ {0,3}(#{1,6})[ \t]+(.*)$")
BDD_HEADING_CANDIDATE_RE = re.compile(r"^\[BDD(?=[^A-Za-z]|[A-Z]+-[0-9]|$)")
BDD_HEADING_RE = re.compile(rf"^\[({BDD_ID})\][ \t]+(\S.*)$")
FENCE_RE = re.compile(r"^( {0,3})(`{3,}|~{3,})(.*)$")
ID_VALUE_RE = re.compile(BDD_ID)
DECL_RE = re.compile(r"^//\s*BDD の資料:\s*(\S.*?)\s*$")
UNOWNED_HEAD_RE = re.compile(r"^//\s*どのテストも担わない BDD:\s*$")
UNOWNED_LINE_RE = re.compile(r"^//\s*(BDD-\S+)(?:\s+(.*))?$")
STOPPED_RE = re.compile(r"^(.+?)[ \t]+(BDD-\S+)(?:[ \t]+(.*))?$")


@dataclass
class Scenario:
    line: int
    title: str
    description: str | None = None


def rel(root: Path, path: Path) -> str:
    return path.resolve().relative_to(root.resolve()).as_posix()


def read_scenarios(path: str, text: str) -> tuple[dict[str, Scenario], list[str]]:
    """トップレベルの ATX 見出しとフェンスを読む。例の中の見出しは数えない。"""
    scenarios: dict[str, Scenario] = {}
    problems = []
    current = None
    fence = None
    in_comment = False
    body: list[str] = []
    for n, line in enumerate(text.split("\n"), start=1):
        marker = FENCE_RE.match(line)
        if fence:
            indent, delimiter, gherkin = fence
            if marker and marker[2].startswith(delimiter) and not marker[3].strip():
                if gherkin and current is not None:
                    if current.description is None:
                        current.description = "\n".join(body)
                    else:
                        problems.append(f"{path}:{n}: BDD に gherkin ブロックが複数ある")
                fence = None
                body.clear()
            elif gherkin:
                remove = min(indent, len(line) - len(line.lstrip(" ")))
                body.append(line[remove:])
            continue
        if in_comment or line.lstrip(" ").startswith("<!--"):
            in_comment = "-->" not in line
            continue
        if marker and (marker[2][0] == "~" or "`" not in marker[3]):
            fence = len(marker[1]), marker[2], marker[3].strip() == "gherkin"
            continue
        heading = ATX_HEADING_RE.match(line)
        if heading is None:
            continue
        current = None
        title = re.sub(r"[ \t]+#+[ \t]*$", "", heading[2]).strip()
        if not BDD_HEADING_CANDIDATE_RE.match(title):
            continue
        match = BDD_HEADING_RE.fullmatch(title)
        if len(heading[1]) not in (2, 3) or not match:
            problems.append(f"{path}:{n}: BDD 見出しの形式が不正")
            continue
        identifier = match[1]
        if identifier in scenarios:
            problems.append(f"{path}:{n}: 見出しの {identifier} が資料の中で重複している")
            continue
        current = Scenario(n, match[2])
        scenarios[identifier] = current
    for identifier, scenario in scenarios.items():
        if not scenario.description:
            problems.append(f"{path}:{scenario.line}: {identifier} の gherkin ブロックが無いか空")
    return scenarios, problems


def unowned(path: str, lines: list[str], comments: dict[int, str]) -> tuple[list[tuple[int, str]], list[str]]:
    heads = [n - 1 for n, comment in comments.items() if UNOWNED_HEAD_RE.match(comment)]
    if not heads:
        return [], []
    problems = []
    if len(heads) > 1:
        problems.append(f"{path}:{heads[1] + 1}: `// どのテストも担わない BDD:` が 2 つ以上ある（1 ファイルに 1 つ）")
    found = []
    for i in range(heads[0] + 1, len(lines)):
        stripped = lines[i].strip()
        if stripped and i + 1 not in comments:
            problems.append(f"{path}:{i + 1}: 列挙の後にコメントでも空行でもない行がある（列挙はファイルの最後に置く）")
            break
        if not stripped:
            continue
        m = UNOWNED_LINE_RE.match(stripped)
        if not m:
            problems.append(f"{path}:{i + 1}: 列挙の行が `// <ID> <理由>` の形でない")
            continue
        if not (m.group(2) or "").strip():
            problems.append(f"{path}:{i + 1}: {m.group(1)} に理由が無い")
        found.append((i + 1, m.group(1)))
    return found, problems


def stopped_entries(path: Path, root: Path, docs: dict[str, dict[str, Scenario]]) -> tuple[dict[tuple[str, str], str], list[str]]:
    entries: dict[tuple[str, str], str] = {}
    problems: list[str] = []
    for n, raw in enumerate(path.read_text(encoding="utf-8").splitlines(), start=1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        where = f"{path.name}:{n}"
        match = STOPPED_RE.fullmatch(line)
        try:
            doc = rel(root, root / match[1]) if match else None
        except ValueError:
            doc = None
        if match is None or doc not in docs:
            problems.append(f"{where}: 止めた BDD の資料が引数の資料に無い（`<資料の path> <BDD-ID> <理由と返し先>` の形）")
            continue
        bdd_id, reason = match[2], match[3] or ""
        if not ID_VALUE_RE.fullmatch(bdd_id) or bdd_id not in docs[doc]:
            problems.append(f"{where}: {bdd_id} は資料 {doc} の見出しに無い")
            continue
        if not reason:
            problems.append(f"{where}: 止めた {bdd_id} に理由が無い")
        if (doc, bdd_id) in entries:
            problems.append(f"{where}: 止めた {bdd_id} が一覧の中で重複している")
        entries[(doc, bdd_id)] = reason
    return entries, problems


def main(argv: list[str]) -> int:
    stopped_arg = None
    if len(argv) > 2 and argv[1] == "--stopped":
        stopped_arg, argv = argv[2], [argv[0]] + argv[3:]
    if len(argv) < 3:
        print("usage: check-bdd-coverage.py [--stopped <止めた BDD の一覧>] <repository root> <資料.md> [<資料.md> ...]", file=sys.stderr)
        return 2
    root = Path(argv[1]).resolve()
    if not root.is_dir():
        print(f"{root}: repository root が無い", file=sys.stderr)
        return 2

    problems: list[str] = []
    docs: dict[str, dict[str, Scenario]] = {}
    for arg in argv[2:]:
        doc = Path(arg) if Path(arg).is_absolute() else root / arg
        if not doc.is_file():
            print(f"{arg}: 資料が無い", file=sys.stderr)
            return 2
        try:
            key = rel(root, doc)
        except ValueError:
            print(f"{arg}: 資料が repository root の外にある", file=sys.stderr)
            return 2
        scenarios, doc_problems = read_scenarios(key, doc.read_text(encoding="utf-8"))
        if not scenarios and not doc_problems:
            print(f"{key}: 第2・第3レベルに BDD の見出しが無い", file=sys.stderr)
            return 2
        problems.extend(doc_problems)
        docs[key] = scenarios

    stopped: dict[tuple[str, str], str] = {}
    if stopped_arg is not None:
        stopped_path = Path(stopped_arg) if Path(stopped_arg).is_absolute() else root / stopped_arg
        if not stopped_path.is_file():
            print(f"{stopped_arg}: 止めた BDD の一覧が無い", file=sys.stderr)
            return 2
        stopped, stopped_problems = stopped_entries(stopped_path, root, docs)
        problems.extend(stopped_problems)

    files = test_files(root)
    if not files:
        print(f"{root}: *_test.go が無い", file=sys.stderr)
        return 2

    try:
        parsed_files = read_test_files(files)
    except ValueError as error:
        print(error, file=sys.stderr)
        return 2

    occurrences: dict[tuple[str, str], list[str]] = {}
    for path, parsed in zip(files, parsed_files, strict=True):
        name = path.relative_to(root).as_posix()
        comments = {int(line): comment for line, comment in parsed["comments"].items()}
        cases = [
            case["fields"]
            for function in parsed["tests"] or []
            for case in function["cases"] or []
            if case["fields"].get("id", {}).get("value", "").startswith("BDD-")
        ]
        listed, form_problems = unowned(name, path.read_text(encoding="utf-8").splitlines(), comments)
        problems.extend(form_problems)
        if not cases and not listed:
            continue
        decls = [(line, m[1]) for line, comment in comments.items() if (m := DECL_RE.match(comment))]
        if len(decls) != 1:
            problems.append(f"{name}: BDD の id か列挙を持つのに、`// BDD の資料:` の宣言が {len(decls)} 個ある（ちょうど 1 つ）")
            continue
        line_no, declared = decls[0]
        try:
            key = None if Path(declared).is_absolute() else rel(root, root / declared)
        except ValueError:
            key = None
        if key not in docs:
            problems.append(f"{name}:{line_no}: 宣言した資料 {declared} が引数の資料に無い")
            continue
        claims = [(f"{name}:{case['id']['line']}（id:）", case["id"]["value"], case) for case in cases]
        claims.extend((f"{name}:{n}（列挙）", bdd_id, None) for n, bdd_id in listed)
        for where, bdd_id, case in claims:
            if not ID_VALUE_RE.fullmatch(bdd_id):
                problems.append(f"{where}: {bdd_id} は BDD-<業務領域>-<3桁以上の番号> または BDD-<3桁以上の番号> の形でない")
                continue
            scenario = docs[key].get(bdd_id)
            if scenario is None:
                problems.append(f"{where}: {bdd_id} は資料 {declared} の見出しに無い")
                continue
            occurrences.setdefault((key, bdd_id), []).append(where)
            if case is not None:
                if case.get("name", {}).get("value") != scenario.title:
                    problems.append(f"{where}: {bdd_id} の name が資料と一致しない")
                description = case.get("description", {})
                if not description.get("raw") or description.get("value") != scenario.description:
                    problems.append(f"{where}: {bdd_id} の description が資料と一致しない")

    counted = 0
    for doc, ids in docs.items():
        for bdd_id in ids:
            places = occurrences.get((doc, bdd_id), [])
            if (doc, bdd_id) in stopped:
                if places:
                    problems.append(f"{doc} の {bdd_id}: 止めた BDD の一覧にあるのに、テストに現れる: {', '.join(places)}")
                continue
            if not places:
                problems.append(f"{doc} の {bdd_id}: どのテストの id: にも、どのテストも担わない BDD の列挙にも無い")
            elif len(places) > 1:
                problems.append(f"{doc} の {bdd_id}: {len(places)} か所に現れる（ちょうど 1 回）: {', '.join(places)}")
            else:
                counted += 1

    for p in problems:
        print(p)
    for (doc, bdd_id), reason in stopped.items():
        print(f"止めた BDD: {doc} の {bdd_id}: {reason}")
    if problems:
        return 1
    print(f"check-bdd-coverage: 資料 {len(docs)} 本の BDD {counted} 件が、それぞれちょうど 1 回現れる。止めた BDD {len(stopped)} 件。違反なし")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
