#!/usr/bin/env bash
# 利用者のテストケース・BDD 追跡を検査する処理と、Go の実行可能な見本を確かめる。
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../../.." && pwd)
TEST_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
PLUGIN="$ROOT/plugins/product-development/go-convention"
SKILL="$PLUGIN/skills/verify-in-go"
EXAMPLES="$TEST_DIR/examples"
TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/go-convention-validation.XXXXXX") || exit 2
TMP_ROOT=$(cd "$TMP_ROOT" && pwd -P) || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT
passed=0 failed=0
pass() { printf 'PASS: %s\n' "$1"; passed=$((passed + 1)); }
fail() { printf 'FAIL: %s\n' "$1"; failed=$((failed + 1)); }

if python3 - "$SKILL/assets/examples/domain-test.md" "$EXAMPLES" <<'PY'
from pathlib import Path
import sys

doc = Path(sys.argv[1]).read_text()
tests = sorted(Path(sys.argv[2]).glob("*/*_test.go"))
if not tests:
    raise SystemExit(1)
for path in tests:
    if "```go\n" + path.read_text() + "```" not in doc:
        print(f"domain-test.md に一致しない: {path}")
        raise SystemExit(1)
PY
then
  pass "domain-test.mdのテストコードはtests/examplesと一致"
else
  fail "domain-test.mdのテストコードがtests/examplesと不一致"
fi

CHECK_CASES="$SKILL/scripts/check-cases.py"
if python3 "$CHECK_CASES" "$EXAMPLES" >"$TMP_ROOT/check-cases.out" 2>&1; then
  pass "check-cases.py: tests/examplesはpackage {pkg}_test、ケース表のidとnameが空でなくディレクトリ内で一意"
else
  cat "$TMP_ROOT/check-cases.out"; fail "check-cases.py: tests/examples"
fi

