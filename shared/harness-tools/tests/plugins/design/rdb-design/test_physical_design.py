#!/usr/bin/env python3
"""業務制約と物理設計の構造照合を確かめる。"""
from contextlib import redirect_stdout
from io import StringIO
import json
from pathlib import Path
import subprocess
import sys
import tempfile
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[6]
SKILL = ROOT / "plugins/design/rdb-design/skills/design-rdb-physical"
FIXTURE = Path(__file__).parent / "fixtures/library-lending"
sys.path.insert(0, str(SKILL / "scripts"))
from physical_design import check, read_text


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
    template = (SKILL / "assets/templates/rdb-physical-design.md").read_text(encoding="utf-8")
    example_model = "#### 業務制約: <業務制約の名前>\n"
    assert check(example_model, template) == []


def test_constraint_heading_regressions():
    name = "有効な予約は一つ"
    model = f"### 予約\n#### 業務制約: {name}\n"
    physical = f"### 物理制約: {name}\n"
    isolation = f"### 分離性判断: {name}\n"
    assert check(model, isolation + isolation)
    for hidden in (
        f"~~~markdown\n{physical}~~~\n",
        f"````markdown\n```\n{physical}````\n",
        f"<!--\n{physical}-->\n",
        "    " + isolation,
        "> " + isolation,
    ):
        assert check(model, hidden), hidden
        assert check(model, hidden + physical) == [], hidden
    assert check(model, "   " + isolation) == []
    assert check(model + "### 会員\n" + model.splitlines(keepends=True)[1], physical)
    assert check(model + f"### 会員\n[共通の業務制約](#業務制約-{name})\n", physical) == []
    assert check(f"~~~markdown\n{model}~~~\n", "") == []


def test_input_errors():
    with tempfile.TemporaryDirectory() as temporary:
        path = Path(temporary).resolve() / "invalid.md"
        path.write_bytes(b"\xff")
        result = subprocess.run([
            sys.executable, SKILL / "scripts/physical_design.py",
            "--command-model-file", path,
            "--design-file", FIXTURE / "rdb-physical-design.md",
        ], capture_output=True, text=True)
        assert result.returncode == 2, result.stderr
        assert "error" in json.loads(result.stdout)
        output = StringIO()
        with redirect_stdout(output), patch("builtins.open", side_effect=PermissionError("denied")):
            try:
                read_text(str(path), "入力")
            except SystemExit as error:
                assert error.code == 2
            else:
                raise AssertionError("読めない資料を受理した")
        assert "error" in json.loads(output.getvalue())


def test_markdown_visibility():
    model = "#### 業務制約: X\n"
    decision = "### 物理制約: X\n"
    for code in ("``例 ` <!--``", "``例\n記号 <!--``"):
        inline_example = f"コメント開始は {code} と書く。\n\n"
        assert check(inline_example + model, ""), code
        assert check(inline_example + model, decision) == [], code
        assert check(model, decision + "\n" + inline_example + decision), code
    assert check(model, "<!-- 例 -->" + decision)
    assert check(model, "<!-- 例\n-->" + decision)
    assert check(model, decision.rstrip() + " <!-- 補足 -->\n") == []

    inline_references = "![図](example.svg) [資料](example.md) BDD-999"
    indented_example = "    ### 物理制約: 架空\n    " + inline_references + "\n    <!--\n\n"
    assert check(model, indented_example + decision) == []
    for introduction, indent in (("100. 資料の一覧\n\n", "     "), ("資料の一覧\n", "    ")):
        assert check(model, introduction + indent + inline_references + "\n\n" + decision) == []


if __name__ == "__main__":
    test_constraint_mapping()
    test_constraint_heading_regressions()
    test_input_errors()
    test_markdown_visibility()
    subprocess.run([
        sys.executable, SKILL / "scripts/physical_design.py",
        "--command-model-file", FIXTURE / "command-data-model.md",
        "--design-file", FIXTURE / "rdb-physical-design.md",
    ], check=True)
    print("RDB 物理設計の構造照合: 合格")
