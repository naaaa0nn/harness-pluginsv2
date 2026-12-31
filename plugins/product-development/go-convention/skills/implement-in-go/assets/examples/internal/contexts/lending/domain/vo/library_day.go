package vo

import "time"

// 図書館は、日付を日本時間で数える。
var libraryTime = time.FixedZone("JST", 9*60*60)

// libraryDay は、図書館の日付に days を足した日を返す。DB の date と同じく、協定世界時の0時で表す。
func libraryDay(t time.Time, days int) time.Time {
	return dateOf(t.In(libraryTime).AddDate(0, 0, days))
}

// dateOf は、t の年月日だけを残す。日付どうしを、時刻の違いに左右されずに比べるためである。
func dateOf(t time.Time) time.Time {
	y, m, d := t.Date()
	return time.Date(y, m, d, 0, 0, 0, 0, time.UTC)
}
