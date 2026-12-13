#!/usr/bin/env python3
"""文書型のテンプレートと見本、および編集可能な draw.io 見本を確かめる。"""
from pathlib import Path
import unittest
import xml.etree.ElementTree as ET

ASSETS = Path(__file__).resolve().parents[5] / "plugins/write-doc/skills/write-doc/assets"


class AssetTests(unittest.TestCase):
    def test_template_and_example_share_document_type(self):
        templates = {path.stem for path in (ASSETS / "templates").glob("*.md")}
        examples = {path.stem.removesuffix(".example") for path in (ASSETS / "examples").glob("*.example.md")}
        self.assertTrue(templates)
        self.assertEqual(templates, examples)

    def test_drawio_examples_have_editable_source(self):
        for path in sorted((ASSETS / "diagram-samples").glob("*.drawio.svg")):
            with self.subTest(path=path):
                svg = ET.parse(path).getroot()
                self.assertEqual(svg.tag, "{http://www.w3.org/2000/svg}svg")
                definition = ET.fromstring(svg.attrib["content"])
                self.assertEqual(definition.tag, "mxfile")
                self.assertIsNotNone(definition.find("diagram"))


if __name__ == "__main__":
    unittest.main()
