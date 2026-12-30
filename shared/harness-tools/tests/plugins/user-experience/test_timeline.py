import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from xml.etree import ElementTree

PACKAGE = Path(__file__).resolve().parents[5] / "plugins/product-development/user-experience"
SCRIPT = PACKAGE / "skills/formulate-experience/references/draw-timeline.py"

DATA = {
    "title": "時刻を比べる",
    "ticks": [["2025-04-16T18:00", "18時"], ["2025-04-16T20:00", "20時"]],
    "lanes": [
        {
            "person": "本人",
            "events": [
                {"at": "2025-04-16T18:00", "until": "2025-04-16T19:00", "text": "一時間"},
                {"at": "2025-04-16T19:00", "text": "中ほど"},
            ],
        }
    ],
}


class TimelineTest(unittest.TestCase):
    def render(self, data, comparison=None):
        with tempfile.TemporaryDirectory() as tmp:
            source = Path(tmp) / "times.json"
            output = Path(tmp) / "timeline.drawio"
            source.write_text(json.dumps(data), encoding="utf-8")
            arguments = [sys.executable, SCRIPT, source, output]
            if comparison is not None:
                other = Path(tmp) / "comparison.json"
                other.write_text(json.dumps(comparison), encoding="utf-8")
                arguments += ["--align-with", other]
            result = subprocess.run(arguments, capture_output=True, text=True)
            model = ElementTree.parse(output).getroot() if output.exists() else None
        return result, model

    def test_interval_and_event_positions_follow_the_clock(self):
        result, model = self.render(DATA)
        self.assertEqual(result.returncode, 0, result.stderr)
        cells = model.findall(".//mxCell")
        at_first = next(c for c in cells if c.get("value") == "18時").find("mxGeometry")
        at_last = next(c for c in cells if c.get("value") == "20時").find("mxGeometry")
        dot = next(c for c in cells if c.get("style", "").endswith("ellipse")).find("mxGeometry")
        bar = next(c for c in cells if c.get("style", "").endswith("rounded=1")).find("mxGeometry")
        tick_center = lambda tick: int(tick.get("x")) + int(tick.get("width")) / 2
        dot_center = int(dot.get("x")) + int(dot.get("width")) / 2
        self.assertEqual(dot_center, (tick_center(at_first) + tick_center(at_last)) / 2)
        self.assertEqual(int(bar.get("x")) + int(bar.get("width")), dot_center)

    def test_compared_days_reserve_the_same_space_for_each_person(self):
        before = {**DATA, "lanes": [*DATA["lanes"], {"person": "もう一人"}]}
        after = {**DATA, "lanes": [{"person": "本人"}, {"person": "もう一人"}]}
        _, first = self.render(before, after)
        _, second = self.render(after, before)
        for person in ("本人", "もう一人"):
            query = f".//mxCell[@value='{person}']/mxGeometry"
            self.assertEqual(first.find(query).get("y"), second.find(query).get("y"))

    def test_event_outside_the_axis_does_not_write_a_partial_figure(self):
        data = {**DATA, "lanes": [{"person": "本人", "events": [{"at": "2025-04-17T18:00", "text": "翌日"}]}]}
        result, model = self.render(data)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("時間軸の外", result.stderr)
        self.assertIsNone(model)


if __name__ == "__main__":
    unittest.main()
