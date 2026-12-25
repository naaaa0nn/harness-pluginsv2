# 導入済みの version と公式の差分

対象のアプリで解決された `react` と `react-dom` の version、サーバー連携が使う React の実装を確認する。知識より新しい API や、導入済みの version で使えるか不明な API は、[React の version 一覧](https://react.dev/versions)から該当リリースの公式資料をたどって確かめる。

2026-12-13 に公式資料で確認した最新の version は React 19.3（2026-09-09 公開）。

| version | 実装判断に関わる差分 | 出典 |
|---|---|---|
| 19.2（2025-10-01） | `<Activity>` は隠した部品の state を保ち、Effect を停止できる。 `useEffectEvent` は外部との再同期を起こさず、Effect 内のイベントから最新の値を読むために使える。 `cacheSignal` は Server Components の cache の寿命に合わせて不要になった処理を止められる。 | [React 19.2](https://react.dev/blog/2025/10/01/react-19-2) |
| 19.3（2026-09-09） | `<ViewTransition>` と Fragment refs が安定した。Server Component は Client module から import した Context を直接描画できる。 | [React 19.3](https://react.dev/blog/2026/09/09/react-19-3) |
