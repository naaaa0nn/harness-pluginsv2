# 例：同時の貸出を記録し、形式モデルに照らす

書き方の決まりは[実行記録をモデルに照らす](../../references/model-based-testing.md#同時に動かした実行の記録をモデルに照らす)にある。

この例では、上限が二冊の借り手が一冊を借りた後、二台の端末から同時に一冊ずつ借りる。例の守りは、借り手の行のロックである。`version` の条件で守るなら、`record` に競合の理由を足し、モデルにも競合で断る一手を足す。

次の四つは、対象の repository に合わせて用意する。

- `openLending` は、ほかのテストと共有しない空の保存先で貸出を組み立てる。
- `PauseAfterRead` は、指定した蔵書の貸出を、読み取りの直後で止める。到達を知らせる channel と、続行させる channel を返す。
- `WaitReadOrBlocked` は、指定した蔵書の貸出が、読み取りを終えるかロック待ちになるまで期限つきで待つ。止め方とロック待ちの確かめ方は[割り込みの順を決める部品](../../references/concurrency-tests.md#割り込みの順を決める部品)に従う。
- `HeldItems` は、確定した行を別の接続で読み直す。

```go
package lending_test

import (
	"bytes"
	"errors"
	"os"
	"path/filepath"
	"sync"
	"sync/atomic"
	"testing"
	"text/template"

	"github.com/stretchr/testify/require"

	"example.com/library/lending"
)

type recordedOperation struct {
	ID, Item       int
	Op, Reason     string
	Started, Ended int64
}

// operationRecorder は、操作の開始と終了に、共通の一つの通し番号を付ける。
type operationRecorder struct {
	sequence   atomic.Int64
	mu         sync.Mutex
	operations []recordedOperation
}

func (r *operationRecorder) record(t *testing.T, op string, item int, call func() error) {
	t.Helper()
	started := r.sequence.Add(1)
	err := call()
	ended := r.sequence.Add(1)

	var reason string
	switch {
	case err == nil:
	case errors.Is(err, lending.ErrAlreadyBorrowed):
		reason = "already_borrowed"
	case errors.Is(err, lending.ErrLoanLimitReached):
		reason = "loan_limit_reached"
	default:
		t.Errorf("%s %d。業務の結果でないエラー: %v", op, item, err)
		return
	}

	r.mu.Lock()
	defer r.mu.Unlock()
	r.operations = append(r.operations, recordedOperation{
		ID: len(r.operations) + 1, Item: item, Op: op, Reason: reason, Started: started, Ended: ended,
	})
}

// overlaps は、実行の時間が重なった操作の組を数える。
func (r *operationRecorder) overlaps() int {
	count := 0
	for i, a := range r.operations {
		for _, b := range r.operations[i+1:] {
			if a.Started < b.Ended && b.Started < a.Ended {
				count++
			}
		}
	}
	return count
}

func TestBorrowRecorded(t *testing.T) {
	t.Parallel()
	t.Run("5e81c4 同時の貸出を記録する", func(t *testing.T) {
		t.Parallel()
		service := openLending(t)
		var recorder operationRecorder
		recorder.record(t, "Borrow", 1, func() error { return service.Borrow(t.Context(), 1) })

		// 一台目を読み取りの直後で止め、二台目を始める。二台目が読み終えるか、ロック待ちになったら、一台目を進める。
		firstRead, release := service.PauseAfterRead(2)
		var finished sync.WaitGroup
		finished.Go(func() {
			recorder.record(t, "Borrow", 2, func() error { return service.Borrow(t.Context(), 2) })
		})
		<-firstRead
		finished.Go(func() {
			recorder.record(t, "Borrow", 3, func() error { return service.Borrow(t.Context(), 3) })
		})
		service.WaitReadOrBlocked(t, 3)
		close(release)
		finished.Wait()
		require.Len(t, recorder.operations, 3)
		require.Positive(t, recorder.overlaps(), "操作が一度も重なっていない")

		source, err := os.ReadFile("testdata/observed.qnt.tmpl")
		require.NoError(t, err)
		observed, err := template.New("observed").Parse(string(source))
		require.NoError(t, err)
		var out bytes.Buffer
		require.NoError(t, observed.Execute(&out, map[string]any{
			"Operations": recorder.operations,
			"Held":       service.HeldItems(t.Context()),
		}))
		path := filepath.Join(t.ArtifactDir(), "observed.qnt")
		require.NoError(t, os.WriteFile(path, out.Bytes(), 0o600))
	})
}
```

`testdata/observed.qnt.tmpl` は、記録を Quint に変換する。照らすモデルは module 名を `lending` とし、変数は `held`（借りている蔵書）と `reason`（拒否理由。受理なら空）、action は `init`、`borrow`、`giveBack` を持つ。断る操作も、`held` を変えずに `reason` を更新する一手として表す。別の形のモデルなら、テンプレートの `replay`、`stay`、`unexplained` を合わせる。

```text
module observed {
  import lending.* from "./lending"
  type Event = { id: int, op: str, item: int, reason: str, started: int, ended: int }
  pure val events: Set[Event] = Set(
{{- range $i, $e := .Operations}}{{if $i}},{{end}}
    { id: {{$e.ID}}, op: "{{$e.Op}}", item: {{$e.Item}}, reason: "{{$e.Reason}}", started: {{$e.Started}}, ended: {{$e.Ended}} }
{{- end}})
  pure val finalHeld = Set({{range $i, $n := .Held}}{{if $i}}, {{end}}{{$n}}{{end}})
  var done: Set[int]
  var observed: str

  action start = all { init, done' = Set(), observed' = "" }
  action replay = {
    nondet e = oneOf(events)
    all {
      reason == observed,
      not(e.id.in(done)),
      events.forall(p => p.ended < e.started implies p.id.in(done)),
      if (e.op == "Borrow") borrow(e.item) else giveBack(e.item),
      done' = done.union(Set(e.id)),
      observed' = e.reason,
    }
  }
  action stay = all { held' = held, reason' = reason, done' = done, observed' = observed }
  action step = any { replay, stay }
  val unexplained = not(done.size() == events.size() and reason == observed and held == finalHeld)
}
```

次のスクリプトは、テストを動かし、できた記録を一つずつモデルに照らす。引数は、モデルのファイルとテストの package である。終了コードは、すべて説明できたら 0、説明できない記録があれば 3、照合できない記録があるか記録が無ければ 2 とする。競合のテスト自体が落ちたら、`go test` の終了コードで終わる。

```bash
#!/usr/bin/env bash
set -euo pipefail
model=$1 package=$2
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

go test -race -count=1 -run 'Recorded$' -artifacts -outputdir "$work" "$package"
cp "$model" "$work/lending.qnt"

# 同時に走る別の照合と、ポートを分ける。
endpoint="localhost:$((20000 + RANDOM % 20000))"
number=0 unexplained=0 broken=0
while IFS= read -r record; do
  number=$((number + 1))
  cp "$record" "$work/observed.qnt"
  rm -f "$work/explained.itf.json"
  steps=$(grep -c '{ id: [0-9]' "$work/observed.qnt")
  code=0
  (cd "$work" && quint verify observed.qnt --main=observed --init=start --step=step \
    --invariant=unexplained --max-steps="$steps" --out-itf=explained.itf.json \
    --server-endpoint="$endpoint" >verify.log 2>&1) || code=$?
  if [ "$code" -eq 1 ] && [ -s "$work/explained.itf.json" ]; then
    echo "説明できる：記録 $number"
  elif [ "$code" -eq 0 ]; then
    unexplained=$((unexplained + 1))
    echo "説明できない：記録 $number"
    cat "$work/observed.qnt"
  else
    broken=$((broken + 1))
    echo "照合できない：記録 $number"
    cat "$work/verify.log"
  fi
done < <(find "$work/_artifacts" -name observed.qnt)

if [ "$unexplained" -gt 0 ]; then
  exit 3
fi
if [ "$number" -eq 0 ] || [ "$broken" -gt 0 ]; then
  echo "記録 $number 件のうち、照合できない記録が $broken 件ある"
  exit 2
fi
```
