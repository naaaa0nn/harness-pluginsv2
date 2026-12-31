package orchestration

import sharedvo "example.com/library/internal/shared/vo"

// Borrower は、借りる利用者である。
type Borrower struct{ ID sharedvo.MemberID }
