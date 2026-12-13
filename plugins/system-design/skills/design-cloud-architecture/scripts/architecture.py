#!/usr/bin/env python3
"""構成資料のローカル画像と必須の編集可能な構成図を検査する。"""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "scripts"))
from document import main  # noqa: E402


if __name__ == "__main__":
    sys.exit(main(leading_diagram=True))
