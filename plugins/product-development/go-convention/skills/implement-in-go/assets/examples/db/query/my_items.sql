-- name: ListBorrowedItems :many
SELECT l.item_id, l.due_on
FROM active_loan a JOIN loan l USING (loan_id)
WHERE a.member_id = $1
ORDER BY l.due_on, l.item_id;
