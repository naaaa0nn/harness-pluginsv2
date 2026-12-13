"""検査の JSON Lines から未確認の一覧と集計を照合する。"""

import json
import sys
from pathlib import Path


def main():
    records = [json.loads(line) for line in sys.stdin]
    expected = [str(Path(path).resolve()) for path in sys.argv[1:]]
    actual = [record["unverified"] for record in records[:-1] if "unverified" in record]
    if not records or actual != expected or records[-1].get("unverified") != len(expected):
        print(f"未確認の期待値: {expected}、実際の出力: {records}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