# check-cases.py の負例と正例。lending_test.go を1点だけ変えた複製（または同じディレクトリに1ファイル足した複製）に対する終了コードと出力を見る
mutated_case() {
  local label=$1 key=$2 expect=$3 needle=${4:-} dir="$TMP_ROOT/mut-$2"
  mkdir -p "$dir"
  cp "$EXAMPLES/lending/lending_test.go" "$dir/lending_test.go"
  python3 - "$dir/lending_test.go" "$key" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
text = path.read_text()
loop_end = "\t\t\tassert.Equal(t, tt.wantDueDay, got.Due().Day())\n\t\t})\n\t}\n}\n"
sut_line = "\t\t\tborrower := lending.NewBorrower(lending.NewStanding(tt.lent, tt.overdue))\n"
edits = {
    "dup-id": ('"7c2e19"', '"BDD-LENDING-001"'),
    "dup-name": ('"2冊借りている利用者は3冊目を借りられる"', '"5冊借りている利用者は6冊目を借りられない"'),
    "empty-id": ('"7c2e19"', '""'),
    "package-comment": ("package lending_test\n", "package lending_test // external package\n"),
    "commented-test": ("func TestBorrowerBorrow(t *testing.T) {", "func TestBorrowerBorrow(t *testing.T) {\n/*"),
    "underscore-name": ("func TestBorrowerBorrow(", "func TestBorrower_Borrow("),
    "internal-package": ("package lending_test\n", "package lending\n"),
    "one-line-case": (
        '\t\t\tid:   "7c2e19",\n\t\t\tname: "2冊借りている利用者は3冊目を借りられる",\n',
        '\t\t\tid: "7c2e19", name: "2冊借りている利用者は3冊目を借りられる",\n',
    ),
    # 負例。別ファイルのテスト関数に同じ id があれば、ディレクトリ内の重複として拒む
    "dup-id-across-files": ("package lending_test\n", "package lending_test\n"),
    # 正例。Benchmark の本文に Test と同じ id/name があっても、Test に併合しない
    "benchmark-not-merged": (
        loop_end,
        loop_end
        + "\nfunc BenchmarkBorrower_Borrow(b *testing.B) {\n"
        "\tfixed := struct {\n\t\tid   string\n\t\tname string\n\t}{\n"
        '\t\tid:   "BDD-LENDING-001",\n\t\tname: "延滞の無い利用者が本を借りると貸出中の貸出が生まれる",\n\t}\n'
        "\t_ = fixed\n\tfor b.Loop() {\n\t}\n}\n",
    ),
    # 正例。被験体の構造体リテラルの id フィールドはケースではない
    "sut-id-ignored": (
        sut_line,
        "\t\t\tline := struct {\n\t\t\t\tid   string\n\t\t\t\tname string\n\t\t\t\tkind int\n\t\t\t}{\n"
        '\t\t\t\tid: "BDD-LENDING-001", name: "貸出", kind: 0,\n\t\t\t}\n\t\t\t_ = line\n' + sut_line,
    ),
    # 正例。name にエスケープした引用符があってもケースとして読む
    "escaped-quote-name": (
        '"2冊借りている利用者は3冊目を借りられる"',
        '"2冊借りている利用者は \\"3冊目\\" を借りられる"',
    ),
    # 正例。同じディレクトリに TestMain だけの main_test.go があっても、TestMain を Test* として扱わない
    "testmain-accepted": ("package lending_test\n", "package lending_test\n"),
    "input-only": (
        'tests := []struct',
        'inputs := []struct',
    ),
    "case-table-format": (
        'tests := []struct',
        'var scenarios = []struct',
    ),
    "no-description": ("\t\t\tdescription: `", "\t\t\tnote: `"),
    "partial-table": ("range tests", "range tests[:1]"),
    "unrelated-run-name": ('tt.id+" "+tt.name', '"case"'),
}
old, new = edits[sys.argv[2]]
if old not in text:
    raise SystemExit(f"変更の元になる文字列が無い: {sys.argv[2]}")
path.write_text(text.replace(old, new, 1))
if sys.argv[2] == "commented-test":
    text = path.read_text()
    assert text.endswith("}\n")
    path.write_text(text[:-2] + "*/\n}\n")
if sys.argv[2] == "dup-id-across-files":
    (path.parent / "other_test.go").write_text(
        "package lending_test\n\nimport \"testing\"\n\nfunc TestOther(t *testing.T) {\n"
        "\ttests := []struct {\n\t\tid          string\n\t\tname        string\n\t\tdescription string\n\t}{\n"
        "\t\t{\n\t\t\tid:   \"7c2e19\",\n\t\t\tname: \"別のファイルの別のケース\",\n"
        "\t\t\tdescription: `Given: 何かがある\nWhen: 何かをする\nThen: 何かが返る`,\n\t\t},\n\t}\n"
        "\tfor _, tt := range tests {\n\t\tt.Run(tt.id+\" \"+tt.name, func(t *testing.T) {})\n\t}\n}\n"
    )
if sys.argv[2] == "testmain-accepted":
    (path.parent / "main_test.go").write_text(
        "package lending_test\n\nimport (\n\t\"os\"\n\t\"testing\"\n)\n\n"
        "func TestMain(m *testing.M) {\n\tos.Exit(m.Run())\n}\n"
    )
if sys.argv[2] == "input-only":
    text = path.read_text().split("\tfor _, tt := range tests {")[0]
    path.write_text(text + "\tassert.NotEmpty(t, inputs)\n}\n")
if sys.argv[2] == "case-table-format":
    text = path.read_text().replace("range tests", "range scenarios")
    text = text.replace('tt.id+" "+tt.name', 'fmt.Sprintf("%s %s", tt.id, tt.name)')
    path.write_text(text.replace('import (\n', 'import (\n\t"fmt"\n', 1))
PY
  python3 "$CHECK_CASES" "$dir" >"$dir/out" 2>&1
  local code=$?
  case "$expect" in
    reject)
      if [ "$code" -ne 1 ]; then
        fail "check-cases.py が${label}を許可"
      elif [ -n "$needle" ] && ! rg -F "$needle" "$dir/out" >/dev/null; then
        cat "$dir/out"; fail "check-cases.py が${label}を別の理由で拒否"
      else
        pass "check-cases.py が${label}を拒否"
      fi
      ;;
    accept)
      if [ "$code" -eq 0 ]; then
        pass "check-cases.py が${label}を受理"
      else
        cat "$dir/out"; fail "check-cases.py が${label}を拒否"
      fi
      ;;
  esac
}
mutated_case "id重複" dup-id reject "ディレクトリ内で重複"
mutated_case "別ファイル間のid重複" dup-id-across-files reject "ディレクトリ内で重複"
mutated_case "name重複" dup-name reject "ディレクトリ内で重複"
mutated_case "空のid" empty-id reject "id が空"
mutated_case "package 宣言末尾のコメント" package-comment accept
mutated_case "すべてのケースがブロックコメントにあるテスト" commented-test reject "に id:"
mutated_case "名前に _ があるテスト関数" underscore-name reject "の名前に _ がある"
mutated_case "内部パッケージ" internal-package reject "_test でない"
mutated_case "同じ行に id と name があるケース" one-line-case accept
mutated_case "Testと同じidを持つBenchmark（併合しない）" benchmark-not-merged accept
mutated_case "被験体のidフィールド（ケースと見なさない）" sut-id-ignored accept
mutated_case "エスケープした引用符を含むname" escaped-quote-name accept
mutated_case "TestMainだけを持つmain_test.go（Test*として扱わない）" testmain-accepted accept
mutated_case "同じフィールドを持つ入力データしか無いテスト" input-only reject "に id:"
mutated_case "description の無いケース" no-description reject "description の文字列リテラルが無い"
mutated_case "表の一部だけを走らせるテスト" partial-table reject "に id:"
mutated_case "ケースの名前を使わないサブテスト" unrelated-run-name reject "に id:"
mutated_case "変数宣言とサブテスト名の組み立て方を変えたケース表" case-table-format accept

