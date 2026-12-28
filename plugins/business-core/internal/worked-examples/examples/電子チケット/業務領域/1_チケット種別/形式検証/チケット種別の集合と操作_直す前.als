// チケット種別の集合と操作で、決まりの条件を一つずつ外したもの。検査ごとに、直前の注釈の決まりを確かめない。どの検査も、その決まりが無いと破れる性質に反例を出す。
module ticket_type_sets_before
open チケット種別の集合と操作

// チケット種別の業務知識「登録・変更・削除・発売の条件」：開催の日時とチケット種別を決めるのは、その開催の主催者である。
check offByOrganizer { (inv and oneStep[ByOrganizer]) implies onlyByOrganizer } for 3 but 5 Time, 2 steps expect 1
// チケット種別の業務知識「登録・変更・削除・発売の条件」：発売したチケット種別がある
check offDateBeforeRelease { (inv and oneStep[DateBeforeRelease]) implies releasedKept } for 3 but 5 Time, 2 steps expect 1
// チケット種別の業務知識「登録・変更・削除・発売の条件」：販売期間の開始時刻、販売期間の終了時刻、開場時刻、閉場時刻の順に並んでいない。
check offDateOrder { (inv and oneStep[DateOrder]) implies after datesInOrder } for 3 but 5 Time, 2 steps expect 1
// チケット種別の業務知識「登録・変更・削除・発売の条件」：開場時刻と閉場時刻が同じ日に無い。
check offSameDay { (inv and oneStep[SameDay]) implies after datesInOrder } for 3 but 5 Time, 2 steps expect 1
// チケット種別の業務知識「登録・変更・削除・発売の条件」：そのチケット種別が発売されている。
// 発売したチケット種別も直せる。
check offEditBeforeRelease { (inv and oneStep[EditBeforeRelease]) implies releasedKept } for 3 but 5 Time, 2 steps expect 1
// チケット種別の業務知識「登録・変更・削除・発売の条件」：そのチケット種別が発売されている。
// 発売したチケット種別も消せる。
check offRemoveBeforeRelease { (inv and oneStep[RemoveBeforeRelease]) implies releasedKept } for 3 but 5 Time, 2 steps expect 1
// チケット種別の業務知識「登録・変更・削除・発売の条件」：開催の日時か、販売条件の四つの項目のどれかが決まっていない。
// 開催の日時が決まっているかだけを確かめない。
check offNeedDates { (inv and oneStep[NeedDates]) implies after releasedComplete } for 3 but 5 Time, 2 steps expect 1
// チケット種別の業務知識「登録・変更・削除・発売の条件」：開催の日時か、販売条件の四つの項目のどれかが決まっていない。
// 販売条件の四つの項目が決まっているかだけを確かめない。
check offNeedItems { (inv and oneStep[NeedItems]) implies after releasedComplete } for 3 but 5 Time, 2 steps expect 1
// チケット種別の業務知識「登録・変更・削除・発売の条件」：入場できるエリアに会場が含まれていない。
check offNeedVenue { (inv and oneStep[NeedVenue]) implies after releasedReachable } for 3 but 5 Time, 2 steps expect 1
// チケット種別の業務知識「登録・変更・削除・発売の条件」：入場できるエリアに、ほかの開催のエリアが含まれている。
check offOwnAreas { (inv and oneStep[OwnAreas]) implies after releasedReachable } for 3 but 5 Time, 2 steps expect 1
// チケット種別の業務知識「登録・変更・削除・発売の条件」：開催が中止されている
check offNotCancelled { (inv and oneStep[NotCancelled]) implies notReleasedAfterCancel } for 3 but 5 Time, 2 steps expect 1
// チケット種別の業務知識「登録・変更・削除・発売の条件」：販売期間の終了時刻になっている。
check offBeforeSaleEnd { (inv and oneStep[BeforeSaleEnd]) implies releasedBeforeEnd } for 3 but 5 Time, 2 steps expect 1
