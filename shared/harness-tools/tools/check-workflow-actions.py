#!/usr/bin/env python3
"""全 workflow の外部 Action と再利用 workflow の参照が固定されていることを確かめる。"""
import json
from pathlib import Path
import re
import subprocess
import sys

GIT_SHA = re.compile(r"[\w.-]+/[\w./-]+@[0-9a-fA-F]{40}")
IMAGE_DIGEST = re.compile(r"docker://[^\s]+@sha256:[0-9a-fA-F]{64}")


def workflow_uses(workflow):
    for job in workflow.get("jobs", {}).values():
        for step in [job, *job.get("steps", [])]:
            if "uses" in step:
                yield step["uses"]


def main():
    root = Path(sys.argv[1])
    files = sorted(path for path in (root / ".github/workflows").iterdir() if path.suffix in {".yaml", ".yml"})
    problems = [] if files else [f"検査する workflow が無い: {root / '.github/workflows'}"]
    for path in files:
        data = subprocess.check_output(["yq", "-o=json", ".", str(path)], text=True)
        for reference in workflow_uses(json.loads(data)):
            if isinstance(reference, str) and (
                reference.startswith("./") or GIT_SHA.fullmatch(reference) or IMAGE_DIGEST.fullmatch(reference)
            ):
                continue
            problems.append(f"{path}: 固定されていない外部参照: {reference!r}")
    if problems:
        raise SystemExit("\n".join(problems))
    print(f"外部 Action の固定: {len(files)} workflow 合格")


if __name__ == "__main__":
    main()