# check-bdd-coverage.py（repository 全体の BDD の追跡）: tests/bdd-coverage を正例に、1 点だけ変えた複製を反例・境界例にする
BDD_CHECK="$SKILL/scripts/check-bdd-coverage.py"
BDD_FIXTURE="$TEST_DIR/bdd-coverage"
BDD_DOC="docs/lending/業務知識.md"
if python3 "$BDD_CHECK" "$BDD_FIXTURE" "$BDD_DOC" >"$TMP_ROOT/bdd.out" 2>&1; then
  pass "check-bdd-coverage.py: 資料の各 BDD が宣言した資料のテストの id: か列挙にちょうど 1 回現れる"
else
  cat "$TMP_ROOT/bdd.out"; fail "check-bdd-coverage.py: tests/bdd-coverage"
fi
if python3 "$BDD_CHECK" "$EXAMPLES" "$BDD_DOC" >"$TMP_ROOT/bdd-examples.out" 2>&1; then
  pass "check-bdd-coverage.py: 実行可能な見本をモジュールのルートから照合"
else
  cat "$TMP_ROOT/bdd-examples.out"
  fail "check-bdd-coverage.py: 実行可能な見本"
fi
bdd_mutated() {
  local label=$1 key=$2 expect=$3 needle=${4:-} dir="$TMP_ROOT/bdd-$2"
  rm -rf "$dir"; cp -R "$BDD_FIXTURE" "$dir"
  python3 - "$dir" "$key" <<'PY'
from pathlib import Path
import re
import sys
root, key = Path(sys.argv[1]), sys.argv[2]
domain = root / "lending/loan/domain/borrower_test.go"
usecase = root / "lending/loan/usecase/mark_overdue_test.go"
def edit(path, old, new):
    text = path.read_text()
    if old not in text:
        raise SystemExit(f"変更の元になる文字列が無い: {key}")
    path.write_text(text.replace(old, new, 1))
if key == "duplicate-across-packages":
    edit(usecase, '"5d2a90"', '"BDD-LENDING-001"')
elif key == "missing":
    edit(domain, '"BDD-LENDING-003"', '"9e41b7"')
elif key == "commented-case":
    edit(domain, '{\n\t\t\tid:   "BDD-LENDING-003"', '/* {\n\t\t\tid:   "BDD-LENDING-003"')
    edit(domain, 'Then: 貸出は生まれない`,\n\t\t},', 'Then: 貸出は生まれない`,\n\t\t}, */')
elif key == "benchmark":
    domain.write_text(domain.read_text() + """
func BenchmarkBorrow(b *testing.B) {
    tests := []struct { id, name, description string }{
        {
            id: "BDD-LENDING-003",
            name: "ベンチマーク",
            description: "測定用",
        },
    }
    _ = tests
}
""")
elif key == "raw-string":
    domain.write_text(domain.read_text() + """
const sample = `
            id: "BDD-LENDING-003",
            name: "表示例",
// BDD の資料: fictitious.md
`
""")
elif key == "fenced-example":
    doc = root / "docs/lending/業務知識.md"
    doc.write_text(doc.read_text() + "\n~~~~markdown\n## [BDD-LENDING-999] 記述例\n~~~\n~~~~\n")
elif key == "invalid-heading":
    doc = root / "docs/lending/業務知識.md"
    doc.write_text(doc.read_text() + "\n## [BDD-LENDING-04] 桁不足\n")
elif key == "missing-heading-separator":
    doc = root / "docs/lending/業務知識.md"
    doc.write_text(doc.read_text() + "\n## [BDD001] 区切りの無い見出し\n")
elif key == "heading-format":
    doc = root / "docs/lending/業務知識.md"
    edit(doc, "## [BDD-LENDING-001] 延滞の無い利用者が本を借りると貸出中の貸出が生まれる",
         "###   [BDD-LENDING-001]\t延滞の無い利用者が本を借りると貸出中の貸出が生まれる ###")
elif key == "input-only":
    edit(domain, "tests := []struct", "inputs := []struct")
    text = domain.read_text().split("\tfor _, tt := range tests {")[0]
    domain.write_text(text + "\tif len(inputs) == 0 {\n\t\tt.Fatal(\"empty input\")\n\t}\n}\n")
elif key == "case-table-format":
    edit(domain, "tests := []struct", "var scenarios = []struct")
    edit(domain, "range tests", "range scenarios")
elif key in ("other-form", "other-form-missing", "other-form-title", "other-form-description", "other-form-duplicate"):
    # 行の型に名前を付け、配列を添字で引き、ID の項目名を変え、name だけを t.Run に渡す
    text = domain.read_text()
    start, end = text.index("tests := []struct {"), text.index("\n\t}{\n")
    row = text[start:end].replace("tests := []struct {", "type scenario struct {").replace("\t\tid ", "\t\tscenarioID ")
    text = text[:start] + row + "\n\t}\n\ttests := [...]scenario{\n" + text[end + len("\n\t}{\n"):]
    text = re.sub(r'\bid:(\s+)"(BDD-[^"]+)"', r'scenarioID:\1"[\2]"', text)
    text = re.sub(r'\bid:(\s+)"', r'scenarioID:\1"', text)
    text = text.replace("for _, tt := range tests {", "for i := range tests {\n\t\ttt := &tests[i]")
    domain.write_text(re.sub(r"t\.Run\([^,]+,", "t.Run(tt.name,", text))
    if key == "other-form-missing":
        edit(domain, '"[BDD-LENDING-003]"', '"9e41b7"')
    elif key == "other-form-title":
        edit(domain, '"5冊借りている利用者は6冊目を借りられない"', '"6冊目を借りられる"')
    elif key == "other-form-description":
        edit(domain, "Then: 貸出は生まれない", "Then: 貸出が生まれる")
    elif key == "other-form-duplicate":
        edit(usecase, '"5d2a90"', '"BDD-LENDING-001"')
elif key == "changed-title":
    edit(domain, 'name: "5冊借りている利用者は6冊目を借りられない"', 'name: "6冊目を借りられる"')
elif key == "changed-description":
    edit(domain, "Then: 貸出は生まれない", "Then: 貸出が生まれる")
elif key in ("reason", "reason-dropped", "reason-changed", "reason-as-note"):
    # 資料の BDD に単独の Reason: を付け、テストの側の転記のしかたを変える
    doc = root / "docs/lending/業務知識.md"
    reason = "\n  Reason: 借りられる上限は5冊で、利用者Aの5冊は上限に達している"
    edit(doc, "Then: 貸出は生まれない", "Then: 貸出は生まれない" + reason)
    copied = {
        "reason": reason,
        "reason-dropped": "",
        "reason-changed": reason.replace("上限は5冊", "上限は6冊"),
        "reason-as-note": reason.replace("Reason:", "NOTE:"),
    }[key]
    edit(domain, "Then: 貸出は生まれない", "Then: 貸出は生まれない" + copied)
elif key == "no-declaration":
    edit(domain, "// BDD の資料: docs/lending/業務知識.md\n", "")
elif key == "unknown-id":
    edit(domain, '"BDD-LENDING-003"', '"BDD-LENDING-099"')
elif key == "unowned-listed":
    edit(domain, '"BDD-LENDING-003"', '"9e41b7"')
    domain.write_text(domain.read_text() + "\n// どのテストも担わない BDD:\n// BDD-LENDING-003 上限は物理設計の制約が守り、どの Go のテストでも再現しない\n")
elif key == "unowned-without-reason":
    edit(domain, '"BDD-LENDING-003"', '"9e41b7"')
    domain.write_text(domain.read_text() + "\n// どのテストも担わない BDD:\n// BDD-LENDING-003\n")
elif key == "unowned-not-last":
    edit(domain, '"BDD-LENDING-003"', '"9e41b7"')
    domain.write_text(domain.read_text() + "\n// どのテストも担わない BDD:\n// BDD-LENDING-003 理由\n\nfunc TestLater(t *testing.T) {}\n")
elif key == "short-id":
    edit(usecase, '"BDD-LENDING-004"', '"BDD-LENDING-04"')
elif key == "prefixed-id":
    doc = root / "docs/lending/業務知識.md"
    edit(doc, "[BDD-LENDING-004]", "[BDD-OUT-004]")
    edit(usecase, '"BDD-LENDING-004"', '"BDD-OUT-004"')
elif key == "both-id-and-list":
    domain.write_text(domain.read_text() + "\n// どのテストも担わない BDD:\n// BDD-LENDING-003 理由\n")
PY
  python3 "$BDD_CHECK" "$dir" "$BDD_DOC" >"$dir.out" 2>&1
  local code=$?
  if [ "$expect" = accept ]; then
    [ "$code" -eq 0 ] && pass "check-bdd-coverage.py が${label}を受理" || { cat "$dir.out"; fail "check-bdd-coverage.py が${label}を拒否"; }
  elif [ "$code" -ne 1 ]; then
    cat "$dir.out"; fail "check-bdd-coverage.py が${label}を拒否しない（終了コード ${code}）"
  elif [ -n "$needle" ] && ! rg -F "$needle" "$dir.out" >/dev/null; then
    cat "$dir.out"; fail "check-bdd-coverage.py が${label}を別の理由で拒否"
  else
    pass "check-bdd-coverage.py が${label}を拒否"
  fi
}
bdd_mutated "別の package の同じ BDD（主に担うテストが二つ）" duplicate-across-packages reject "か所に現れる"
bdd_mutated "どこにも現れない BDD" missing reject "どのテストの id: にも"
bdd_mutated "ブロックコメントにあるケース" commented-case reject "どのテストの id: にも"
bdd_mutated "Benchmark の同じ BDD ID" benchmark accept
bdd_mutated "文字列中の BDD ID と資料宣言" raw-string accept
bdd_mutated "コードブロック内の BDD 見出し" fenced-example accept
bdd_mutated "桁不足の BDD 見出し" invalid-heading reject "BDD 見出しの形式"
bdd_mutated "区切りを欠く BDD 見出し" missing-heading-separator reject "BDD 見出しの形式"
bdd_mutated "見出しの深さと空白だけが異なる BDD" heading-format accept
bdd_mutated "ケース表と同じフィールドを持つ入力データのみの BDD" input-only reject "どのテストの id: にも"
bdd_mutated "変数宣言を変えたケース表の BDD" case-table-format accept
bdd_mutated "型名、配列、添字、別の ID の項目名、name だけのサブテスト名で書いた表" other-form accept
bdd_mutated "別の書き方の表に無い BDD" other-form-missing reject "どのテストの id: にも"
bdd_mutated "別の書き方の表で変えたケース名" other-form-title reject "name が資料と一致しない"
bdd_mutated "別の書き方の表で変えた結果" other-form-description reject "description が資料と一致しない"
bdd_mutated "別の書き方の表と別の package の同じ BDD" other-form-duplicate reject "か所に現れる"
bdd_mutated "資料から変えたケース名" changed-title reject "name が資料と一致しない"
bdd_mutated "資料から変えた結果の記述" changed-description reject "description が資料と一致しない"
bdd_mutated "単独の Reason: を転記した BDD" reason accept
bdd_mutated "Reason: を転記していない BDD" reason-dropped reject "description が資料と一致しない"
bdd_mutated "Reason: の文を変えた BDD" reason-changed reject "description が資料と一致しない"
bdd_mutated "Reason: を NOTE: に変えた BDD" reason-as-note reject "description が資料と一致しない"
bdd_mutated "資料の宣言の無いファイル" no-declaration reject "宣言が 0 個"
bdd_mutated "資料に無い ID" unknown-id reject "見出しに無い"
bdd_mutated "id と列挙の両方に現れる BDD" both-id-and-list reject "か所に現れる"
bdd_mutated "理由の無い列挙" unowned-without-reason reject "理由が無い"
bdd_mutated "最後に無い列挙" unowned-not-last reject "ファイルの最後に置く"
bdd_mutated "別の英大文字の種別を付けた ID" prefixed-id accept
bdd_mutated "番号の桁が不足した ID" short-id reject "の形でない"
bdd_mutated "どのテストも担わない BDD の列挙（境界例）" unowned-listed accept

