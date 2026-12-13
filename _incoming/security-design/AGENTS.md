> 共通の規約は /Users/naoya-nakamoriq/Documents/Github/harness-pluginsv2/AGENTS.md にある。ここには、この repository だけの規則を置く。

# security-design

公開・インストール対象は package `security-design@security-design`（`./plugins/security-design`）一件で、公開入口は四つで、三つの層の分析が共有する対策の選び方を内部 skill `choose-countermeasures` が持つ。

- `decide-what-to-protect` は、何を、誰から、どこまで守るかと、境界をまたぐ経路ごとに最後に止める層を決める。ほかの三つの入口は、この入口が保存した資料を入力に受け取り、守るものと層の割り当てを自分で決め直さない。
- `analyze-browser-security`、`analyze-server-security`、`analyze-infrastructure-security` は、それぞれの層で、守るものへ届く攻撃の経路と対策を分析する。層の分け方は攻撃が通る場所で決め、どの層にも属する脅威は、その脅威を最後に止める層が持つ。

どの入口も、ほかの入口を呼ばない。どの順に使うかは、使う人とエージェントが決める。

費用、残すリスクの受け入れ、守る範囲の線引きは利用者が決めることで、どの入口も利用者に直接問わず、入力から決まらなければ未決として返して止まる。資料は各入口が受け取った保存先へ書く。入口ごとの外部 entry point の保護の宣言はこの package の範囲の外で、この package は宣言の中身を書かない。

案件固有の値（特定のクラウドの製品名、閾値、料金）を、規約や判断例の正解にしない。
