#!/usr/bin/env python3
"""導入ツールのテスト用に、CLI の JSON と終了状態をローカルで再現する。"""
import json
import os
from pathlib import Path
import shutil
import sys

runtime = Path(sys.argv[0]).name
arguments = sys.argv[2:]
local = os.environ["FIXTURE_SOURCE"] == "local"
root = Path(os.environ["FIXTURE_MARKETPLACE"])
config = Path(os.environ.get("CLAUDE_CONFIG_DIR" if runtime == "claude" else "CODEX_HOME") or Path.home() / f".{runtime}")
state_path = config / "fixture-state.json"
state = json.loads(state_path.read_text()) if state_path.is_file() else {"registered": False, "installed": []}
catalog_path = ".claude-plugin/marketplace.json" if runtime == "claude" else ".agents/plugins/marketplace.json"
catalog = json.loads((root / catalog_path).read_text())
marketplace = catalog["name"]
git_repository = "naaaa0nn/harness-pluginsv2"
expected_source = {"sourceType": "local", "source": str(root)} if local else {
    "sourceType": "git", "source": f"https://github.com/{git_repository}.git",
}
fault = os.environ.get("FIXTURE_FAULT")


def save():
    state_path.write_text(json.dumps(state))


if arguments[:2] == ["marketplace", "list"]:
    if runtime == "claude":
        row = {"name": marketplace, "installLocation": str(root)}
        row.update({"source": "directory", "path": str(root)} if local else {"source": "github", "repo": git_repository})
    else:
        row = {"name": marketplace, "root": str(root), "marketplaceSource": expected_source}
    rows = [row] if state["registered"] else []
    print(json.dumps(rows if runtime == "claude" else {"marketplaces": rows}))
elif arguments[:2] == ["marketplace", "add"]:
    assert arguments[2] == (str(root) if local else git_repository), arguments
    state["registered"] = True
    save()
elif arguments[:2] in (["marketplace", "update"], ["marketplace", "upgrade"]):
    assert arguments[2] == marketplace
    assert state["registered"]
elif arguments[0] == "list":
    rows = state["installed"]
    if fault == "invalid-list":
        print("invalid JSON")
    else:
        print(json.dumps(rows if runtime == "claude" else {"installed": rows}))
elif arguments[0] in {"add", "install", "update"}:
    if fault == "command":
        raise SystemExit(17)
    name, owner = arguments[1].split("@")
    assert owner == marketplace
    entry = next(item for item in catalog["plugins"] if item["name"] == name)
    version = entry["version"]
    source = entry["source"] if runtime == "claude" else entry["source"]["path"]
    cache = config / "plugins/cache" / marketplace / name / version
    # Claude Code は、version が同じなら導入済みの中身を入れ替えない。Codex は毎回入れ替える。
    if runtime == "codex" and cache.exists():
        shutil.rmtree(cache)
    if not cache.exists():
        shutil.copytree(root / source, cache)
    if runtime == "claude":
        (cache / ".in_use").mkdir(exist_ok=True)
        (cache / ".in_use/1").write_text("")
    if fault == "cache-version":
        manifest = cache / f".{runtime}-plugin/plugin.json"
        manifest.write_text(json.dumps(dict(json.loads(manifest.read_text()), version="9.9.9")))
    row = {"version": "9.9.9" if fault == "listed-version" else version, "enabled": True}
    if runtime == "claude":
        key = "id"
        row.update(scope="user", installPath=str(cache))
    else:
        key = "pluginId"
        row.update(
            installed=True, marketplaceSource=expected_source,
            source={"source": "local", "path": str(root / entry["source"]["path"])},
        )
    row[key] = arguments[1]
    state["installed"] = [item for item in state["installed"] if item[key] != row[key]] + [row]
    save()
else:
    raise SystemExit(f"unexpected arguments: {arguments}")
