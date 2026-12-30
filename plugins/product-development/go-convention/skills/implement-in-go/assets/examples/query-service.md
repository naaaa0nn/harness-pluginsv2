# 例：図書館の延滞の一覧を読み、返してはいけない行で確かめる

延滞一覧を取得する Query の例。テーブルと列は対象の資料から取る。

## ctx のトランザクションで読む

```go
func (q *LoanQuery) CountActive(ctx context.Context, user vo.UserID) (int, error) {
	executor, err := rdb.ExecutorFromContext(ctx)
	if err != nil {
		return 0, err
	}
	count, err := sqlcgen.New(executor).CountActiveLoans(ctx, rdb.UUIDColumn(user.Value()))
	if err != nil {
		return 0, rdb.Translate(ctx, err, nil)
	}
	return int(count), nil
}
```

## 破損行を一覧から除く場合

保存値から貸出を復元できなかった行は個別に修復する必要があるため、変換関数は `errors.With(errors.Stored(err, "restore_loan"), "loan_id", row.LoanID.String())` を返す。除外した行は人が保存値を直すまで一覧に戻らないので、ログレベルを決める `f.Level` に `failure.GaveUp` を渡す。

```go
for _, row := range rows {
	item, err := loanRowToSummary(row)
	if err != nil {
		if !errors.Is(err, errors.ErrStoredValue) {
			return nil, err
		}
		f := failure.Of(err)
		q.logger.LogAttrs(ctx, f.Level(failure.GaveUp), "保存値の壊れた貸出を一覧から除いた", f.Attrs()...)
		continue
	}
	items = append(items, item)
}
```

## 返してはいけない行

延滞の一覧は、指定の利用者の `active_loan` と `loan_overdue` を `loan_id` で結合して返す。共通の Before で使う行は、各行の保存を担う本番の書き込み経路で作る。

| 条件 | 置く行 | この例 |
|---|---|---|
| 絞り込み | その条件だけを外れる行 | 利用者だけが違う延滞、延滞した後に返した貸出 |
| 記録の有無 | 判定に使う記録だけが無い行 | 期限を過ぎても延滞が記録されていない未返却の貸出 |
| 値の組で決まる区分（年と月など） | 値を一つだけ変えた行 | この例には無い。月別なら、隣の月と、前年の同じ月 |
| どの条件にも当たらない主体 | 対象外の利用者の行 | 別の利用者の、期限前の貸出 |

- 返る側の境界の値は共通の Before に置かず、対応するケースの Given に置く。
- 業務で起こりえて、混ざれば結果が変わる値にする。合計なら 0 でない値、最大の一件ならどのケースよりも大きい値、件数の上限があるなら上限の内側に並ぶ値である。
- 共通の行の値と識別子は、各ケースの Given と重ねない。

条件を外しても落ちなければ、行が足りないか、その条件が結果を変えないかを調べる。例えば、貸出中の状態と、返却の記録が無いことが同じ事実なら、両方を独立して検証する必要は無い。

## 並びとページ

期待と同じ順で行を入れると、`ORDER BY` が抜けても、書き込み順と偶然一致してテストが通る。

期限の古い順、同じ期限なら貸出 ID 順の例では、新しい期限を先に書き込み、同じ期限の二行も置く。二行ずつ返す場合は、同じ期限の行が境界をまたいでも、重複と抜けが無いことを確かめる。二行目が破損行なら、走査した二行目までカーソルを進め、次のページを三行目から返す。空の結果と、行が無い時の集計も試す。
