"""blind.py <答えの置き場> <採点者に渡す場所> <対応表>

答えの置き場の直下にあるもの（一件が一つのファイルかディレクトリ）を、
順番を混ぜて R01、R02、… に付け替えて写し、元の名前との対応表を JSON で書く。
"""

import ctypes
import json
import os
import random
import shutil
import sys
from contextlib import ExitStack, contextmanager
from pathlib import Path


@contextmanager
def staging_directory(parent: Path):
    # 一時名の長さを出力先のパスに足さないよう、親からの相対名で作業する。
    work = Path(f".blind-{os.urandom(8).hex()}")
    with ExitStack() as cleanup:
        previous = os.open(".", os.O_RDONLY | os.O_DIRECTORY)
        cleanup.callback(os.close, previous)
        os.chdir(parent)
        cleanup.callback(os.fchdir, previous)
        work.mkdir(mode=0o700)
        cleanup.callback(shutil.rmtree, work)
        yield work


def publish_mapping(table: Path, destination: Path) -> None:
    # 通常の rename は確認後に作られた対応表を上書きする。
    libc = ctypes.CDLL(None, use_errno=True)
    src, dst = os.fsencode(table), os.fsencode(destination)
    if sys.platform == "darwin":
        result = libc.renamex_np(src, dst, 0x4)  # RENAME_EXCL
    elif sys.platform.startswith("linux") and hasattr(libc, "renameat2"):
        at_fdcwd = -100
        result = libc.renameat2(at_fdcwd, src, at_fdcwd, dst, 1)  # RENAME_NOREPLACE
    else:
        os.link(table, destination)
        return
    if result != 0:
        error = ctypes.get_errno()
        raise OSError(error, os.strerror(error), destination)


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
    answers = [answer.absolute() for answer in answers]
    mapping = mapping.absolute()
    target = target.absolute()
    limit = os.pathconf(target.parent, "PC_PATH_MAX")
    with staging_directory(target.parent) as work:
        staged = work / "answers"
        names = copy_answers(answers, staged)
        for entry in staged.rglob("*"):
            final = target / entry.relative_to(staged)
            if limit > 0 and len(os.fsencode(final)) >= limit:
                raise SystemExit("答えのパスが長すぎます。短い採点先を指定してください。")
        content = json.dumps(names, ensure_ascii=False, indent=1) + "\n"
        with staging_directory(mapping.parent) as private:
            table = private / "mapping"
            with table.open("x", encoding="utf-8") as stream:
                stream.write(content)
            publish_mapping(table, mapping)
        try:
            staged.rename(target.name)
        except BaseException:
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
