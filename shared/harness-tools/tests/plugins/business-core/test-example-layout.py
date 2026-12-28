#!/usr/bin/env python3
"""見本が事業ごとの一式で置かれ、どの業務領域と業務連携にも、直す前と直した後の形式モデルがあることを確かめる。"""

import re
import shutil
import tempfile
import unittest
from pathlib import Path

EXAMPLES = Path(__file__).resolve().parents[5] / "plugins/business-core/internal/worked-examples/examples"
PRODUCT, PREMISE, DIVISION, VERIFICATION = "プロダクト全体.md", "業務の前提.md", "業務領域の分け方.md", "の抽象モデル.md"
FORMAL, RECORD = "形式検証", "検証の記録.md"
BEFORE = "_直す前"


def model_problems(owner):
    """形式検証/ に、反例の出る形と直した形の組と、判断する人に渡す資料一つと、検証の記録だけがあるか。"""
    place = owner / FORMAL
    if not place.is_dir():
        yield f"{owner}: {FORMAL}/ が無い"
        return
    models = {(path.stem, path.suffix) for path in place.iterdir() if path.suffix in (".als", ".qnt")}
    if not models:
        yield f"{place}: 形式モデルが無い"
    for stem, suffix in sorted(models):
        pair = stem.removesuffix(BEFORE) if stem.endswith(BEFORE) else stem + BEFORE
        if (pair, suffix) not in models:
            yield f"{place}: {stem}{suffix} と組になる {pair}{suffix} が無い"
    count = len(list(place.glob(f"?*{VERIFICATION}")))
    if count != 1:
        yield f"{place}: 「<名前>{VERIFICATION}」の数が {count} である"
    if not (place / RECORD).is_file():
        yield f"{place}: {RECORD} が無い"
    for path in sorted(place.iterdir()):
        if not (path.is_file() and (path.name.endswith(VERIFICATION) or path.name == RECORD or path.suffix in (".als", ".qnt"))):
            yield f"{path}: ここに置かない"


def figure_problems(place):
    """図の画像が、使う業務知識と同じ名前の `<名前>.assets/` にあり、その業務知識から過不足なく指されているか。"""
    used = {}
    for document in sorted(place.glob("*の業務知識.md")):
        assets = document.name.removesuffix("の業務知識.md") + ".assets"
        for name in re.findall(r"\]\(<([^>]+\.svg)>\)", document.read_text(encoding="utf-8")):
            if Path(name).parent.name != assets or len(Path(name).parts) != 2:
                yield f"{document}: 図が {assets}/ に無い: {name}"
            used[place / name] = document
    figures = {path for folder in place.glob("*.assets") for path in folder.iterdir()}
    for path in sorted(used.keys() - figures):
        yield f"{used[path]}: 指す図が無い: {path.name}"
    for path in sorted(figures - used.keys()):
        yield f"{path}: どの業務知識からも指されていない"


def extra_problems(place, names, suffixes):
    folders = {FORMAL, *(path.name.removesuffix("の業務知識.md") + ".assets" for path in place.glob("*の業務知識.md"))}
    for path in sorted(place.iterdir()):
        if not (path.name in folders and path.is_dir() or path.name in names or path.is_file() and path.name.endswith(suffixes)):
            yield f"{path}: ここに置かない"


