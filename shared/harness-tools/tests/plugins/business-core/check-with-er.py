#!/usr/bin/env python3
"""表を変えた fixture の ER 図を、変えた後の表から描き直してから、永続化の検査を実行する。

表の一か所だけを変えるテストが、ER 図との食い違いではなく、変えた所の判定で合否を決めるようにする。
ER 図そのものを試す er.md と、引数に無いか読めない資料は描き直さない。引数の資料を書き換えるので、一時ディレクトリの写しにだけ使う。
"""
import re
import sys
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parents[5] / "plugins/business-core/skills/formulate-persistence/scripts"
sys.path.insert(0, str(SCRIPTS))
import immutable_model as checker  # noqa: E402

BLOCK = re.compile(r"```mermaid\nerDiagram\n.*?\n```\n\n?", re.S)


def draw(text: str) -> str:
    text = BLOCK.sub("", text)
    model = checker.read_model("", text, [])
    pending = {name for name, (read, _) in model.references.items() if read == [checker.PENDING]}
    lines = ["erDiagram"]
    lines += [f'    {left} ||--o{{ {right} : "関係"' for left, right in model.relations if not {left, right} & pending]
    for name in model.classification:
        lines.append(f"    {name} {{")
        for column in model.columns.get(name, []):
            keys = ", ".join(sorted(checker.key_set(column["keys"])))
            note = column["comment"].split(checker.ENUM_MARK)[0].rstrip("。") or column["name"]
            note = f"{checker.NULL_COMMENT}。{note}" if column["nullable"] else note
            lines.append(f'        {column["type"].replace(" ", "")} {column["name"]} {keys + " " if keys else ""}"{note}"')
        lines.append("    }")
    for name, (read, _) in model.references.items():
        if name not in pending:
            lines += [f"    {name} {{", *(f'        text {column} "{column}"' for column in read), "    }"]
    block = "```mermaid\n" + "\n".join(lines) + "\n```\n\n"
    head, mark, tail = text.partition("\n## BDD\n")
    return f"{head}\n{block.rstrip()}\n{mark}{tail}" if mark else f"{text.rstrip()}\n\n{block}"


if __name__ == "__main__":
    for path in map(Path, sys.argv[2:]):
        if path.name != "er.md" and path.is_file():
            path.write_text(draw(path.read_text(encoding="utf-8")), encoding="utf-8")
    sys.exit(checker.main())
