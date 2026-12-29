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
// extra と door には、余計な許可を一つ足して、何が破れるかを見る。
one sig Design { off: set Guard, extra: Thing -> Thing, door: DbRole -> Component }
fun when[g: Guard, r: Thing -> Thing]: Thing -> Thing { { a, b: Thing | a -> b in r and g in Design.off } }

// 引き受け、鍵の読み取り、関数の呼び出しで、持つものから次に手に入るもの
fun gives: Thing -> Thing {
  runsAs
  + ApiRole -> AppKey + JobRole -> ReadKey + MigrateRole -> AdminKey
  + when[NoAssume, ApiRole -> JobRole]
  + when[SplitKey, JobRole -> AdminKey]
  + when[NoOwnerFunc, ReadDb -> OwnerDb]
  + Design.extra
}
// 鍵は、接続できる場所も押さえて初めて使える
fun opens: Secret -> DbRole { AppKey -> AppDb + ReadKey -> ReadDb + AdminKey -> OwnerDb }
fun loginFrom: Thing -> Thing {
  AppDb -> Api + ReadDb -> (Api + Job) + OwnerDb -> Migrate
  + when[AdminNetwork, OwnerDb -> (Api + Job)]
  + Design.door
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

// 許すこと。公開 API の表を使ってよいのは公開 API と移行、全部の表を読んでよいのは集計と移行、
// 書き換えと記録の消去は移行だけ。
pred asDesigned { no Design.off and no Design.extra and no Design.door }
pred oneStolen { one Attacker.start }
pred twoStolen { #Attacker.start = 2 }
pred readOk { ReadAllTables in reached implies some Attacker.start & (Job + Migrate) }
pred appOk { AppTables in reached implies some Attacker.start & (Api + Migrate) }
pred writeOk { some reached & (WriteAllTables + EraseLog) implies Migrate in Attacker.start }

// 増えるものは 12 個以下なので、13 時点あれば、すべての届き方が入る。
// --- 直した構成。守りを一つも外さない ---
check fixedOne { (asDesigned and oneStolen) implies always (appOk and readOk and writeOk) } for 1 but 1..13 steps expect 0
check fixedTwoWrite { (asDesigned and twoStolen) implies always writeOk } for 1 but 1..13 steps expect 0
// 空虚な合格でない：公開 API は自分の使う表に、移行は所有者の権限に届く
run apiWorks { asDesigned and Attacker.start = Api and eventually AppTables in reached } for 1 but 1..13 steps expect 1
run migrateReaches { asDesigned and Attacker.start = Migrate and eventually EraseLog in reached } for 1 but 1..13 steps expect 1
// 二つ同時なら、全部の表を読まれる組み合わせがある。決める人へ返す
check fixedTwoRead { (asDesigned and twoStolen) implies always readOk } for 1 but 1..13 steps expect 1
// その組み合わせは、次の二つだけである
check onlyTwoPairs {
  (asDesigned and twoStolen and Attacker.start not in Api + ReadKey and Attacker.start not in Api + JobRole)
    implies always readOk } for 1 but 1..13 steps expect 0
run readWithKey { asDesigned and Attacker.start = Api + ReadKey and eventually ReadAllTables in reached } for 1 but 1..13 steps expect 1
run readWithRole { asDesigned and Attacker.start = Api + JobRole and eventually ReadAllTables in reached } for 1 but 1..13 steps expect 1

// --- 直す前の構成。三つの守りが無い ---
pred onlyOff[g: set Guard] { Design.off = g and no Design.extra and no Design.door }
check allThreeMissing { (onlyOff[NoAssume + SplitKey + AdminNetwork] and Attacker.start = Api) implies always writeOk } for 1 but 1..13 steps expect 1

// --- 変異：守りを外す。四つの守りの外し方 16 通りを、全部試す ---
// 一つを奪われて赤くなる、最も小さい外し方
check offNoAssume { (onlyOff[NoAssume] and oneStolen) implies always readOk } for 1 but 1..13 steps expect 1
check offNoOwnerFunc { (onlyOff[NoOwnerFunc] and oneStolen) implies always writeOk } for 1 but 1..13 steps expect 1
check offSplitKeyAndNetwork { (onlyOff[SplitKey + AdminNetwork] and oneStolen) implies always writeOk } for 1 but 1..13 steps expect 1
// 上の三つのどれも含まない外し方は、赤くならない。生き残るのは、SplitKey だけと AdminNetwork だけである
check offSurvivors {
  (oneStolen and no Design.extra and no Design.door and no Design.off & (NoAssume + NoOwnerFunc)
    and not (SplitKey + AdminNetwork in Design.off)) implies always (appOk and readOk and writeOk) } for 1 but 1..13 steps expect 0
// 二つを奪われると、AdminNetwork だけでも赤くなる。SplitKey だけなら、書き換えは生き残る
check offNetworkTwo { (onlyOff[AdminNetwork] and twoStolen) implies always writeOk } for 1 but 1..13 steps expect 1
check offSplitKeyTwo { (onlyOff[SplitKey] and twoStolen) implies always writeOk } for 1 but 1..13 steps expect 0

// --- 変異：許可を一つ足す。引き受けと鍵の読み取り、DB ロールの継承、接続元の全部を試す ---
pred oneAdded {
  no Design.off and one Design.extra + Design.door
  Design.extra in CloudRole -> (CloudRole + Secret) + DbRole -> DbRole
}
pred added[e: Thing -> Thing, d: DbRole -> Component] { oneAdded and Design.extra = e and Design.door = d }
check addAssume { (added[ApiRole -> JobRole, none -> none] and oneStolen) implies always readOk } for 1 but 1..13 steps expect 1
check addReadKey { (added[ApiRole -> ReadKey, none -> none] and oneStolen) implies always readOk } for 1 but 1..13 steps expect 1
check addInheritRead { (added[AppDb -> ReadDb, none -> none] and oneStolen) implies always readOk } for 1 but 1..13 steps expect 1
check addInheritOwner { (added[AppDb -> OwnerDb, none -> none] and oneStolen) implies always writeOk } for 1 but 1..13 steps expect 1
check addInheritOwnerFromRead { (added[ReadDb -> OwnerDb, none -> none] and oneStolen) implies always writeOk } for 1 but 1..13 steps expect 1
check addOpenRead { (added[none -> none, ReadDb -> Internet] and oneStolen) implies always readOk } for 1 but 1..13 steps expect 1
check addOpenOwner { (added[none -> none, OwnerDb -> Internet] and oneStolen) implies always writeOk } for 1 but 1..13 steps expect 1
// 次の二つは、公開 API の表を見る appOk が無いと、赤くならない
check addInheritApp { (added[ReadDb -> AppDb, none -> none] and oneStolen) implies always appOk } for 1 but 1..13 steps expect 1
check addOpenApp { (added[none -> none, AppDb -> Internet] and oneStolen) implies always appOk } for 1 but 1..13 steps expect 1
// 残りは赤くならない
fun redExtra: Thing -> Thing { ApiRole -> (JobRole + ReadKey) + AppDb -> (ReadDb + OwnerDb) + ReadDb -> (AppDb + OwnerDb) }
check addSurvivors {
  (oneAdded and oneStolen and no Design.extra & redExtra and no Design.door & DbRole -> Internet)
    implies always (appOk and readOk and writeOk) } for 1 but 1..13 steps expect 0
// 管理の鍵へ届く許可が生き残るのは、接続元の制限が防ぐからである。一緒に外すと赤くなる
pred adminKeyAdded { Design.off = AdminNetwork and no Design.door and one Design.extra }
check addAssumeMigrateNoNetwork { (adminKeyAdded and Design.extra = ApiRole -> MigrateRole and oneStolen) implies always writeOk } for 1 but 1..13 steps expect 1
check addAdminKeyNoNetwork { (adminKeyAdded and Design.extra = ApiRole -> AdminKey and oneStolen) implies always writeOk } for 1 but 1..13 steps expect 1