# 止めた BDD の一覧（--stopped）。BDD-LENDING-003 をどのテストにも載せない複製と、載せたままの複製に、一覧の一行を与える
bdd_stopped() {
  local label=$1 key=$2 covered=$3 line=$4 expect=$5 needle=${6:-} dir="$TMP_ROOT/bdd-stopped-$2"
  rm -rf "$dir"; cp -R "$BDD_FIXTURE" "$dir"
  if [ "$covered" = no ]; then
    python3 - "$dir/lending/loan/domain/borrower_test.go" <<'PY'
from pathlib import Path
import sys
path = Path(sys.argv[1])
text = path.read_text()
if '"BDD-LENDING-003"' not in text:
    raise SystemExit("変更の元になる文字列が無い: BDD-LENDING-003")
path.write_text(text.replace('"BDD-LENDING-003"', '"9e41b7"', 1))
PY
  fi
  printf '# 止めた BDD\n%s\n' "$line" >"$dir/stopped.txt"
  python3 "$BDD_CHECK" --stopped stopped.txt "$dir" "$BDD_DOC" >"$dir.out" 2>&1
  local code=$?
  if [ "$expect" = accept ]; then
    if [ "$code" -eq 0 ] && rg -F "止めた BDD: $BDD_DOC の BDD-LENDING-003" "$dir.out" >/dev/null; then
      pass "check-bdd-coverage.py が${label}を受理し、止めた BDD として出す"
    else
      cat "$dir.out"; fail "check-bdd-coverage.py が${label}を受理しない"
    fi
  elif [ "$code" -ne 1 ]; then
    cat "$dir.out"; fail "check-bdd-coverage.py が${label}を拒否しない（終了コード ${code}）"
  elif ! rg -F "$needle" "$dir.out" >/dev/null; then
    cat "$dir.out"; fail "check-bdd-coverage.py が${label}を別の理由で拒否"
  else
    pass "check-bdd-coverage.py が${label}を拒否"
  fi
}
bdd_stopped "理由付きで止めた BDD（境界例）" stopped-with-reason no "$BDD_DOC BDD-LENDING-003 物理設計に守り方の指定が無いので止め、物理設計の資料へ返した" accept
bdd_stopped "理由の無い止めた BDD" stopped-without-reason no "$BDD_DOC BDD-LENDING-003" reject "理由が無い"
bdd_stopped "資料に無い止めた BDD" stopped-unknown-id no "$BDD_DOC BDD-LENDING-099 理由" reject "見出しに無い"
bdd_stopped "引数に無い資料の止めた BDD" stopped-unknown-doc no "docs/other.md BDD-LENDING-003 理由" reject "引数の資料に無い"
bdd_stopped "止めたのにテストが名乗る BDD" stopped-but-covered yes "$BDD_DOC BDD-LENDING-003 理由" reject "テストに現れる"

