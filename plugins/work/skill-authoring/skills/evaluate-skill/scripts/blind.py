"""blind.py <答えの置き場> <採点者に渡す場所> <対応表>

答えの置き場の直下にあるもの（一件が一つのファイルかディレクトリ）を、
順番を混ぜて R01、R02、… に付け替えて写し、元の名前との対応表を JSON で書く。
"""

import json
import random
import shutil
import sys
from pathlib import Path


def blind(source: Path, target: Path, mapping: Path) -> dict[str, str]:
    answers = sorted(p for p in source.iterdir() if not p.name.startswith("."))
    if not answers:
        raise SystemExit(f"答えがありません: {source}")
    if target.exists() or mapping.exists():
        raise SystemExit("採点者に渡す場所か対応表が既にあります。前の採点と混ざるので、新しい場所を指定してください。")
    outside = target.resolve()
    if mapping.resolve().is_relative_to(outside) or mapping.resolve().is_relative_to(source.resolve()):
        raise SystemExit("対応表は、答えの置き場と採点者に渡す場所の外に置いてください。")
    if outside.is_relative_to(source.resolve()):
        raise SystemExit("採点者に渡す場所は、答えの置き場の外に置いてください。")
    random.SystemRandom().shuffle(answers)
    target.mkdir(parents=True)
    names = {}
    for number, answer in enumerate(answers, 1):
        label = f"R{number:02d}"
        if answer.is_dir():
            shutil.copytree(answer, target / label, copy_function=shutil.copyfile)
        else:
            shutil.copyfile(answer, target / (label + answer.suffix))
        names[label] = answer.name
    mapping.parent.mkdir(parents=True, exist_ok=True)
    mapping.write_text(json.dumps(names, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    return names


if __name__ == "__main__":
    if len(sys.argv) != 4:
        raise SystemExit(__doc__)
    print(f"{len(blind(*map(Path, sys.argv[1:])))} 件を付け替えました")
