-- name: FindItem :one
SELECT item_id FROM item WHERE item_id = $1;

-- name: ListItemHistory :many
-- 貸出と返却を別の文で読むと、違う時点の記録が混ざる。
SELECT l.item_id, l.loan_no, l.member_id, l.lent_at, l.due_on, r.returned_at, p.last_day
FROM loan l LEFT JOIN loan_return r USING (item_id, loan_no) LEFT JOIN loan_penalty p USING (item_id, loan_no)
WHERE l.item_id = $1
ORDER BY l.loan_no;

-- name: InsertLoan :exec
INSERT INTO loan (item_id, loan_no, member_id, lent_at, due_on) VALUES ($1, $2, $3, $4, $5);

-- name: InsertLoanReturn :exec
INSERT INTO loan_return (item_id, loan_no, returned_at) VALUES ($1, $2, $3);

-- name: InsertLoanPenalty :exec
INSERT INTO loan_penalty (item_id, loan_no, last_day) VALUES ($1, $2, $3);