def problems(root):
    for business in sorted(root.iterdir()):
        if not business.is_dir():
            yield f"{business}: 事業のディレクトリの外にある"
            continue
        division = business / DIVISION
        for name in (PRODUCT, PREMISE, DIVISION):
            if not (business / name).is_file():
                yield f"{business}: {name} が無い"
        for path in sorted(business.iterdir()):
            if path.name not in {"業務領域", "業務連携", PRODUCT, PREMISE, DIVISION}:
                yield f"{path}: ここに置かない"
        listed = division.read_text(encoding="utf-8") if division.is_file() else ""
        domains = business / "業務領域"
        if not domains.is_dir() or not any(domains.iterdir()):
            yield f"{business}: 業務領域が無い"
            continue
        numbers = sorted(int(m[1]) for path in domains.iterdir() if (m := re.match(r"([1-9][0-9]*)_", path.name)))
        if numbers != list(range(1, len(numbers) + 1)):
            yield f"{domains}: 番号が 1 からの連番でない: {numbers}"
        for domain in sorted(domains.iterdir()):
            if not domain.is_dir():
                yield f"{domain}: 業務領域のディレクトリの外にある"
                continue
            number, _, title = domain.name.partition("_")
            if not re.fullmatch(r"[1-9][0-9]*", number) or not title:
                yield f"{domain}: 名前が「<番号>_<業務領域>」でない"
                continue
            readme = domain / "README.md"
            text = readme.read_text(encoding="utf-8") if readme.is_file() else ""
            name = re.search(r"^業務領域ID: `([A-Z-]+)`$", text, re.MULTILINE)
            if title.isascii() or not text.startswith(f"# {title}\n") or not name:
                yield f"{domain}: 日本語の名前と同じ題と、業務領域ID を持つ README.md が無い"
            elif not re.search(rf"^\| \[{re.escape(title)}\]\([^)]*\) \| `{name[1]}` \|", listed, re.MULTILINE):
                yield f"{domain}: 業務領域の一覧に、名前と業務領域ID の対応が無い"
            for kind, most in (("の業務の目的.md", 1), ("の業務知識.md", None), ("の永続化.md", None)):
                count = len(list(domain.glob(f"*{kind}")))
                if not count or most and count > most:
                    yield f"{domain}: 「{kind}」の数が {count} である"
            yield from model_problems(domain)
            yield from figure_problems(domain)
            yield from extra_problems(domain, {"README.md"}, ("の業務の目的.md", "の業務知識.md", "の永続化.md"))
        seam = business / "業務連携"
        if seam.is_dir():
            if not list(seam.glob("*の業務連携.md")):
                yield f"{seam}: 業務連携が無い"
            linked = set(re.findall(r"\]\(業務連携/([^)#/]+の業務連携\.md)", listed))
            for name in sorted(linked ^ {path.name for path in seam.glob("*の業務連携.md")}):
                yield f"{seam}: {name} が、{DIVISION} の境界の表と合わない"
            yield from model_problems(seam)
            yield from extra_problems(seam, set(), ("の業務連携.md",))


class ExampleLayoutTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name).resolve() / "examples"
        shutil.copytree(EXAMPLES, self.root)
        self.business = self.root / "電子チケット"

    def test_bundled_examples_follow_the_layout(self):
        self.assertTrue(list(EXAMPLES.iterdir()))
        self.assertEqual(list(problems(EXAMPLES)), [])

    def test_missing_file_is_reported(self):
        """事業の一式から一つ消すと、消したものごとに落ちる。"""
        files = sorted(path for path in self.business.rglob("*") if path.is_file())
        for path in files:
            # 業務知識は一つの業務領域に複数ありうるので、残りがあれば落ちない。
            others = [other for other in path.parent.glob("*の業務知識.md") if other != path]
            if path.name.endswith("の業務知識.md") and others:
                continue
            with self.subTest(path.relative_to(self.root)):
                text = path.read_bytes()
                path.unlink()
                self.assertTrue(list(problems(self.root)))
                path.write_bytes(text)
        self.assertEqual(list(problems(self.root)), [])

    def test_misplaced_file_is_reported(self):
        domain = self.business / "業務領域/3_入場"
        for place in ("README.md", "電子チケット/README.md", "電子チケット/ユースケース/入場のユースケース.md", "ユースケース/入場のユースケース.md",
                      "業務領域/6_ROOM-ENTRY/README.md", f"{domain.relative_to(self.root)}/形式検証/_apalache-out/run.log",
                      f"{domain.relative_to(self.root)}/入口の重なり.qnt",
                      f"{domain.relative_to(self.root)}/入場.assets/使わない図.drawio.svg",
                      f"{domain.relative_to(self.root)}/会場.assets/エリアの配置.drawio.svg",
                      "電子チケット/業務連携/入場の業務知識.md"):
            with self.subTest(place):
                path = self.root / place
                made = [parent for parent in path.parents if not parent.exists()]
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text("", encoding="utf-8")
                self.assertTrue(list(problems(self.root)))
                path.unlink()
                for parent in made:
                    parent.rmdir()
        self.assertEqual(list(problems(self.root)), [])

    def test_name_and_id_must_match_the_division(self):
        for path, old, new in (
            (self.business / DIVISION, "`TICKET-ENTRY`", "`TICKET-ADMISSION`"),
            (self.business / "業務領域/3_入場/README.md", "# 入場", "# 会場への入場"),
            (self.business / "業務領域/3_入場/README.md", "業務領域ID: ", ""),
        ):
            with self.subTest(new):
                text = path.read_text(encoding="utf-8")
                self.assertIn(old, text)
                path.write_text(text.replace(old, new), encoding="utf-8")
                self.assertTrue(list(problems(self.root)))
                path.write_text(text, encoding="utf-8")
        domain = self.business / "業務領域/3_入場"
        for name in ("3_TICKET-ENTRY", "入場", "4_入場", "6_入場", "03_入場"):
            with self.subTest(name):
                moved = domain.rename(domain.with_name(name))
                self.assertTrue(list(problems(self.root)))
                moved.rename(domain)
        self.assertEqual(list(problems(self.root)), [])


if __name__ == "__main__":
    unittest.main()