if [ -z "$(cd "$EXAMPLES" && gofmt -l .)" ]; then
  pass "tests/examples gofmt -l が空"
else
  (cd "$EXAMPLES" && gofmt -l .); fail "tests/examples gofmt -l が空でない"
fi
if (cd "$EXAMPLES" && go vet ./... >"$TMP_ROOT/vet.out" 2>&1); then
  pass "tests/examples go vet"
else
  cat "$TMP_ROOT/vet.out"; fail "tests/examples go vet"
fi
if (cd "$EXAMPLES" && go test -shuffle=on -count=1 ./... >"$TMP_ROOT/test.out" 2>&1); then
  pass "tests/examples go test -shuffle=on（テスト関数間の順序依存は見つからなかった）"
else
  cat "$TMP_ROOT/test.out"; fail "tests/examples go test -shuffle=on"
fi
# 見本は、同じ plugin の lint の設定でそのまま通らなければならない。設定の基準は implement-in-go の tooling.md の一か所で、ここへ転記しない
LINT_DIR="$TMP_ROOT/lint-examples"
cp -R "$EXAMPLES" "$LINT_DIR"
if python3 - "$PLUGIN/skills/implement-in-go/references/code/tooling.md" "$LINT_DIR/.golangci.yml" <<'PY'
from pathlib import Path
import re
import sys

text = Path(sys.argv[1]).read_text()
blocks = re.findall(r"```yaml\n(.*?)```", text, re.S)
if len(blocks) != 1:
  raise SystemExit(f"tooling.md の yaml のブロックが {len(blocks)} 個ある（ちょうど 1 個）")
Path(sys.argv[2]).write_text(blocks[0].replace("example.com/library", "example.com/go-test-convention/examples"))
PY
then
  if (cd "$LINT_DIR" && golangci-lint run ./... >"$TMP_ROOT/lint.out" 2>&1); then
    pass "tests/examples が tooling.md の golangci-lint の設定で通る"
  else
    cat "$TMP_ROOT/lint.out"; fail "tests/examples が tooling.md の golangci-lint の設定で通らない"
  fi
else
  fail "tooling.md から golangci-lint の設定を取り出せない"
fi

printf '\nGo convention: %d passed, %d failed\n' "$passed" "$failed"
[ "$failed" -eq 0 ]
