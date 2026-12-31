-- name: FindItem :one
-- 空きなら、貸出の列は NULL になる。
SELECT i.item_id, l.loan_id, l.member_id, e.due_on
FROM item i
LEFT JOIN loan l ON l.item_id = i.item_id AND l.status = 'on_loan'
LEFT JOIN item_lent e ON e.loan_id = l.loan_id
WHERE i.item_id = $1;

-- name: InsertLoan :exec
INSERT INTO loan (loan_id, item_id, member_id, status) VALUES ($1, $2, $3, 'on_loan');

-- name: InsertItemLent :exec
INSERT INTO item_lent (loan_id, lent_at, due_on) VALUES ($1, $2, $3);

-- name: MarkLoanReturned :execrows
UPDATE loan SET status = 'returned' WHERE loan_id = $1 AND status = 'on_loan';

-- name: InsertItemReturned :exec
INSERT INTO item_returned (loan_id, returned_at) VALUES ($1, $2);

-- name: InsertMemberSuspended :exec
INSERT INTO member_suspended (suspension_id, member_id, suspended_at, suspended_until) VALUES ($1, $2, $3, $4);

-- name: InsertLateReturnSuspension :exec
INSERT INTO late_return_suspension (loan_id, suspension_id) VALUES ($1, $2);
