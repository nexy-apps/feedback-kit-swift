# FeedbackKit

Pin シリーズの macOS のアプリの中に出す「不具合の報告・改善の依頼」のフォームの部品（Swift Package）です。

<p>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-PolyForm%20Shield%201.0.0-blue.svg" alt="PolyForm Shield License 1.0.0"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-lightgrey.svg" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-6.2-orange.svg" alt="Swift 6.2">
</p>

> **English:** FeedbackKit is a Swift package that shows an in-app "bug report / feature request" form for the Pin series of macOS apps. It sends reports to a relay that turns them into GitHub Issues. The UI is in Japanese.

アプリのメニューから呼ぶとフォームのウインドウが開き、書いた中身を中継（受け付けの窓口）に送ります。中継が、そのアプリのリポジトリに GitHub の Issue を作ります。

- 上のタブで「不具合」か「改善の依頼」を選ぶ（書きかけはタブを切り替えても消えない）
- ウインドウを閉じても、書きかけと画像はアプリを終えるまで残る。赤い字や送れなかったときの知らせは消え、開き直すと知らせのない画面から続きを書ける
- ウインドウは開くたびに、いまマウスのある画面の真ん中に出る（すでに開いているときは動かさない）。大きさは覚えていて、アプリを終えても Mac を再起動しても残る（アプリの UserDefaults の `app.nexy.feedback-kit.window-size`）
- 版・ビルド番号・macOS の版・Mac の種類（Apple Silicon か Intel）を自分で集め、アプリが渡す設定と一緒に送る前に見せる（不具合・改善の依頼のどちらでも同じものを付ける）。「一緒に送る情報（〇件）」は初めは閉じた 1 行で、押すと中身の一覧が開く（フォームを開くたびに閉じた状態から始める）
- 画像はドラッグ・⌘V・ファイルを選ぶ、で 3 枚まで。長い辺 2000 px ほど・1 MiB 以下の JPEG に縮め、位置情報などの付加情報を消してから送る
- 送れたら「受け付けました」と、Issue のページへの「経過を見る」のリンクを出す

部品には秘密のもの（鍵など）は入っていません。中継の URL は各アプリが渡します。

## 読み込み方

Swift Package Manager で、版を決めて読み込みます。

```swift
// Package.swift で読み込むとき
dependencies: [
    .package(url: "https://github.com/nexy-apps/feedback-kit-swift.git", from: "0.1.0"),
],
targets: [
    .target(name: "MyApp", dependencies: [
        .product(name: "FeedbackKit", package: "feedback-kit-swift"),
    ]),
]
```

project.yml で読み込むとき：

```yaml
packages:
  FeedbackKit:
    url: https://github.com/nexy-apps/feedback-kit-swift.git
    from: 0.1.0
targets:
  MyApp:
    dependencies:
      - package: FeedbackKit
```

## 使い方

入口は `FeedbackForm.show` の 1 つだけです。呼ぶとフォームのウインドウが開きます（すでに開いていれば前に出します）。

```swift
import FeedbackKit

// メニューの「不具合の報告・改善の依頼…」から呼ぶ
FeedbackForm.show(
    appID: "app.nexy.Pinshelf",
    appName: "Pinshelf",
    endpoint: URL(string: "https://feedback.example.workers.dev")!,
    settings: [
        FeedbackSetting(name: "出し方：ドラッグを始めたら、画面の端に棚を出す", value: "オン"),
        FeedbackSetting(name: "出し方：ドラッグ中にマウスを振ったら、棚を出す", value: "オフ"),
    ]
)
```

| 渡すもの | 中身 |
|---|---|
| `appID` | アプリの ID。Bundle ID と同じ文字（大文字と小文字も区別する）。開発用の版（`.dev` の付く Bundle ID）でも本番の ID を渡す |
| `appName` | 画面に出すアプリの名前 |
| `endpoint` | 中継の URL。部品が `/api/reports` を足して送る |
| `settings` | 報告に付ける、アプリごとの大事な設定（不具合・改善の依頼のどちらにも付ける）。設定の画面と同じ言葉で「タブの名前：項目の名前」と書き、値も画面に出ているもの（オン／オフ・選んだものの名前）にする。呼ぶたびにいまの値を渡す |

自動で付ける情報は合わせて 20 個まで、名前は 60 文字・値は 200 文字までです（部品が集める 3 個を除くと、設定は 17 個まで）。超えた分は部品が切ります。

### アプリの側で要るもの

- サンドボックスで動かすアプリは、entitlements に次を入れる
  - `com.apple.security.network.client`（送るため）
  - `com.apple.security.files.user-selected.read-only` か `read-write`（「ファイルを選ぶ」で画像を選ぶため）
- 中継の URL は Info.plist（`NexyFeedbackEndpoint` など）に書いて読み、`endpoint` に渡す

## 送る中身

`POST {endpoint}/api/reports` に multipart/form-data で送ります。

| 部分 | 中身 |
|---|---|
| `report` | JSON（`application/json`）。`schemaVersion`・`app`・`platform`（いつも `macos`）・`kind`・`title`・`fields`・`context`・`clientId` |
| `image` | JPEG（`image/jpeg`）。0〜3 個。ファイル名は `image-1.jpg` のような決まった名前（元のファイル名は送らない） |

- 文は前後の空白と改行を消してから送る。書かなかった任意の項目は `fields` に入れない
- `clientId` は初めて送るときに UUID を作り、UserDefaults にとっておく。次からは同じものを送る
- 30 秒で打ち切る

## 試し方

```sh
swift test
```

通信は偽物に差し替えて試すので、中継がなくても通ります。

| 環境変数 | 中身 |
|---|---|
| `FEEDBACK_KIT_E2E_ENDPOINT` | 入れると、その中継（例 `http://localhost:8787`）に実際に送る試しも動く。`FEEDBACK_KIT_E2E_APP_ID` でアプリの ID を変えられる |
| `FEEDBACK_KIT_SNAPSHOT_DIR` | 入れると、フォームの画面を PNG に描き出す（見た目を目で確かめるため） |

`Examples/FeedbackKitDemo` は、部品を手元で動かして見るための見本のアプリです。

```sh
cd Examples/FeedbackKitDemo
FEEDBACK_KIT_ENDPOINT=http://localhost:8787 swift run
```

## ライセンス

[PolyForm Shield License 1.0.0](LICENSE)
