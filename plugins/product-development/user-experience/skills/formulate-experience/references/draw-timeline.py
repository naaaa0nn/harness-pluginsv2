#!/usr/bin/env python3
"""時刻から人ごとの出来事と区間を配置し、編集用の draw.io 定義を書く。"""
import argparse
from datetime import datetime
import json
from pathlib import Path
import unicodedata
import xml.etree.ElementTree as ET

WIDTH, LEFT, RIGHT = 984, 170, 928
TOP, ROW, BAND, PITCH = 88, 92, 72, 22
PAGE, TEXT, MUTED = "#141414", "#f2f2f2", "#b3b3b3"
COLORS = {
    "normal": ("#8ab6ec", "#162436"),
    "warning": ("#facc15", "#2b2410"),
    "failed": ("#ff1f2a", "#2e1216"),
    "done": ("#85cfa6", "#153126"),
}


class Drawing:
    def __init__(self, width, height):
        self.file = ET.Element("mxfile")
        diagram = ET.SubElement(self.file, "diagram", name="ページ1")
        model = ET.SubElement(diagram, "mxGraphModel", background=PAGE, pageWidth=str(width), pageHeight=str(height))
        self.root = ET.SubElement(model, "root")
        ET.SubElement(self.root, "mxCell", id="0")
        ET.SubElement(self.root, "mxCell", id="1", parent="0")
        self.box(0, 0, width, height, fill=PAGE)

    def box(self, x, y, width, height, label="", *, fill="none", stroke="none",
            color=TEXT, size=16, align="left", shape="", bold=False, dashed=False):
        style = (
            f"fillColor={fill};strokeColor={stroke};fontColor={color};fontSize={size};"
            f"align={align};verticalAlign=middle;spacing=0;fontFamily=Hiragino Sans;"
            f"fontStyle={int(bold)};dashed={int(dashed)};{shape}"
        )
        cell = ET.SubElement(self.root, "mxCell", id=str(len(self.root)), value=label,
                             style=style, vertex="1", parent="1")
        ET.SubElement(cell, "mxGeometry", x=str(round(x)), y=str(round(y)),
                      width=str(round(width)), height=str(round(height)), **{"as": "geometry"})

    def write(self, output):
        ET.indent(self.file)
        ET.ElementTree(self.file).write(output, encoding="utf-8", xml_declaration=True)


def text_width(label):
    return max(sum(16 if unicodedata.east_asian_width(c) in "AFW" else 10 for c in line)
               for line in label.splitlines()) + 10


def timeline(data, comparison=None):
    ticks = [(datetime.fromisoformat(time), label) for time, label in data["ticks"]]
    start, end = ticks[0][0], ticks[-1][0]
    if any(before >= after for (before, _), (after, _) in zip(ticks, ticks[1:])) or start == end:
        raise ValueError("時間軸の目盛を二つ以上、昇順で指定する")

    def position(time):
        point = datetime.fromisoformat(time)
        if not start <= point <= end:
            raise ValueError(f"出来事が時間軸の外にある: {time}")
        return LEFT + (RIGHT - LEFT) * ((point - start) / (end - start))

    def intervals(lane):
        bands = []
        placed = []
        for item in sorted(lane.get("events", []), key=lambda event: event["at"]):
            x1 = position(item["at"])
            x2 = position(item.get("until", item["at"]))
            if x2 < x1:
                raise ValueError("区間の終わりを始まりより前には置けない")
            width = text_width(item["text"])
            if width > WIDTH - LEFT - 8:
                raise ValueError("出来事の文を改行するか短くする")
            label = max(LEFT, min((x1 + x2 - width) / 2, WIDTH - width - 8))
            lo, hi = min(x1 - 5, label), max(x2 + 5, label + width)
            for band, right in enumerate(bands):
                if right + 14 <= lo:
                    bands[band] = hi
                    break
            else:
                band = len(bands)
                bands.append(hi)
            lines = item["text"].splitlines()
            if not 1 <= len(lines) <= 2:
                raise ValueError("出来事の文は一行か二行で指定する")
            placed.append((band, x1, x2, label, width, lines, item.get("tone", "normal")))
        return max(ROW, len(bands) * BAND + 16), placed

    lanes = [(lane["person"], lane.get("detail", ""), *intervals(lane)) for lane in data["lanes"]]
    if comparison is not None:
        people = [lane["person"] for lane in comparison["lanes"]]
        if comparison["ticks"] != data["ticks"] or people != [person for person, *_ in lanes]:
            raise ValueError("比べる一日は時間軸と人の行をそろえる")
        other_heights = [intervals(lane)[0] for lane in comparison["lanes"]]
        lanes = [(person, detail, max(height, other), items)
                 for (person, detail, height, items), other in zip(lanes, other_heights)]
    bottom = TOP + sum(height for _, _, height, _ in lanes)
    drawing = Drawing(WIDTH, bottom + 12)
    drawing.box(8, 8, WIDTH - 16, bottom - 4, fill="#1b1b1b", shape="rounded=1;arcSize=4")
    drawing.box(22, 18, WIDTH - 44, 34, data["title"], size=21, bold=True)
    for time, label in ticks:
        x = position(time.isoformat())
        drawing.box(x, TOP, 1, bottom - TOP, fill="#2c2c2c")
        drawing.box(x - 37, 56, 74, 24, label, color=MUTED, size=14, align="center")

    y = TOP
    for person, detail, height, items in lanes:
        drawing.box(22, y, WIDTH - 44, 1, fill="#3a3a3a")
        drawing.box(22, y + 14, LEFT - 32, 24, person, bold=True)
        drawing.box(22, y + 42, LEFT - 32, 22, detail, color=MUTED, size=14)
        for band, x1, x2, label, width, lines, tone in items:
            top = y + 12 + band * BAND
            stroke, fill = COLORS[tone]
            if x1 == x2:
                drawing.box(x1 - 5, top + 4, 10, 10, fill=stroke, shape="ellipse")
            else:
                drawing.box(x1, top + 3, x2 - x1, 12, fill=fill, stroke=stroke,
                            shape="rounded=1", dashed=tone == "failed")
            for index, line in enumerate(lines):
                drawing.box(label, top + 20 + index * PITCH, width, PITCH, line,
                            align="center", bold=tone == "done")
        y += height
    return drawing


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--align-with", type=Path, help="行の高さをそろえる相手の JSON")
    args = parser.parse_args()
    try:
        data = json.loads(args.source.read_text(encoding="utf-8"))
        comparison = json.loads(args.align_with.read_text(encoding="utf-8")) if args.align_with else None
        timeline(data, comparison).write(args.output)
    except (KeyError, TypeError, ValueError, OSError) as error:
        parser.exit(2, f"{args.source}: {error}\n")


if __name__ == "__main__":
    main()
