package clock

import sharedvo "example.com/library/internal/shared/vo" // 指摘: clock は、この shared/vo を import しない

var _ sharedvo.MemberID
