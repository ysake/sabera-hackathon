# Cue の構成と仕分け支援のしくみ

2026年12月19日、初版 [dd9e130](https://github.com/ysake/sabera-hackathon/commit/dd9e130) にA方式の再照合対応を反映。操作手順は [README](../README.md) を参照。

Cue は iPhone で商品のバーコードと棚の QR を読み、正しい仕分け先を照合する試作アプリです。**判断と計測は iPhone が担当し、SABERA は作業者の視界に案内を短時間表示します。** 現在は発表メモの試作と仕分け支援が同じアプリに入っています。

## 1. 全体構成

```mermaid
flowchart TB
    subgraph Phone["iPhone · Swift / SwiftUI"]
        Scan["背面カメラ → VisionKit"] -->|コードの値| Sort["商品と棚の照合・計測"]
        Data["模擬荷物・登録JAN・棚配置"] --> Sort
        Sort -->|仕分け先| Fixed["A 固定案内"]
        Sort -->|仕分け先| Camera["B カメラ誘導"]
        Scan -->|棚QRの位置・大きさ| Camera
        Sort -->|結果・実績| UI["iPhone画面・振動"]
        Fixed --> Display["矢印・棚番号・成功の丸"]
        Camera --> Display
        Sort -->|照合成功| Display
        Display -->|画像または文字| SDK["SABERA App SDK 1.3.1"]
    end
    SDK <-->|Bluetooth LE| Glass["SABERA"]
```

iOS 18.2 以上。実機ビルドには Xcode 27.1 RC を使用。実行時にクラウド、生成AI、倉庫管理システム（WMS）は不要です。カメラ映像をアプリで保存したり外部へ送信したりする処理はありません。

### 公式SDKの役割

[公式リポジトリ](https://github.com/jig-SABERA/sabera-sdk) を Git サブモジュール `official-samples` に固定し、Swift Package Manager から iOS 完全版の `SaberaIOS` を参照します。初回ビルド時には SDK バイナリの取得が必要です。

| 役割 | 現在の実装 |
|---|---|
| 接続 | `SaberaIOS.initialize` で初期化し、`GlassManager` でデバイス選択・切断。接続状態を購読し、接続先から `CommandManager` を生成 |
| 大きな表示 | UIKit / Core Graphics で 480×224 の白黒画像を描画。1画素1バイトの `KotlinByteArray` に変換し、`sendCanvasImage` で 576×360 の中央（48, 68）に配置。消去は `removeCanvasImage` と `clearCanvas` |
| 文字表示 | 大きな表示をオフにすると `enterEmptyScreenPage` と `sendEmptyScreenContent` を使用。キャンバス非対応時の代替手段 |
| 入力 | `gestureEvents` は発表メモのページ操作に使用。仕分けはスキャンで進行。マイク・IMU・専用ナビ機能は未使用 |

Bluetooth のパケット処理は SDK に任せています。[キャンバス機能](https://github.com/jig-SABERA/sabera-sdk/blob/d980e0e6b7c13f409caad19f8535202bf70ba0f4/docs/pages/index.md) は FEATURE_VERSION 1.2.0 以上が前提です。

## 2. 何を読み取ると完了するか

```mermaid
stateDiagram-v2
    state "商品待ち" as Ready
    state "仕分け先を選択" as Register
    state "案内中・棚の照合待ち" as Waiting
    state "照合完了" as Done
    [*] --> Ready
    Ready --> Register: 未登録JAN
    Register --> Ready: 登録をやめる
    Register --> Waiting: 端末に保存して計測開始
    Ready --> Waiting: 模擬荷物または登録JANで計測開始
    Waiting --> Waiting: 同じ商品で再表示
    Waiting --> Waiting: 別の棚で誤照合を記録
    Waiting --> Ready: 取消
    Waiting --> Done: 正しい棚のコードを読み取る
    Waiting --> Waiting: Aで別の商品に切り替え
    Done --> Waiting: Aで違う棚を読み再誘導
    Done --> Waiting: Aで次の商品を読み計測開始
    Done --> Ready: Aの終了操作または他方式の完了
```

- VisionKit の `DataScannerViewController` で QR、Code 128、EAN-13、EAN-8 を認識します。認識できても、登録対象はチェック桁が正しい8桁・13桁のJAN、デモ用の荷物と棚はあらかじめ定義したIDだけです。
- iPhone単体では中央から42ポイント以内の最寄りのコードを選びます。Aはプレビュー短辺の24%以上で60ms待機し、単独で36%以上なら追加待機を省きます。Bは30%以上で180ms待機します。複数候補ではどちらも次点の1.25倍以上が必要です。大きさはQRでは短辺、細長いJANでは長辺を使います。
- Aは照合まで案内を維持し、iPhoneとBは原則2秒表示します。消えても照合待ちは続き、再表示や誤照合で開始時刻は変わりません。Aでは別の商品で処理中の荷物を置き換えます。一度正解した後は同一JANのスキャンでも次の1個を開始します。正しい棚を読み取ると振動し、眼鏡には約1秒間「○」を表示します。
- Aは初回の正解だけを完了件数と時間に加算し、その後の棚の再照合でも案内を再開できます。完了はコードの一致を示します。商品を実際に棚へ置いたかどうかは検知しません。

## 3. 方向の決め方

机の奥を1、手前を2とします。例えば荷物 P03 の行き先は C1 です。

| 位置 | 左 | 中央 | 右 |
|---|---|---|---|
| 奥・上段 | A1 | B1 | **C1** |
| 手前・下段 | A2 | B2 | C2 |

```mermaid
flowchart TD
    Goal["目的地 C1"] --> A["A 固定案内"]
    Goal --> B["B カメラ誘導"]
    A -->|商品を読んだ直後| Center["棚全体の中央から右上"]
    A -->|C2で誤照合| Retry["C2から上"]
    B --> Visible{"C1が映っている？"}
    Visible -->|はい| Direct["画面中央からC1のQRへ誘導"]
    Visible -->|いいえ| Other{"別の既知の棚が映っている？"}
    Other -->|はい| Estimate["棚配置とQRの間隔からC1を推定"]
    Other -->|いいえ| Hide["方向の矢印を消す"]
```

**A 固定案内**はコードの値と配置マスタだけで8方向を決めます。デモのカメラはスキャナーの代役です。今回の実機試行ではAをデモの第一候補にしています。

**B カメラ誘導**は遠くの棚QRも位置推定に利用し、近接判定を通ったコードだけで照合します。方向が150ms安定したら更新し、棚を300ms見失うと方向表示を消します。矢印はiPhoneを動かす方向です。ARKitや頭の向きは使用していません。

目的地が画面外で棚の間隔を推定できない軸では、デモ画面のQR寸法に対する間隔を仮定します。棚の入れ替え、斜め撮影、認識の途切れで方向がずれます。試行ではBの誘導に揺れがあり、実寸での効果は未確認です。

## 4. 保存と計測

| データ | 保持場所と寿命 |
|---|---|
| 模擬荷物6件、棚の3列×2段の配置 | `Sorting.routes` と `ShelfMark.grid` に固定 |
| 商品JANと仕分け先 | `UserDefaults` の `janShelves`。同一JANは同じ行き先。個体識別はしない |
| 接続先ID、拡大表示設定、発表メモ | 端末内の `UserDefaults` / `AppStorage` |
| 処理中の商品・完了数・平均秒・誤照合数・再表示数 | 仕分け画面のメモリ内で3方式別に保持。リセットまたは画面を閉じると破棄 |

平均秒は完了した商品の初回読取から正しい棚の照合まで。初回登録時は登録直後から測ります。iPhone単体とA・Bでは読み取り条件も異なるため、計測値には照準合わせの違いも含まれます。自動ロックは仕分け画面がアクティブな間だけ抑止します。

## 5. 実装をたどる

| ファイル | 担当 |
|---|---|
| [Cue.swift](../Cue/Cue.swift) | 起動、SDK初期化、接続、仕分けへの遷移、発表メモ |
| [SortPanel.swift](../Cue/SortPanel.swift) | モード選択、JAN登録、セッション管理、振動、表示時間 |
| [Reader.swift](../Cue/Reader.swift) | VisionKitの認識イベント、近接判定の待機、Bの誘導更新 |
| [Sorting.swift](../Cue/Sorting.swift) | コード選択、JAN検証、照合、計測、方向計算 |
| [GlassSign.swift](../Cue/GlassSign.swift) | 眼鏡用ビットマップの描画・送信 |
| [SdkFlowObserver.swift](../Cue/SdkFlowObserver.swift) / [NSUserDefaultsDevicePersistence.swift](../Cue/NSUserDefaultsDevicePersistence.swift) | 公式サンプル由来のイベント購読・接続先保存 |
| [Tests/main.swift](../Tests/main.swift) | 照合、近接候補、方向推定、方式別集計、JANのロジックテスト |

## 6. 仕分け専用アプリにする場合の検討案

以下は将来案です。現在のCueには外付けスキャナー接続やWMS連携はありません。

```mermaid
flowchart LR
    Scanner["業務用スキャナー"] -->|商品ID・棚ID| App["仕分け専用アプリ"]
    App <-->|仕分け先取得・実績登録| WMS["倉庫管理システム"]
    App --> SDK["公式SDK"] --> Glass["SABERA"]
```

- 発表メモと仕分けの入口を分け、専用アプリでは接続確認から仕分け開始まで直接進めるようにする。名称、アイコン、Bundle Identifier、既存の登録データの扱いは未決定。
- スキャナーの入力と業務判定を分ける。コードの値しか得られない機器にはAを使い、Bは画像内の座標が得られる場合に限定する。
- 実運用では同じJANの商品でも荷物別に行き先が変わる可能性があるため、WMSが発行する荷物IDとの対応と二重登録防止を設計する。
