// チケット種別の集合と操作で、決まりの条件を一つずつ外したもの。どの検査も、外した条件で破れる不変条件に反例を出す。
module ticket_type_sets_before
open チケット種別の集合と操作

// 操作する人
check offByOrganizer { (inv and oneStep[ByOrganizer]) implies onlyByOrganizer } for 3 but 5 Time, 2 steps expect 1
// 開催の日時を決める、変える
check offDateBeforeRelease { (inv and oneStep[DateBeforeRelease]) implies releasedKept } for 3 but 5 Time, 2 steps expect 1
check offDateOrder { (inv and oneStep[DateOrder]) implies after datesInOrder } for 3 but 5 Time, 2 steps expect 1
check offSameDay { (inv and oneStep[SameDay]) implies after datesInOrder } for 3 but 5 Time, 2 steps expect 1
// チケット種別を登録する、直す、消す
check offEditBeforeRelease { (inv and oneStep[EditBeforeRelease]) implies releasedKept } for 3 but 5 Time, 2 steps expect 1
check offRemoveBeforeRelease { (inv and oneStep[RemoveBeforeRelease]) implies releasedKept } for 3 but 5 Time, 2 steps expect 1
// チケット種別を発売する
check offNeedDates { (inv and oneStep[NeedDates]) implies after releasedComplete } for 3 but 5 Time, 2 steps expect 1
check offNeedItems { (inv and oneStep[NeedItems]) implies after releasedComplete } for 3 but 5 Time, 2 steps expect 1
check offNeedVenue { (inv and oneStep[NeedVenue]) implies after releasedReachable } for 3 but 5 Time, 2 steps expect 1
check offOwnAreas { (inv and oneStep[OwnAreas]) implies after releasedReachable } for 3 but 5 Time, 2 steps expect 1
check offNotCancelled { (inv and oneStep[NotCancelled]) implies notReleasedAfterCancel } for 3 but 5 Time, 2 steps expect 1
check offBeforeSaleEnd { (inv and oneStep[BeforeSaleEnd]) implies releasedBeforeEnd } for 3 but 5 Time, 2 steps expect 1
