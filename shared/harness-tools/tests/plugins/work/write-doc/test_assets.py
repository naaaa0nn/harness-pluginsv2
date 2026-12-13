#!/usr/bin/env python3
"""配布される draw.io 見本の編集定義を復元できることを確かめる。"""
import base64
from pathlib import Path
import unittest
from urllib.parse import unquote
import xml.etree.ElementTree as ET
import zlib

ASSETS = Path(__file__).resolve().parents[6] / "plugins/work/write-doc/skills/write-doc/assets"


def graph_model(diagram):
    model = diagram.find("mxGraphModel")
    if model is None and diagram.text and diagram.text.strip():
        compressed = base64.b64decode(diagram.text.strip(), validate=True)
        model = ET.fromstring(unquote(zlib.decompress(compressed, -15).decode("utf-8")))
    return model


class AssetTests(unittest.TestCase):
    def test_drawio_examples_have_editable_source(self):
        for path in sorted((ASSETS / "diagram-samples").glob("*.drawio.svg")):
            with self.subTest(path=path):
                svg = ET.parse(path).getroot()
                self.assertEqual(svg.tag, "{http://www.w3.org/2000/svg}svg")
                definition = ET.fromstring(svg.attrib["content"])
                self.assertEqual(definition.tag, "mxfile")
                diagrams = definition.findall("diagram")
                self.assertTrue(diagrams, "見本にページが無い")
                for diagram in diagrams:
                    model = graph_model(diagram)
                    self.assertIsNotNone(model, "編集用のグラフを復元できない")
                    self.assertEqual(model.tag, "mxGraphModel")
                    tree = model.find("root")
                    self.assertIsNotNone(tree, "編集用のグラフにルートが無い")
                    cells = []
                    for element in tree:
                        cell = element if element.tag == "mxCell" else element.find("mxCell")
                        if cell is not None:
                            cells.append((element.get("id") or cell.get("id"), cell))
                    ids = {identity for identity, _ in cells}
                    self.assertNotIn(None, ids)
                    self.assertEqual(len(ids), len(cells), "編集用セルの ID が重複している")
                    self.assertTrue(any(cell.get("vertex") == "1" or cell.get("edge") == "1"
                                        for _, cell in cells), "編集できる図形や線が無い")
                    for _, cell in cells:
                        for key in ("parent", "source", "target"):
                            if key in cell.attrib:
                                self.assertIn(cell.get(key), ids)


if __name__ == "__main__":
    unittest.main()
