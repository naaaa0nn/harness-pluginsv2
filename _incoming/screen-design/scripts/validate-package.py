#!/usr/bin/env python3
"""screen-design の入口と内部 skill に固有の構造を検査する。配置と manifest は harness-tools の validate-plugin-repository.py が判定するので、ここでは見ない。

基準資料: package の SKILL.md と Markdown
入力: 絶対パスで渡された repository。frontmatter の YAML は mikefarah/yq v4 で読む
合格述語:
  1. 各 SKILL.md の frontmatter が閉じていて、description が空でない。SKILL.md に shell のコードブロックが無い
  2. SKILL.md が `python3 scripts/<名前>` で示す script は、その SKILL.md のディレクトリの scripts/ に実在する
  3. SKILL.md に、ほかの skill のディレクトリへのパス（skills/、internal/）を書かない
  4. package の Markdown の相対リンクは、package の中の実在するファイルを指す
失敗時の診断: 違反したファイルと理由
正例: この repository の配布物そのもの
反例: test-package.py の負例（description の欠落、shell のコードブロック、無い script、ほかの skill へのパス、切れたリンク）
意味評価として残す範囲: 画面の骨組みと UX の資料の持ち主の分け方、止まる基準、ほかの入口との境界、図の描き方の妥当さ
"""
import argparse
import json
from pathlib import Path
import re
import subprocess
import sys

PACKAGE = 'plugins/screen-design'


def require(condition, path, message):
    if not condition:
        raise ValueError(f'{path}: {message}')


def yaml_value(text, path):
    result = subprocess.run(['yq', '-o=json', '.', '-'], input=text,
                            text=True, capture_output=True, check=False)
    require(result.returncode == 0, path, 'invalid YAML: ' + result.stderr.strip())
    return json.loads(result.stdout)


def validate(root):
    package = root / PACKAGE
    skills = sorted(package.glob('skills/*/SKILL.md')) + sorted(package.glob('internal/*/SKILL.md'))
    require(bool(skills), package, 'SKILL.md が無い')
    for path in skills:
        text = path.read_text()
        match = re.match(r'\A---\n(.*?)\n---(?:\n|$)', text, re.S)
        require(match is not None, path, 'frontmatter missing')
        metadata = yaml_value(match.group(1), path)
        require(isinstance(metadata, dict) and isinstance(metadata.get('description'), str) and bool(metadata['description']), path, 'description missing')
        require(not re.search(r'^```(?:bash|sh|shell|zsh)\b', text, re.M), path, 'shell block forbidden')
        for script in re.findall(r'python3 scripts/([\w.-]+)', text):
            require((path.parent / 'scripts' / script).is_file(), path, f'script missing: scripts/{script}')
        require(not re.search(r'(?:skills|internal)/[\w-]+/', text), path, 'ほかの skill のディレクトリへのパスを書かない')
    for path in package.rglob('*.md'):
        text = path.read_text()
        for link in re.findall(r'\[[^\]]*\]\(([^)]+)\)', text):
            if '://' in link or link.startswith('#'):
                continue
            target = (path.parent / link.split('#', 1)[0]).resolve()
            require(target.is_relative_to(package.resolve()) and target.is_file(), path, f'link missing or outside package: {link}')


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('repository', type=Path)
    args = parser.parse_args()
    try:
        require(args.repository.is_absolute(), args.repository, 'absolute repository required')
        validate(args.repository)
    except (ValueError, OSError, KeyError, TypeError, AttributeError) as error:
        print(f'FAIL: {error}', file=sys.stderr)
        return 1
    print(f'Package structure: passed ({args.repository})')
    return 0


if __name__ == '__main__':
    sys.exit(main())
