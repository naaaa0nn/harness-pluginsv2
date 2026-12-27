#!/usr/bin/env python3
"""plugins/shared-knowledge/<話題>/ を、distribution.json に書いた plugin の internal/<話題>/ へ写す。

  python3 sync-shared-knowledge.py <repository>          写しと、両 manifest の internalPlugins をそろえる
  python3 sync-shared-knowledge.py <repository> --check  書き換えずに、そろっているかを確かめる

plugin は一つだけでも導入されるので、使う知識を自分の中に持つ必要がある。
人が直すのは plugins/shared-knowledge/ だけで、写しを直しても、次に写したときに消える。
"""
from __future__ import annotations

import argparse
import filecmp
import json
import shutil
import sys
from pathlib import Path

RUNTIMES = ("claude", "codex")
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


def load_distribution(shared: Path, plugins: Path) -> dict[str, list[str]]:
    path = shared / "distribution.json"
    distribution = json.loads(path.read_text(encoding="utf-8"))
    topics = {child.name for child in shared.iterdir() if child.is_dir()}
    if set(distribution) != topics:
        raise ValueError(f"{path} の話題とディレクトリが一致しない: {sorted(set(distribution) ^ topics)}")
    for topic, users in distribution.items():
        if not users or len(set(users)) != len(users):
            raise ValueError(f"{path} の {topic} は、使う plugin を重複なく一つ以上書く")
        for user in users:
            if user == shared.name or not (plugins / user).is_dir():
                raise ValueError(f"{path} の {topic} にある plugin が無い: {user}")
    return distribution


def synchronize(repository: Path, check: bool) -> list[str]:
    """そろっていない所の一覧を返す。check でなければ、そろえる。"""
    plugins = repository / "plugins"
    shared = plugins / "shared-knowledge"
    distribution = load_distribution(shared, plugins)
    for topic, users in distribution.items():
        for copy in sorted(plugins.glob(f"*/internal/{topic}")):
            if (user := copy.relative_to(plugins).parts[0]) not in users:
                raise ValueError(f"distribution.json の {topic} に {user} が無いのに、写しがある: {copy}")
    stale = []
    for topic, users in distribution.items():
        for user in users:
            source, target = shared / topic, plugins / user / "internal" / topic
            if differs(source, target):
                stale.append(str(target.relative_to(repository)))
                if not check:
                    if target.exists():
                        shutil.rmtree(target)
                    shutil.copytree(source, target, ignore=shutil.ignore_patterns(*IGNORED))
            for runtime in RUNTIMES:
                manifest = plugins / user / f".{runtime}-plugin" / "plugin.json"
                data = json.loads(manifest.read_text(encoding="utf-8"))
                internal = data["metadata"]["harness"].setdefault("internalPlugins", {})
                if topic not in internal:
                    stale.append(f"{manifest.relative_to(repository)} の internalPlugins.{topic}")
                    if not check:
                        internal[topic] = f"./internal/{topic}"
                        manifest.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return stale


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("repository", type=Path)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    try:
        stale = synchronize(args.repository.resolve(), args.check)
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
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
