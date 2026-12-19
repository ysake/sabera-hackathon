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
