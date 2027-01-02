-- name: LockMember :one
-- FOR UPDATE にすると、遅れた返却が貸出停止を書く時の外部キーの確認まで待たせる。
SELECT member_id FROM member WHERE member_id = $1 FOR NO KEY UPDATE;

-- name: ListOnLoanAndSuspension :many
-- 貸出中の貸出ごとに一行を返す。何も借りていなければ、貸出の列が NULL の一行になる。
-- 返却は LockMember を待たない。貸出停止、期限の順に別の文で読むと、その間に確定した返却で、どちらも無い借り手に見え、断るべき人に貸す。
SELECT l.loan_id, e.due_on, s.suspended_until
FROM member m
LEFT JOIN loan l ON l.member_id = m.member_id AND l.status = 'on_loan'
LEFT JOIN item_lent e ON e.loan_id = l.loan_id
LEFT JOIN member_suspended s ON s.suspension_id = (
  SELECT latest.suspension_id FROM member_suspended latest WHERE latest.member_id = m.member_id ORDER BY latest.suspended_until DESC LIMIT 1
)
WHERE m.member_id = $1;
