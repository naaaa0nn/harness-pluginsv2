#!/usr/bin/env python3
"""対象 plugin の version を両 marketplace と両 manifest で上げる。"""
import argparse
from contextlib import contextmanager
import fcntl
import json
import os
from pathlib import Path
import re
import stat
import tempfile

from plugin_catalog import MARKETPLACES, RUNTIMES, catalog_entries, load_object

ROOT = Path(__file__).resolve().parents[3]
SEMVER = re.compile(
    r"(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)"
    r"(?:-([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?(?:\+[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*)?"
)


def version_order(value):
    match = SEMVER.fullmatch(value)
    if not match:
        raise ValueError(f"有効な SemVer を指定する: {value}")
    prerelease = match[4].split(".") if match[4] else []
    if any(part.isdigit() and len(part) > 1 and part.startswith("0") for part in prerelease):
        raise ValueError(f"プレリリースの数字に先頭の 0 がある: {value}")
    identifiers = [(0, int(part)) if part.isdigit() else (1, part) for part in prerelease]
    return int(match[1]), int(match[2]), int(match[3]), not prerelease, identifiers


def release_files(root, plugin, version):
    changed = {}
    expected = None
    for runtime in RUNTIMES:
        catalog, entries = catalog_entries(root, runtime)
        matches = [(identity, item) for identity, item in entries if identity[0] == plugin]
        if len(matches) != 1:
            raise ValueError(f"{runtime} marketplace に対象の plugin が一件必要: {plugin}")
        identity, item = matches[0]
        _, current_version, source = identity
        reference = catalog["name"], identity
        if expected is not None and reference != expected:
            raise ValueError(f"{plugin} の名前・version・配布元が両 marketplace で一致しない")
        expected = reference
        if version_order(version) <= version_order(current_version):
            raise ValueError(f"{plugin} の新しい version は現在の version {current_version} より上げる")
        catalog_path = root / MARKETPLACES[runtime]
        manifest_path = root / source / f".{runtime}-plugin/plugin.json"
        for path in (catalog_path, manifest_path):
            if any((root / parent).is_symlink() for parent in path.relative_to(root).parents):
                raise ValueError(f"release の参照先に symlink がある: {path}")
        manifest = load_object(manifest_path, f"{runtime} manifest")
        if (manifest.get("name"), manifest.get("version")) != (plugin, current_version):
            raise ValueError(f"{runtime} manifest の名前か version が marketplace と違う: {manifest_path}")
        item["version"] = version
        manifest["version"] = version
        changed[catalog_path] = catalog
        changed[manifest_path] = manifest
    return changed


@contextmanager
def release_lock(root, apply):
    descriptor = os.open(root, os.O_RDONLY)
    try:
        fcntl.flock(descriptor, fcntl.LOCK_EX if apply else fcntl.LOCK_SH)
        yield
    finally:
        os.close(descriptor)


def apply_versions(changed):
    staged = {}
    backups = {}
    replaced = []
    try:
        for path, document in changed.items():
            mode = stat.S_IMODE(path.stat().st_mode)
            encoded = (json.dumps(document, ensure_ascii=False, indent=2) + "\n").encode("utf-8")
            for target, content in ((backups, path.read_bytes()), (staged, encoded)):
                descriptor, name = tempfile.mkstemp(prefix=".release-", dir=path.parent)
                target[path] = Path(name)
                with os.fdopen(descriptor, "wb") as output:
                    os.fchmod(output.fileno(), mode)
                    output.write(content)
        for path, temporary in staged.items():
            os.replace(temporary, path)
            replaced.append(path)
    except BaseException:
        for path in reversed(replaced):
            os.replace(backups[path], path)
        raise
    finally:
        for temporary in [*staged.values(), *backups.values()]:
            temporary.unlink(missing_ok=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, default=ROOT, help="repository の絶対パス")
    parser.add_argument("--plugin", required=True)
    parser.add_argument("--version", required=True)
    parser.add_argument("--apply", action="store_true", help="version の変更を計画だけでなく適用する")
    args = parser.parse_args()
    if not args.repo.is_absolute() or not args.repo.is_dir():
        parser.error("repository に実在する絶対パスを指定する")
    root = args.repo.resolve()
    try:
        with release_lock(root, args.apply):
            changed = release_files(root, args.plugin, args.version)
            if args.apply:
                apply_versions(changed)
    except (ValueError, OSError) as error:
        parser.error(str(error))
    plan = {"plugin": args.plugin, "version": args.version, "files": [str(path.relative_to(root)) for path in changed]}
    print(json.dumps({"applied": args.apply, "release": plan}, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
