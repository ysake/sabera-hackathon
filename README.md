# SABERA Hackathon / Cue

ysake の [SABERA 1 DAY HACKATHON](https://vrtokyo.connpass.com/event/413668/) 開発記録（2026年12月19日）。

Cue は、話し相手を見たまま眼鏡のタップで発表メモをめくれる iPhone アプリです。企画検討のための最初の実機プロトタイプです。

## 試し方

1. Cue で「SABERAを探す」を押し、手元の眼鏡を選びます。
2. 発表メモを1行に1枚ずつ入力し、「メモを開始」を押します。
3. 眼鏡をタップして次のメモに進みます。ダブルタップで前へ、長押しで終了する設計です。

## 開発環境

SwiftUI、iOS 18.2 以上、[SABERA App SDK](https://sdk.sabera.glass/) 1.3.1。実機ビルドには Xcode 27.1 RC を使用しました。

```sh
git clone --recurse-submodules https://github.com/ysake/sabera-hackathon.git
cd sabera-hackathon
open Cue.xcodeproj
```

既にクローン済みの場合は `git submodule update --init` で公式パッケージを取得できます。Xcode で自分の署名チームと一意な Bundle Identifier を指定し、iPhone を選んで実行してください。チームはルートの `Local.xcconfig` に `DEVELOPMENT_TEAM = 自分のチームID` と書いても設定できます。

## 開発ログ

### 2026-12-19 午前｜実機で読み書きを確認

- 会場で貸与された SABERA と iPhone 18 Pro を Bluetooth で接続。初回はペアリング直後にアプリが終了し、再起動時にも再現しました。
- クラッシュログで Core Bluetooth の初期化箇所を特定。公式サンプルに合わせて `Info.plist` の `UIBackgroundModes` に `bluetooth-central` を追加後、接続と「ysake」の表示に成功しました。
- 日本語の発表メモを表示し、眼鏡のタップで切り替わることを確認しました。ダブルタップと長押しは個別の実機確認が残っています。
- 公式アプリにもテレプロンプターがあるため、次は短い発表と体験会で伝わる独自の使い方を検討します。

## サンプルコードと SDK

`Cue/SdkFlowObserver.swift` と `Cue/NSUserDefaultsDevicePersistence.swift` は [公式サンプル](https://github.com/jig-SABERA/sabera-sdk) から利用しています。[ライセンス](Cue/Sample-LICENSE.txt)・[NOTICE](Cue/NOTICE.txt) を参照してください。SDK 本体には別途 SDK 利用規約が適用されます。

## 手持ちiPhoneでの仕分け実験（Issue #1）

Macで [デモラベル](docs/demo.html) をローカルで開き、Cue の「仕分けを開始」でカメラを許可します。模擬荷物6件と棚6か所にQRコードを使用しています。実際の物流ラベルやWMSには未対応です。

1. iPhoneモードでは左の荷物 P01 を中央の円に合わせます。SABERAモードでは背面カメラをP01に近づけ、振動まで少し止めます。中央合わせは不要です。案内は2秒間です。
2. 右の棚 A1 を読むと誤照合、B2 を読むと完了です。表示を見逃したら荷物を画角から0.5秒以上外して再度読み取ります。
3. 完了後に表示先を切り替えて比較できます。表示先別の件数、平均秒、誤照合、再表示回数は画面を閉じるまで保持します。平均秒は完了分だけを集計し、取消は含みません。実際に棚へ投入したかは判定しません。

実機での初回試行では、照準合わせのためにスマホを見る必要がありました。そこでSABERAモードでは、QRの短辺がプレビュー短辺の30%以上で、他のコードより1.25倍以上大きい場合に180ms待って読み取ります。候補が競合するときは保留します。読み取り方法も異なるため、計測値は各モードの操作全体の比較です。

### 棚QRからの方向案内（SABERAモード）

デモ画面を正面から、iPhoneを縦に持って試します。荷物 P03 を近接スキャン後、端末を少し引いて棚 A2 を映すと、目的の C1 に向けて「↗ 右上」を表示します。C2 の正面では「↑ 上」、C1 を中央に捉えたら「近づける」と案内します。最後に C1 に近づけて照合します。

- 矢印はカメラを動かす方向です。頭の向きは使いません。目的のQRが見えていればその位置を優先し、画面外なら既知の3列2段の配置と見えているQRの間隔・サイズから推定します。棚の配置を変えた場合や斜めから撮った場合はずれます。
- 方向が150ms安定すると最長2秒表示し、棚を見失うと案内を消します。照合は従来の近接判定だけで行うため、別の棚に近づきすぎると誤照合として記録されます。

照合・方向判定のテストは次のコマンドで実行できます。

```sh
swiftc Cue/Sorting.swift Tests/main.swift -o /tmp/sort-check && /tmp/sort-check
```
