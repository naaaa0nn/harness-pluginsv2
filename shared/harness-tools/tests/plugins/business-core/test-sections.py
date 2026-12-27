#!/usr/bin/env python3
"""ひな形の必須の節を一つずつ消した資料を、業務コアの五つの検査が落とすことを確かめる。"""

import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[5]
sys.path.insert(0, str(ROOT / "shared/harness-tools/tests"))
from section_checks import SectionChecks, SharedRowChecks, section_problems, templates, without  # noqa: E402

CORE = ROOT / "plugins/business-core/skills"
WORKED = ROOT / "plugins/business-core/internal/worked-examples/examples"
KNOWLEDGE = CORE / "formulate-business-knowledge"
DOMAINS = WORKED / "電子チケット/業務領域"
# 名前: (検査, 当てるひな形, 見本)
KINDS = {
    "業務の目的": (CORE / "formulate-business-purpose/scripts/business_purpose.py", "business-purpose.md", DOMAINS / "3_譲渡と発券/譲渡と発券の業務の目的.md"),
    "業務知識": (KNOWLEDGE / "scripts/business_knowledge.py", "business-knowledge.md", DOMAINS / "3_譲渡と発券/譲渡と発券の業務知識.md"),
    "業務知識（値の置き換え）": (KNOWLEDGE / "scripts/business_knowledge.py", "value-replacement.md", DOMAINS / "1_券の種類と入場方法/券の種類の業務知識.md"),
    "業務連携": (CORE / "formulate-business-collaboration/scripts/business_collaboration.py", "business-collaboration.md", WORKED / "電子チケット/業務連携/オフライン入場の記録の業務連携.md"),
    "永続化": (CORE / "formulate-persistence/scripts/immutable_model.py", "command-data-model.md", DOMAINS / "3_譲渡と発券/譲渡と発券の永続化.md"),
}

KNOWLEDGE_EXAMPLES = sorted(WORKED.glob("*/業務領域/*/*業務知識.md"))
REPLACEMENTS = [path for path in KNOWLEDGE_EXAMPLES if "\n# 使われ方 — " in path.read_text(encoding="utf-8")]
EXAMPLES = {
    "業務の目的": sorted(WORKED.glob("*/業務領域/*/*業務の目的.md")),
    "業務知識": [path for path in KNOWLEDGE_EXAMPLES if path not in REPLACEMENTS],
    "業務知識（値の置き換え）": REPLACEMENTS,
    "業務連携": sorted(WORKED.glob("*/業務連携/*の業務連携.md")),
    "永続化": sorted(WORKED.glob("*/業務領域/*/*永続化.md")),
}


class SectionsTest(SectionChecks, SharedRowChecks, unittest.TestCase):
    kinds = KINDS
    worked = {kind: (KINDS[kind][0].parents[1] / "assets/templates" / KINDS[kind][1], paths) for kind, paths in EXAMPLES.items()}
    examples = WORKED

    def test_shared_label_in_the_parent_is_checked(self):
        """制約に共通の条件を親の節に一度だけ書いた資料でも、条件の中の項目が欠ければ落とす。"""
        checker, _, _ = KINDS["永続化"]
        own = (DOMAINS / "2_チケットの購入/チケットの購入の永続化.md").read_text(encoding="utf-8")
        head, constraint, rest = re.split(r"(?=^#### 業務制約: |^### 操作が重なったとき)", own, flags=re.MULTILINE)
        constraint, conditions = re.split(r"(?=^\*\*満たすべき条件\*\*)", constraint, flags=re.MULTILINE)
        text = head + conditions + constraint + rest
        self.assertEqual(section_problems(templates(checker), text), [])
        for start in ("- 届く経路：", "- 拒まないこと："):
            with self.subTest(start):
                self.assertTrue(section_problems(templates(checker), without(text, start, body=False)))


if __name__ == "__main__":
    unittest.main()
