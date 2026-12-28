# 例：図書館の延滞の一覧

延滞一覧を取得する Query の例。テーブルと列は対象の資料から取る。

## 破損行を一覧から除く場合

個別修復が必要なため、復元に失敗した変換は `ErrStoredLoanCorrupted.WithDetails(errors.Details{TargetKey: "loan_id", TargetID: row.LoanID.String(), FailedStep: "restore_loan"})` を返す。

```go
for _, row := range rows {
	item, err := loanRowToSummary(row)
	if err != nil {
		if !errors.Is(err, ErrStoredLoanCorrupted) {
			return nil, err
		}
		attrs := log.ErrorAttrs(err)
		q.logger.LogAttrs(ctx, slog.LevelError, "保存値の壊れた貸出を一覧から除いた", attrs...)
		continue
	}
	items = append(items, item)
}
```

## 返してはいけない行

延滞の一覧は、指定の利用者の未返却の貸出のうち、返却期限が基準日より前の行を返す。

共通の Before は持ち主の書き込み経路で作る。利用者だけが違う延滞、同じ利用者が延滞後に返した貸出、期限が基準日ちょうどの貸出、全条件の対象外の貸出を置く。

閾値の反例は取得しない側の最も近い値（「基準日以前」なら翌日）にし、取得する側の境界値は対応するケースの Given に置く。

条件を一つ外してもテストが通るなら、反例の行が足りるか、その条件が結果を変えるかを確認する。例えば貸出中の状態と返却日時の空欄が同じ事実を表すなら、両方を独立して検証する必要はない。

## 並びとページ

期待と同じ順で行を入れると、`ORDER BY` の漏れをテストで見つけにくい。同順位の順序が曖昧なら、ページ間で重複や抜けが起きる。

期限の古い順、同じ期限なら貸出 ID 順の例では、新しい期限を先に書き込み、同じ期限の二行も置く。二行ずつ返す場合は、三行目が次ページの先頭になる境界の前後を試す。二行目が破損行なら、走査した二行目までカーソルを進め、次のページを三行目から返す。
