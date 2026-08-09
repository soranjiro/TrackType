# TrackType Prototype 0.1

Macの**トラックパッドだけで操作と文字入力を完結させる**アイデアを試すための、macOS向けSwiftプロトタイプです。

このZIPでは特に、実現上いちばん不確実性の高い2点を実際に触れる形にしています。

1. **Swipe Input** — トラックパッド面をQWERTYキーボードとみなし、1本指で単語をなぞって英単語を入力する。
2. **Command Pad** — トラックパッド上の8方向スワイプで、アプリ切替・Mission Control・Copy/Paste・Undo/Redoなどを実行する。

> これは研究用プロトタイプです。配布用に署名・公証された完成アプリではありません。

## 必要なもの

- Mac + 内蔵トラックパッド、またはMagic Trackpad
- macOS 14以降を想定
- Xcode（Swiftコンパイラを使うため）

外部ライブラリはありません。

## 最短の起動方法

1. ZIPを展開します。
2. `BuildAndRun.command` をダブルクリックします。
3. macOSに止められた場合は、右クリック → **開く** を使ってください。
4. Terminalが開き、自動テスト → Release build → `TrackType.app` 作成 → 起動まで行います。
5. メニューバーに **⌁T** が現れます。

スクリプトはソースからその場でアプリを生成するため、中身を確認してから実行できます。

## Swipe Inputを試す

1. TextEdit、メモ、Safariなどでテキスト入力欄にカーソルを置きます。
2. メニューバーの `⌁T` → **Start Swipe Input**。
3. 最初だけ、macOSの **プライバシーとセキュリティ → アクセシビリティ** でTrackTypeを許可してください。
4. 全画面オーバーレイにQWERTYが表示されます。
5. その表示を「物理トラックパッド面の地図」だと思って、1本指で単語を一筆書きします。
6. 指を離すと、最有力候補 + Space が元のアプリへ送られます。

最初は次の単語で試すのがおすすめです。

`hello` / `world` / `quick` / `mouse` / `keyboard` / `trackpad` / `typing` / `window` / `search` / `copy` / `paste`

### Swipe Inputの操作

- 1本指スワイプ → 単語推定
- 1本指の短いタップ → 最寄りの1文字を入力
- 候補バーをクリック → 直前の単語をその候補に置換
- 2本指で左へ大きくスワイプ → 直前に挿入した単語を削除
- 右上の `×` → 終了
- 3本指タップ → 終了を試みる（macOS標準ジェスチャー設定によってはOS側が先に取ります）

## Command Padを試す

テキスト入力欄やFinderなど、操作したいアプリを前面にしてから、`⌁T` → **Start Command Pad** を選びます。

トラックパッドに1本指を置き、方向へスワイプして離します。

| 方向 | コマンド |
|---|---|
| ↑ | Mission Control (`Control + ↑`) |
| ↓ | App Exposé (`Control + ↓`) |
| → | 次のアプリ (`Command + Tab`) |
| ← | 前のアプリ (`Shift + Command + Tab`) |
| ↗ | Copy (`Command + C`) |
| ↘ | Paste (`Command + V`) |
| ↙ | Undo (`Command + Z`) |
| ↖ | Redo (`Shift + Command + Z`) |

macOS側でMission Controlのショートカットを変更している場合、↑/↓はその設定に合わせてコードを変える必要があります。

## 実験的な「右クリック長押し」起動

`⌁T` → **Experimental: Right-click Hold Trigger** をONにすると、約0.42秒の右クリック長押しでSwipe Inputを開こうとします。

この実装は`NSEvent`のグローバルモニタを使う安全寄りの試作なので、**元の右クリックを抑止できません**。コンテキストメニューが一瞬開く可能性があります。完成版ではAccessibility許可の下でQuartz Event Tapを使い、「短い右クリックだけ再送 / 長押しはコマンドモードへ」という状態機械に置き換える予定です。

## 単語を増やす

`CustomWords.txt` に英単語を1行1語で追加してください。`BuildAndRun.command`を再実行するとアプリ内へコピーされます。

大量の辞書を無差別に入れると似た軌跡の候補が増えて精度が落ちます。実用版では頻度辞書と言語モデルを組み合わせるべきです。

