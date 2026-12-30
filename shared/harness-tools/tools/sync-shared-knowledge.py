#!/usr/bin/env python3
"""plugins/shared-knowledge/<話題>/ を、distribution.json に書いた plugin の internal/<話題>/ へコピーする。
plugin は、分類（plugins/product-development/ か plugins/foundations/）の直下から名前で探す。

  python3 sync-shared-knowledge.py <repository>          コピーと、両 manifest の internalPlugins をそろえる
  python3 sync-shared-knowledge.py <repository> --check  書き換えずに、そろっているかを確かめる

plugin は一つだけでも導入されるので、使う知識を自分の中に持つ必要がある。
人が直すのは plugins/shared-knowledge/ だけで、コピーを直しても、次にコピーしたときに消える。
"""
from __future__ import annotations

import argparse
import filecmp
import json
import shutil
import sys
from pathlib import Path

from plugin_catalog import CATEGORIES, RUNTIMES

IGNORED = ("__pycache__", ".DS_Store")


def differs(source: Path, target: Path) -> bool:
    if not target.is_dir():
        return True
    comparison = filecmp.dircmp(source, target, ignore=list(IGNORED))
    names = comparison.common_files
    _, different, unreadable = filecmp.cmpfiles(source, target, names, shallow=False)
    if comparison.left_only or comparison.right_only or comparison.common_funny or different or unreadable:
        return True
    return any(differs(source / name, target / name) for name in comparison.common_dirs)


def find_packages(plugins: Path) -> dict[str, Path]:
    """plugin 名から配布ディレクトリを引く。"""
    packages: dict[str, Path] = {}
    for category in CATEGORIES:
        for package in sorted(path for path in (plugins / category).glob("*") if path.is_dir()):
            if package.name in packages:
                raise ValueError(f"同じ名前の plugin が二つある: {packages[package.name]}、{package}")
            packages[package.name] = package
    return packages


def load_distribution(shared: Path, packages: dict[str, Path]) -> dict[str, list[str]]:
    path = shared / "distribution.json"
    distribution = json.loads(path.read_text(encoding="utf-8"))
    topics = {child.name for child in shared.iterdir() if child.is_dir()}
    if set(distribution) != topics:
        raise ValueError(f"{path} の話題とディレクトリが一致しない: {sorted(set(distribution) ^ topics)}")
    if not distribution:
        raise ValueError(f"{path} に話題が無い")
    for topic, users in distribution.items():
        if not users or len(set(users)) != len(users):
            raise ValueError(f"{path} の {topic} は、使う plugin を重複なく一つ以上書く")
        for user in users:
            if user not in packages:
                raise ValueError(f"{path} の {topic} にある plugin が無い: {user}")
    return distribution


def synchronize(repository: Path, check: bool) -> tuple[list[str], int]:
    """そろっていない所の一覧と、照らしたコピーの数を返す。check でなければ、そろえる。"""
    plugins = repository / "plugins"
    shared = plugins / "shared-knowledge"
    packages = find_packages(plugins)
    distribution = load_distribution(shared, packages)
    for topic, users in distribution.items():
        for user, package in packages.items():
            copy = package / "internal" / topic
            if user not in users and copy.exists():
                raise ValueError(f"distribution.json の {topic} に {user} が無いのに、コピーがある: {copy}")
    stale = []
    for topic, users in distribution.items():
        for user in users:
            source, target = shared / topic, packages[user] / "internal" / topic
            if differs(source, target):
                stale.append(str(target.relative_to(repository)))
                if not check:
                    if target.exists():
                        shutil.rmtree(target)
                    shutil.copytree(source, target, ignore=shutil.ignore_patterns(*IGNORED))
            for runtime in RUNTIMES:
                manifest = packages[user] / f".{runtime}-plugin" / "plugin.json"
                data = json.loads(manifest.read_text(encoding="utf-8"))
                internal = data["metadata"]["harness"].setdefault("internalPlugins", {})
                if topic not in internal:
                    stale.append(f"{manifest.relative_to(repository)} の internalPlugins.{topic}")
                    if not check:
                        internal[topic] = f"./internal/{topic}"
                        manifest.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return stale, sum(map(len, distribution.values()))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("repository", type=Path)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    try:
        stale, copies = synchronize(args.repository.resolve(), args.check)
    except (KeyError, OSError, ValueError) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        return 1
    if args.check and stale:
        for item in stale:
            print(f"FAIL: plugins/shared-knowledge/ とそろっていない: {item}", file=sys.stderr)
        print("sync-shared-knowledge.py を --check なしで流すとそろう", file=sys.stderr)
        return 1
    for item in stale:
        print(f"そろえた: {item}")
    print(f"共通の知識: {copies} 件のコピーがそろっている")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
