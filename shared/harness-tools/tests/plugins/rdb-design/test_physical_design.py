#!/usr/bin/env python3
"""業務制約と物理設計の構造照合を確かめる。"""
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[5]
SKILL = ROOT / "plugins/rdb-design/skills/design-rdb-physical"
FIXTURE = Path(__file__).parent / "fixtures/library-lending"
sys.path.insert(0, str(SKILL / "scripts"))
from physical_design import check, physical_constraints


def test_constraint_mapping():
    model = "# コマンドデータモデル\n### `reservation`\n#### 業務制約: 同じ利用枠に有効な予約は一つ\n"
    constraint = "### 物理制約: 同じ利用枠に有効な予約は一つ\n\n- 対象: reservation\n- 実現方法: 排他制約\n"
    design = "# 物理\n## 重複予約は排他制約で拒む\n" + constraint
    versioned = "#### 業務制約: 予約の版は最後の変更の版\n"
    isolation = "### 分離性判断: 予約の版は最後の変更の版\n"
    assert check(model, design) == []
    assert check(model + versioned, design + isolation + "### 分離性判断: 別の判断\n") == []
    assert check(model + versioned, design)
    assert check(model, design.replace("物理制約: 同じ利用枠に有効な予約は一つ", "物理制約: 予約は重ならない"))
    assert check(model, design + constraint)
    assert check(model, design + "### 分離性判断: 同じ利用枠に有効な予約は一つ\n")
    assert check(model, "# 物理\n```markdown\n" + constraint + "```\n")
    template = SKILL / "assets/templates/rdb-physical-design.md"
    with open(template, encoding="utf-8") as stream:
        problems = []
        assert physical_constraints(stream.read(), problems), "テンプレートに物理制約の見出しが無い"
        assert problems == [], problems



if __name__ == "__main__":
    test_constraint_mapping()
    subprocess.run([
        sys.executable, SKILL / "scripts/physical_design.py",
        "--command-model-file", FIXTURE / "command-data-model.md",
        "--design-file", FIXTURE / "rdb-physical-design.md",
    ], check=True)
    print("RDB 物理設計の構造照合: 合格")
