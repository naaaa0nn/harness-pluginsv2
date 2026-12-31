-- name: LockMember :one
SELECT member_id FROM member WHERE member_id = $1 FOR UPDATE;

-- name: FindLentCount :one
SELECT count(*) FROM active_loan WHERE member_id = $1;
