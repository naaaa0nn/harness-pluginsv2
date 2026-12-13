> 共通の規約は /Users/naoya-nakamoriq/Documents/Github/harness-pluginsv2/AGENTS.md にある。ここには、この repository だけの規則を置く。

# AGENTS.md

このrepositoryは、React 19のフロントエンドの画面と操作を実装し、テストする規約を配布する単一marketplaceである。marketplaceへ公開するインストール対象はpackage `react-convention`（`./plugins/react-convention`）だけで、公開入口は `skills/develop-react-frontend` の一つである。内部skillは置かない。

規約はReactとしての判断だけを持ち、特定の実行基盤（TanStack Start、Next.jsなど）、道具、案件の値を既定にしない。ほかのpluginの名前、skill、templateは本文に書かない。入口の保護の宣言、テスト戦略、E2Eのシナリオは、入口が「受け取るもの」として入力の契約に書き、誰が作るかは書かない。
