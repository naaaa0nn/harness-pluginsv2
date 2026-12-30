-- name: CountActiveLoans :one
SELECT count(*) FROM active_loan WHERE user_id = $1;

-- name: ListDueSoonest :many
SELECT l.loan_id, l.due_on FROM active_loan a JOIN loan l USING (loan_id) WHERE a.user_id = $1 ORDER BY l.due_on, l.loan_id LIMIT 3;
