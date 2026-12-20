"""blind.py <答えの置き場> <採点者に渡す場所> <対応表>

答えの置き場の直下にあるもの（一件が一つのファイルかディレクトリ）を、
順番を混ぜて R01、R02、… に付け替えて写し、元の名前との対応表を JSON で書く。
"""

import json
import os
import random
import shutil
import sys
import tempfile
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
    target.parent.mkdir(parents=True, exist_ok=True)
    mapping.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=target.parent) as work, \
            tempfile.TemporaryDirectory(dir=mapping.parent) as private:
        staged = Path(work) / "answers"
        names = copy_answers(answers, staged)
        table = Path(private) / "mapping.json"
        table.write_text(json.dumps(names, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
        mapping.hardlink_to(table)
        try:
            staged.rename(target)
        except OSError:
            mapping.unlink()
            raise
    return names


def copy_answers(answers: list[Path], target: Path) -> dict[str, str]:
    random.SystemRandom().shuffle(answers)
    target.mkdir()
    timestamp = target.stat().st_mtime_ns
    names = {}
    for number, answer in enumerate(answers, 1):
        label = f"R{number:02d}"
        if answer.is_dir():
            shutil.copytree(answer, target / label, copy_function=shutil.copyfile)
            for directory, _, _ in os.walk(target / label):
                os.utime(directory, ns=(timestamp, timestamp))
        else:
            shutil.copyfile(answer, target / (label + answer.suffix))
        names[label] = answer.name
    return names


if __name__ == "__main__":
    if len(sys.argv) != 4:
        raise SystemExit(__doc__)
    print(f"{len(blind(*map(Path, sys.argv[1:])))} 件を付け替えました")
