#!/usr/bin/env python3
"""collect-sessionsの日次索引から、対象日のセッションmaterialを組み立てて標準出力へJSONで返す。

  material.py --day-index <日次索引の絶対path> --date <YYYY-MM-DD> [--include-subagents]

入力は索引fileと対象日だけである。fileは書かない。出力は標準出力の1 JSON object:
  {"decision": "written", "reason": ..., "artifact": {"material": [...], "target_date": ..., "input_hash": ..., "session_count": N}, "counts": {"items": N}}
`artifact.material` はセッションごとの非公開の処理間入力で、呼び出し元はこれを資料を書く素材にする。

exit 0 = 組み立てた / 2 = 引数・索引の不備、provisional または未完成のセッション、原文の欠落 / 4 = 対象日に完成済みのroot sessionが無い。
診断は標準出力の JSON `error`。
"""

import argparse
from datetime import date
import hashlib
import json
import re
from pathlib import Path

REQUIRED_MATERIAL_KEYS = {"source", "source_id", "parent_source_id", "state", "provisional",
                          "source_ref", "observed_at", "collector"}


def fail(message, code=2):
    print(json.dumps({"error": message}, ensure_ascii=False))
    raise SystemExit(code)


def source_fingerprint(path):
    try:
        before = path.stat()
        digest = hashlib.sha256()
        with path.open("rb") as stream:
            for chunk in iter(lambda: stream.read(65536), b""):
                digest.update(chunk)
        after = path.stat()
    except OSError:
        fail("session source cannot be read")
    if (before.st_dev, before.st_ino, before.st_size, before.st_mtime_ns) != (
        after.st_dev, after.st_ino, after.st_size, after.st_mtime_ns
    ):
        fail("session source changed while being read: collect again")
    return digest.hexdigest()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--day-index", required=True)
    parser.add_argument("--date", required=True)
    parser.add_argument("--include-subagents", action="store_true")
    args = parser.parse_args()
    source = Path(args.day_index)
    if not source.is_absolute():
        fail("day index must be an absolute path")
    try:
        target_date = date.fromisoformat(args.date).isoformat()
    except ValueError:
        fail("date must be a real YYYY-MM-DD value")
    if args.date != target_date or source.name != target_date + ".jsonl":
        fail("day index must match the requested date: collect again")
    if source.is_symlink() or not source.is_file():
        fail("day index is absent")
    records = []
    try:
        lines = source.read_text(encoding="utf-8").splitlines()
    except (OSError, UnicodeDecodeError) as exc:
        fail("day index cannot be read: {}".format(exc))
    for number, line in enumerate(lines, 1):
        if not line:
            continue
        try:
            rec = json.loads(line)
        except json.JSONDecodeError:
            fail("day index is malformed at line {}".format(number))
        if not isinstance(rec, dict):
            fail("day index record is not an object at line {}".format(number))
        if rec.get("schema") != 1:
            fail("day index has unknown schema at line {}".format(number))
        activity_dates = rec.get("activity_dates")
        relation = rec.get("relation")
        if (not isinstance(activity_dates, list)
                or not all(isinstance(day, str) for day in activity_dates)
                or relation not in ("root", "subagent")):
            fail("day index record has invalid scope at line {}".format(number))
        if args.date not in activity_dates or (relation == "subagent" and not args.include_subagents):
            continue
        missing = REQUIRED_MATERIAL_KEYS - rec.keys()
        if missing:
            fail("day index record is missing required keys at line {}: {}".format(
                number, ", ".join(sorted(missing))))
        if (not isinstance(rec["source"], str) or not rec["source"] or
                not isinstance(rec["source_id"], str) or not rec["source_id"] or
                (relation == "subagent" and
                 (not isinstance(rec["parent_source_id"], str) or not rec["parent_source_id"])) or
                not isinstance(rec["provisional"], bool) or
                not isinstance(rec["source_ref"], dict) or
                not isinstance(rec["observed_at"], str) or not rec["observed_at"] or
                not isinstance(rec["collector"], str) or not rec["collector"]):
            fail("day index record has invalid fields at line {}".format(number))
        if rec.get("provisional") or rec.get("state") != "quiescent":
            fail("session is not quiescent")
        ref = rec["source_ref"]
        source_path = ref.get("path")
        if not isinstance(source_path, str) or not Path(source_path).is_absolute():
            fail("session source must be an absolute path")
        path = Path(source_path)
        if path.is_symlink() or not path.is_file():
            fail("session source must be a regular file")
        fingerprint = ref.get("fingerprint")
        if not isinstance(fingerprint, str) or not re.fullmatch(r"[a-f0-9]{64}", fingerprint):
            fail("session source fingerprint is invalid")
        if source_fingerprint(path) != fingerprint:
            fail("session source differs from day index: collect again")
        records.append({
            "source": rec.get("source"), "source_id": rec.get("source_id"),
            "source_path": source_path,
            "source_fingerprint": fingerprint,
            "relation": rec.get("relation"),
            "parent_source_id": rec.get("parent_source_id"), "target_date": args.date,
            "display": True,
            "observed_at": rec.get("observed_at"), "collector": rec.get("collector")
        })
    if not records:
        fail("対象日に完成済みのroot sessionが無い", 4)
    root_ids = {r["source_id"] for r in records if r["relation"] == "root"}
    if not root_ids:
        fail("対象日に完成済みのroot sessionが無い", 4)
    if any(r["relation"] == "subagent" and r["parent_source_id"] not in root_ids for r in records):
        fail("parentの無いsubagentがある")
    comparison_keys = ("source", "source_id", "source_fingerprint", "relation", "parent_source_id", "target_date")
    records.sort(key=lambda record: (record["source"], record["source_id"]))
    encoded = json.dumps([{key: record[key] for key in comparison_keys} for record in records],
                         ensure_ascii=False, sort_keys=True).encode()
    input_hash = hashlib.sha256(encoded).hexdigest()
    print(json.dumps({"decision": "written", "reason": "material prepared on stdout",
        "artifact": {"material": records, "target_date": args.date,
                     "input_hash": input_hash, "session_count": len(root_ids)},
        "counts": {"items": len(records)}}, ensure_ascii=False))


if __name__ == "__main__":
    main()
