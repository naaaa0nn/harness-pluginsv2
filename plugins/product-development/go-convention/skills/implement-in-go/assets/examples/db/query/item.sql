-- name: FindItem :one
SELECT i.item_id, a.loan_id, -- 空きなら loan_id は NULL
  EXISTS (SELECT 1 FROM loan_return r WHERE r.loan_id = a.loan_id) AS is_returned
FROM item i LEFT JOIN active_loan a USING (item_id)
WHERE i.item_id = $1;

-- name: InsertLoan :exec
INSERT INTO loan (loan_id, item_id, member_id, lent_at, due_on) VALUES ($1, $2, $3, $4, $5);

-- name: InsertActiveLoan :exec
INSERT INTO active_loan (item_id, loan_id, member_id) VALUES ($1, $2, $3);

-- name: DeleteActiveLoan :execrows
DELETE FROM active_loan WHERE item_id = $1 AND loan_id = $2;

-- name: InsertLoanReturn :exec
INSERT INTO loan_return (loan_id, returned_at) VALUES ($1, $2);
