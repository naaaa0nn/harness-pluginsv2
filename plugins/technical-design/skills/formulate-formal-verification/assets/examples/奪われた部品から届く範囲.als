// 確かめること：部品か資格情報を奪われたとき、許していない操作に届くか。
// 攻撃者が持つものを一つずつ増やすので、反例は、届くまでの順序として出る。
// 構成は仮の例。公開 API、集計ジョブ、スキーマの移行が、一つの DB を使う。
// 省いたこと：公開 API が渡す依頼で、奪われていない集計ジョブに何をさせられるか。

abstract sig Thing {}
abstract sig Component extends Thing { runsAs: lone CloudRole }
abstract sig CloudRole, DbRole, Secret extends Thing {}

one sig Internet, Api, Job, Migrate extends Component {}
one sig ApiRole, JobRole, MigrateRole extends CloudRole {}
one sig AppDb, ReadDb, OwnerDb extends DbRole {}
one sig AppKey, ReadKey, AdminKey extends Secret {}
fact runsAs {
  runsAs = Api -> ApiRole + Job -> JobRole + Migrate -> MigrateRole
}

// 守り。off に入れたものを外して、何が破れるかを見る。
abstract sig Guard {}
one sig NoAssume,      // 公開 API は、集計ジョブのロールを引き受けられない（依頼だけを渡す）
        SplitKey,      // 集計ジョブは、管理の鍵を読めない（読み取り専用の鍵を持つ）
        AdminNetwork,  // 管理の DB ロールは、移行の部品からしか接続できない
        NoOwnerFunc    // 読み取りの DB ロールは、所有者の権限で動く関数を呼べない
        extends Guard {}
one sig Design { off: set Guard }
fun when[g: Guard, r: Thing -> Thing]: Thing -> Thing { { a, b: Thing | a -> b in r and g in Design.off } }

// 引き受け、鍵の読み取り、関数の呼び出しで、持つものから次に手に入るもの
fun gives: Thing -> Thing {
  runsAs
  + ApiRole -> AppKey + JobRole -> ReadKey + MigrateRole -> AdminKey
  + when[NoAssume, ApiRole -> JobRole]
  + when[SplitKey, JobRole -> AdminKey]
  + when[NoOwnerFunc, ReadDb -> OwnerDb]
}
// 鍵は、接続できる場所も押さえて初めて使える
fun opens: Secret -> DbRole { AppKey -> AppDb + ReadKey -> ReadDb + AdminKey -> OwnerDb }
fun loginFrom: Thing -> Thing {
  AppDb -> Api + ReadDb -> (Api + Job) + OwnerDb -> Migrate
  + when[AdminNetwork, OwnerDb -> (Api + Job)]
}

abstract sig Power {}
one sig AppTables, ReadAllTables, WriteAllTables, EraseLog extends Power {}
// AppDb は、公開 API が使う表だけを読み書きする。所有者は、何でもできる。
fun can: DbRole -> Power {
  AppDb -> AppTables + ReadDb -> ReadAllTables + OwnerDb -> Power
}

one sig Attacker { start: set Component + Secret + CloudRole }
var sig Held in Thing {}
pred obtainable[x: Thing] {
  x in Held.gives or (x in (Held & Secret).opens and some x.loginFrom & Held)
}
fact trace {
  Internet not in Attacker.start
  Held = Attacker.start + Internet
  always (Held' = Held or some x: Thing - Held | obtainable[x] and Held' = Held + x)
}
fun reached: set Power { (Held & DbRole).can }

// 許すこと。全部の表を読んでよいのは集計と移行、書き換えと記録の消去は移行だけ。
pred oneStolen { one Attacker.start }
pred twoStolen { #Attacker.start = 2 }
pred readOk { ReadAllTables in reached implies some Attacker.start & (Job + Migrate) }
pred writeOk { some reached & (WriteAllTables + EraseLog) implies Migrate in Attacker.start }

// 増えるものは 12 個以下なので、13 時点あれば、すべての届き方が入る。
// --- 直した構成。守りを一つも外さない ---
check fixedOne { (no Design.off and oneStolen) implies always (readOk and writeOk) } for 1 but 1..13 steps expect 0
check fixedTwoWrite { (no Design.off and twoStolen) implies always writeOk } for 1 but 1..13 steps expect 0
// 空振りでない：公開 API は自分の使う表に、移行は所有者の権限に届く
run apiWorks { no Design.off and Attacker.start = Api and eventually AppTables in reached } for 1 but 1..13 steps expect 1
run migrateReaches { no Design.off and Attacker.start = Migrate and eventually EraseLog in reached } for 1 but 1..13 steps expect 1
// 二つ同時なら、全部の表を読まれる組み合わせがある。決める人へ返す
check fixedTwoRead { (no Design.off and twoStolen) implies always readOk } for 1 but 1..13 steps expect 1
// その組み合わせは、次の二つだけである
check onlyTwoPairs {
  (no Design.off and twoStolen and Attacker.start not in Api + ReadKey and Attacker.start not in Api + JobRole)
    implies always readOk } for 1 but 1..13 steps expect 0
run readWithKey { no Design.off and Attacker.start = Api + ReadKey and eventually ReadAllTables in reached } for 1 but 1..13 steps expect 1
run readWithRole { no Design.off and Attacker.start = Api + JobRole and eventually ReadAllTables in reached } for 1 but 1..13 steps expect 1

// --- 直す前の構成。三つの守りが無い ---
check allThreeMissing { (Design.off = NoAssume + SplitKey + AdminNetwork and Attacker.start = Api) implies always writeOk } for 1 but 1..13 steps expect 1
// 鍵だけを分けても、引き受けが残れば読まれる
check onlyKeySplit { (Design.off = NoAssume and Attacker.start = Api) implies always readOk } for 1 but 1..13 steps expect 1

// --- 守りを一つずつ外す ---
check withoutNoOwnerFunc { (Design.off = NoOwnerFunc and oneStolen) implies always writeOk } for 1 but 1..13 steps expect 1
// 一つを奪われただけなら、残る守りが防ぐ。二つなら破れる
check withoutAdminNetworkOne { (Design.off = AdminNetwork and oneStolen) implies always (readOk and writeOk) } for 1 but 1..13 steps expect 0
check withoutAdminNetworkTwo { (Design.off = AdminNetwork and twoStolen) implies always writeOk } for 1 but 1..13 steps expect 1
check withoutSplitKeyOne { (Design.off = SplitKey and oneStolen) implies always (readOk and writeOk) } for 1 but 1..13 steps expect 0
check withoutSplitKeyTwo { (Design.off = SplitKey and twoStolen) implies always writeOk } for 1 but 1..13 steps expect 0
