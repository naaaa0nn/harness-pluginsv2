#!/usr/bin/env python3
"""基準の commit から中身が変わったのに、version が同じ plugin を挙げる。リリースの前に使う。

version が同じだと、導入済みの利用者には新しい中身が届かない。
使い方: python3 check-version-bump.py <repository の絶対パス> [--base <commit か branch>]
作業ツリーの中身を、基準の marketplace に同じ名前で載る plugin と比べる。置き場だけの移動は変更に数えない。
該当があれば終了コード 1、基準か repository を読めなければ 2。
"""
import argparse
import json
from pathlib import Path
import subprocess
import sys

from plugin_catalog import MARKETPLACES, matching_catalogs


def git(root, *arguments, text=None):
    result = subprocess.run(["git", "-C", str(root), *arguments], input=text, text=True, capture_output=True)
    if result.returncode:
        raise ValueError(f"git {arguments[0]} が失敗: {result.stderr.strip()}")
    return result.stdout


def released(root, base):
    plugins = json.loads(git(root, "show", f"{base}:{MARKETPLACES['claude']}"))["plugins"]
    return {item["name"]: (item["version"], item["source"].removeprefix("./")) for item in plugins}


def released_files(root, base, source):
    rows = git(root, "ls-tree", "-rz", f"{base}:{source}").split("\0")
    return {path: meta.split()[2] for meta, path in (row.split("\t", 1) for row in rows if row)}


def current_files(root, source):
    listed = git(root, "ls-files", "-coz", "--exclude-standard", "--", source).split("\0")
    paths = sorted({path for path in listed if path and (root / path).is_file()})
    hashes = git(root, "hash-object", "--stdin-paths", text="".join(f"{path}\n" for path in paths)).split()
    return {path.removeprefix(f"{source}/"): value for path, value in zip(paths, hashes, strict=True)}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("repository", type=Path)
    parser.add_argument("--base", default="origin/main", help="利用者に届いている commit か branch（既定は origin/main）")
    args = parser.parse_args()
    root = args.repository.resolve()
    unchanged_versions = []
    try:
        before = released(root, args.base)
        for name, version, source in matching_catalogs(root)[1]:
            if name not in before or before[name][0] != version:
                continue
            old = released_files(root, args.base, before[name][1])
            new = current_files(root, source.removeprefix("./"))
            changed = sorted(path for path in old.keys() | new.keys() if old.get(path) != new.get(path))
            if changed:
                unchanged_versions.append(f"  {name} {version}: {len(changed)} 件（{changed[0]} など）")
    except (ValueError, OSError, KeyError, TypeError) as error:
        parser.error(str(error))
    if unchanged_versions:
        print(f"{args.base} から中身が変わったのに、version が上がっていない plugin:", *unchanged_versions, sep="\n", file=sys.stderr)
        raise SystemExit(1)
    print(f"{args.base} から中身が変わった plugin は、すべて version が上がっている")


if __name__ == "__main__":
    main()
