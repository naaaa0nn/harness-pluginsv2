"""見本が、ほかの plugin の見本の決まりを名前で指すときに、その決まりが実在することを確かめる。"""
import re
from pathlib import Path

PLUGINS = Path(__file__).resolve().parents[4] / "plugins"
CORE = PLUGINS / "business-core/internal/worked-examples/examples"
EXPERIENCE = PLUGINS / "user-experience/internal/worked-examples/examples"
BDD = re.compile(r"BDD-[A-Z]+(?:-[A-Z]+)*-[0-9]+")
RESULT = re.compile(r"「(結果[0-9]+\u3000[^」]+)」（([^（）]+の業務の目的)）")


def headings(text):
    return {line.lstrip("#").strip() for line in text.splitlines() if re.match(r"#{1,6} ", line)}


def reference_problems(business, *sources):
    """business の資料が名前で指す BDD と業務の結果が、sources にある同じ事業の見本に無ければ挙げる。"""
    for source in sources:
        if not (source / business.name).is_dir():
            yield f"{source}: 同じ事業の見本が無い: {business.name}"
    known = {path: headings(path.read_text(encoding="utf-8")) for source in sources for path in (source / business.name).rglob("*.md")}
    documents = {path: path.read_text(encoding="utf-8") for path in business.rglob("*.md")}
    titles = set().union(*known.values(), *(headings(text) for text in documents.values()))
    identifiers = {match[0] for title in titles if (match := BDD.match(title.lstrip("[")))}
    for path, text in sorted(documents.items()):
        for identifier in sorted(set(BDD.findall(text)) - identifiers):
            yield f"{path}: 指している BDD が無い: {identifier}"
        for title, source in RESULT.findall(text):
            if not any(document.name == f"{source}.md" and title in found for document, found in known.items()):
                yield f"{path}: 指している業務の結果が無い: {source} の「{title}」"
