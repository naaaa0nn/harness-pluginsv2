"""検証用の題材から、一つの plugin の資料だけを、事業を並べた形で取り出す部品。

題材は shared/validation-cases/<事業>/<plugin>/ にある。検査は、一つの plugin の資料が <事業>/ の下に並ぶ形を読むので、
その形の複製を一時ディレクトリに作る。複製は、テストが終わると消える。
"""

import atexit
import shutil
import tempfile
from pathlib import Path

CASES = Path(__file__).resolve().parents[2] / "validation-cases"


def staged(plugin):
    """どの事業にも plugin の資料があるものとしてコピーする。欠けていれば、コピーするときに落ちる。"""
    work = tempfile.mkdtemp()
    atexit.register(shutil.rmtree, work)
    root = Path(work).resolve() / "examples"
    for case in sorted(path for path in CASES.iterdir() if path.is_dir()):
        shutil.copytree(case / plugin, root / case.name)
    return root
