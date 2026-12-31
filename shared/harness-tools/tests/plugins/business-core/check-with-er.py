#!/usr/bin/env python3
"""表を変えた fixture の ER 図の属性を、変えた後の表から描き直してから、永続化の検査を実行する。

表の一か所だけを変えるテストが、ER 図との食い違いではなく、変えた所の判定で合否を決めるようにする。
関係は ER 図だけが持つので、元の図のものを残す。ER 図そのものを試す er.md と、引数に無いか読めない資料は描き直さない。引数の資料を書き換えるので、一時ディレクトリのコピーにだけ使う。
"""
import re
import sys
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parents[5] / "plugins/product-development/business-core/skills/formulate-persistence/scripts"
sys.path.insert(0, str(SCRIPTS))
import immutable_model as checker  # noqa: E402

BLOCK = re.compile(r"```mermaid\nerDiagram\n.*?\n```\n\n?", re.S)


def draw(text: str) -> str:
    entities, relations, _ = checker.read_er("", checker.split_fences(text.splitlines())[1], []) or ({}, [], set())
    text = BLOCK.sub("", text)
    model = checker.read_model("", text, [])
    lines = ["erDiagram"]
    lines += [f'    {left} ||--o{{ {right} : "関係"' for left, right in relations]
    for name in model.classification:
        lines.append(f'    {name}["{name}（{model.classification[name]["種類"]}）"] {{')
        for column in model.columns.get(name, []):
            keys = ", ".join(sorted(checker.key_set(column["keys"])))
            note = column["comment"].split(checker.ENUM_MARK)[0].rstrip("。") or column["name"]
            note = (checker.NULL_COMMENT if column["nullable"] else checker.NOT_NULL_COMMENT) + note
            if column["listing"]:
                note += "。" + "|".join(column["listing"])
            lines.append(f'        {column["type"].replace(" ", "_")} {column["name"]} {keys + " " if keys else ""}"{note}"')
        lines.append("    }")
    for name, (read, _) in model.references.items():
        if name in {end for pair in relations for end in pair} and read != [checker.PENDING]:
            keys = {column: ", ".join(sorted(marks)) for column, _, marks, _ in entities.get(name, [])}
            lines += [f"    {name} {{", *(f'        text {column} {keys.get(column, "")} "{checker.NOT_NULL_COMMENT}{column}"' for column in read), "    }"]
    block = "```mermaid\n" + "\n".join(lines) + "\n```\n\n"
    head, mark, tail = text.partition("\n## BDD\n")
    return f"{head}\n{block.rstrip()}\n{mark}{tail}" if mark else f"{text.rstrip()}\n\n{block}"


if __name__ == "__main__":
    for path in map(Path, sys.argv[2:]):
        if path.name != "er.md" and path.is_file():
            path.write_text(draw(path.read_text(encoding="utf-8")), encoding="utf-8")
    sys.exit(checker.main())
