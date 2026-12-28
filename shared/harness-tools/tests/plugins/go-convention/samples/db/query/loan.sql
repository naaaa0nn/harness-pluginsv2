-- name: LockUser :one
SELECT user_id FROM users WHERE user_id = $1 FOR UPDATE;

-- name: GetUserLoanStanding :one
SELECT count(*) AS active_count, count(o.loan_id) > 0 AS has_overdue
FROM active_loan a LEFT JOIN loan_overdue o USING (loan_id)
WHERE a.user_id = $1;

-- name: GetLoan :one
SELECT l.loan_id, l.due_on,
  (a.loan_id IS NOT NULL)::boolean AS is_active,
  (o.loan_id IS NOT NULL)::boolean AS is_overdue,
  (r.loan_id IS NOT NULL)::boolean AS is_returned,
  COALESCE(a.version, 0)::bigint AS version -- is_active の時だけ使う
FROM loan l
LEFT JOIN active_loan a USING (loan_id)
LEFT JOIN loan_overdue o USING (loan_id)
LEFT JOIN loan_return r USING (loan_id)
WHERE l.loan_id = $1;

-- name: DeleteActiveLoan :execrows
DELETE FROM active_loan WHERE loan_id = @loan_id AND version = @read_version;

-- name: InsertLoan :exec
INSERT INTO loan (loan_id, user_id, book_id, lent_at, due_on) VALUES ($1, $2, $3, $4, $5);

-- name: InsertActiveLoan :exec
INSERT INTO active_loan (loan_id, book_id, user_id, version) VALUES ($1, $2, $3, $4);

-- name: InsertLoanReturn :exec
INSERT INTO loan_return (loan_id, returned_at) VALUES ($1, $2);
