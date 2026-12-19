# SABAKERU（サバケル）

**棚を探している間は、矢印を残す。正しい棚を読んだら、○を約1秒だけ出す。**

倉庫で商品を仕分けるたびに、タブレットへ目を移す手間を減らしたい。現場で仕分け量の多さを聞き、スマートグラス [SABERA](https://sdk.sabera.glass/) に仕分け先を表示するiPhoneアプリを試作しました。

## [▶ 仕分けデモを見る（22秒・無音）](https://drive.google.com/file/d/1nbO8YpTzyRnd_1UyGNmhITA51G-jjbCH/view)

[![お茶の行き先はB1。A1を読み取ると、グラスの矢印が右を向く](docs/presentation/demo.jpg)](https://drive.google.com/file/d/1nbO8YpTzyRnd_1UyGNmhITA51G-jjbCH/view)

左はXREAL AURAで撮影した作業者の視点、右下はスキャナー代わりのiPhoneの映像です。右上はアプリがSABERAに送った画像を使い、グラスの表示を再現しています。[動画をダウンロード（MP4）](docs/presentation/demo.mp4?raw=true)

## いつ表示して、いつ消すか

単眼ディスプレイを長く点灯すると気になったので、最初は矢印を2秒で消していました。ところが実際に棚を探すと、途中で行き先が消えてしまいます。反対に、置き場所が分かった後は、正解の○が残っているだけで次の商品を見る邪魔になりました。

そこで、固定案内ではスキャンをきっかけに表示を切り替えます。

| 作業 | SABERAの表示 |
| --- | --- |
| お茶のバーコードを読む | **↑ B1**　奥の中央を案内。正しい棚を読むまで表示 |
| 左隣のA1を読む | **× → B1**　今読んだ棚からの方向に更新 |
| B1を読む | **○**　約1秒で消灯 |
| 消灯後に別の棚を読む | 同じ商品の案内を再開。B1を再確認しても完了件数は増えない |

次の商品を読むと、いつでも新しい仕分けに切り替わります。消灯後も直前の商品を覚えているので、確認し直すために商品を持ち上げて読み直す必要はありません。

## 試作した範囲

棚の配置とコードから方向を決める固定案内を採用しました。カメラ映像から連続して方向を推定する方式も試しましたが、机上テストでは矢印が安定しませんでした。外付けスキャナーや倉庫管理システムとの連携、実際に棚へ置いたかの判定は未実装です。

実機で○が残る事象があったため、次の案内が始まっていない場合に消去を再送する対策を追加しました。実機での再検証はこれからです。

## 開発資料

- [SABAKERUのソースコード](https://github.com/ysake/sabera-hackathon/tree/codex/1-handheld-sort) · [実装PR #2](https://github.com/ysake/sabera-hackathon/pull/2)
- [ビルド方法・商品登録・机上デモ](https://github.com/ysake/sabera-hackathon/blob/codex/1-handheld-sort/docs/guide.md)
- [アプリ構成とSABERA App SDKの役割](https://github.com/ysake/sabera-hackathon/blob/codex/1-handheld-sort/docs/architecture.md)
- [固定案内の検証](https://github.com/ysake/sabera-hackathon/blob/codex/1-handheld-sort/docs/validation-fixed.md) · [カメラ誘導との比較](https://github.com/ysake/sabera-hackathon/blob/codex/1-handheld-sort/docs/validation-camera.md)

ysake · [SABERA 1 DAY HACKATHON](https://vrtokyo.connpass.com/event/413668/) · 2026年12月19日