## 現在の認識方式

- QWERTYの各キーをトラックパッドの正規化座標 `(0...1, 0...1)` に配置
- 指軌跡を48点へ再サンプリング
- 候補単語の理想軌跡との形状距離を計算
- 始点・終点の距離を追加評価
- 軌跡が通過した最寄りキー列と候補語の編集距離を追加評価
- 小さな語頻度ボーナスを加えてTop-5を生成

`good` と `god` のような連続同一文字は軌跡だけでは本質的に区別しにくいです。完成版ではキー上の滞在時間、微小なループ、文脈言語モデルを追加します。

## 自動テスト

`RunTests.command` をダブルクリックするか、Terminalで以下を実行します。

```bash
swift run TrackTypeCoreTests
```

テストはXCTestを使わない自己検証実行ファイルとして実装しているため、XcodeをインストールしていないMacのCommand Line Tools環境でも実行できます。

現在含まれるテスト:

- 既知語のTop-1認識
- 座標ノイズを加えた複数パターンでTop-3認識率90%以上
- 8方向ジェスチャー分類

## 権限について

TrackTypeは生成したキーボードイベントを元のアプリへ送るため、macOSのAccessibility許可が必要です。

`swift run TrackTypeApp` で直接起動した場合、macOSがTrackTypeではなくTerminal/Xcode側への許可を求める場合があります。`BuildAndRun.command`から作成した`TrackType.app`を使う方が分かりやすいです。

## ソース構成

```text
TrackTypePrototype/
├── Package.swift
├── BuildAndRun.command
├── RunTests.command
├── CustomWords.txt
├── Sources/
│   ├── TrackTypeCore/
│   │   ├── Geometry.swift
│   │   ├── QWERTYLayout.swift
│   │   ├── SwipeDecoder.swift
│   │   ├── GestureEngine.swift
│   │   └── Lexicon.swift
│   └── TrackTypeApp/
│       ├── main.swift
│       ├── AppController.swift
│       ├── EventInjector.swift
│       ├── TrackpadOverlayController.swift
│       ├── TrackpadInputView.swift
│       ├── CommandPadController.swift
│       └── LexiconLoader.swift
└── Tests/TrackTypeCoreTests/
```

## 今回こちらで確認したこと

この作成環境はLinuxなので、物理MacのAppKit/NSTouch部分そのものは実行できません。その代わり以下は実施済みです。

- Swift 6.2.1で`TrackTypeCore`を実コンパイル
- `swift run TrackTypeCoreTests`を実行し、3テストすべて成功
- Release build成功（LinuxではmacOS UI部は条件コンパイルで除外）
- macOS UIソース全ファイルを`swiftc -parse`し、Swift構文エラーがないことを確認
- AppKit側はApple公開APIだけを使う構成

**未確認なのは、物理Mac上でのNSTouchイベント配信、TCC権限、CGEventの各アプリへの相性です。** `BuildAndRun.command`はMac上でデコーダ検証とAppKit側のRelease buildを実行するので、起動前に問題を検出できます。

## Apple APIメモ

この試作で前提としている公開API:

- `NSView.acceptsTouchEvents`, `wantsRestingTouches`, `allowedTouchTypes`
- `NSTouch.normalizedPosition`
- `NSEvent.touches(matching:in:)`
- `CGEvent(keyboardEventSource:virtualKey:keyDown:)`
- `CGEvent.keyboardSetUnicodeString(...)`
- `CGEvent.postToPid(...)`
- `AXIsProcessTrustedWithOptions(...)`

AppleのTouch Events資料では、`normalizedPosition`はトラックパッド等のタッチデバイス上で0〜1に正規化された座標として扱われます。

## 次の段階

実機で触ったあと、特に次を測ると完成版へ進めやすいです。

1. 10〜20語スワイプしたときの誤認識語
2. 指を置いた位置と「押したつもりのキー」の系統的なズレ
3. 2本指/3本指操作が標準ジェスチャーと衝突する箇所
4. Copy/Pasteなどを`postToPid`で受けないアプリ
5. 右クリック長押しの適切な時間
6. 日本語をローマ字QuickPathにした場合の区切りと変換操作

このデータを元に、次版では「常用できる入力システム」へ寄せられます。
