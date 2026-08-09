# TrackType Prototype

Macのトラックパッドだけで、文字入力とアプリ操作を行うためのmacOS向けSwiftプロトタイプです。

トラックパッドをQWERTYキーボードに見立てて単語をなぞる **Swipe Input** と、8方向のスワイプでシステム操作を実行する **Command Pad** を試せます。

> [!WARNING]
> これは研究・検証用のプロトタイプです。署名・公証済みの完成アプリではなく、入力精度やアプリ互換性も保証されません。

## できること

- **Swipe Input** — 1本指でQWERTY配列上の単語をなぞり、推定した英単語を入力
- **Command Pad** — 8方向のスワイプでMission Control、アプリ切替、Copy/Paste、Undo/Redoを実行
- **候補選択** — 推定結果のTop-5候補を表示し、候補をクリックして直前の入力を置換
- **カスタム辞書** — `CustomWords.txt` に単語を追加して認識候補を拡張

外部ライブラリは使用していません。

## 必要なもの

- macOS 14以降
- Macの内蔵トラックパッド、またはMagic Trackpad
- Swiftコンパイラを含むXcodeまたはCommand Line Tools

## 起動する

1. リポジトリをクローンするか、ZIPを展開します。
2. プロジェクトのルートで `BuildAndRun.command` をダブルクリックします。
3. macOSに止められた場合は、ファイルを右クリックして **開く** を選びます。
4. 自動テストとReleaseビルドが実行され、`TrackType.app` が作成・起動します。
5. メニューバーに `⌁T` が表示されたら起動完了です。

スクリプトはソースからアプリを生成します。実行前に内容を確認できます。

### Terminalから実行する

```bash
./BuildAndRun.command
```

Makefileを使う場合は次のコマンドも利用できます。

```bash
make up       # テスト、Releaseビルド、アプリ起動
make build    # Releaseビルドのみ
make down     # 実行中のTrackTypeを停止
```

## Swipe Inputを試す

1. TextEdit、メモ、Safariなどでテキスト入力欄にカーソルを置きます。
2. 次のいずれかでSwipe Inputを開きます。
   - `Control + Option + Space` を押す
   - メニューバーの `⌁T` → **Start Swipe Input** を選ぶ
3. 初回起動時は、macOSの **システム設定 → プライバシーとセキュリティ → アクセシビリティ** でTrackTypeを許可します。
4. 表示されたQWERTY配列で、最初の文字を1回クリックします。
5. クリックを押し続けず、入力したい文字の上へポインタを順番に移動します。
6. 最後の文字をクリックすると候補が表示され、0.5秒後に最有力候補とSpaceが元のアプリへ自動入力されます。

従来どおり、最初の文字から最後の文字までクリックしたままドラッグし、最後に離す操作でも入力できます。例えば `he` は、画面上のHをクリック → Eへ移動 → Eをクリック、です。

Swipe Inputはフォーカスを取得しないパネルとして表示されるため、元のテキスト入力欄のカーソルは維持されます。`Control + Option + Space`をもう一度押すと閉じます。

最初は次の単語がおすすめです。

`hello` / `world` / `quick` / `mouse` / `keyboard` / `trackpad` / `typing` / `window` / `search` / `copy` / `paste`

### Swipe Inputの操作

- 最初の文字をクリック → 文字をなぞる → 最後の文字をクリック — 単語を推定
- QWERTY配列上をクリック＆ドラッグ — 同じく単語を推定
- 候補が表示されたまま0.5秒待つ — 最有力候補を自動入力
- 待機中に候補をクリック — その候補をすぐ入力
- 候補バーをクリック — 直前の単語をその候補に置換
- `Control + Option + Space`を再度押す — 終了
- 右上の `×` — 終了

### メニューを使わずに開く

`Control + Option + Space`で開閉できます。2本指長押しは副ボタンクリックの設定やアプリ側のコンテキストメニューと競合し、安定しなかったため廃止しました。

## Command Padを試す

操作したいアプリを前面にしてから、メニューバーの `⌁T` → **Start Command Pad** を選びます。トラックパッドに1本指を置き、方向へスワイプして離してください。

| 方向 | コマンド |
| --- | --- |
| ↑ | Mission Control (`Control + ↑`) |
| ↓ | App Exposé (`Control + ↓`) |
| → | 次のアプリ (`Command + Tab`) |
| ← | 前のアプリ (`Shift + Command + Tab`) |
| ↗ | Copy (`Command + C`) |
| ↘ | Paste (`Command + V`) |
| ↙ | Undo (`Command + Z`) |
| ↖ | Redo (`Shift + Command + Z`) |

Mission ControlやApp ExposéのショートカットをmacOS側で変更している場合は、↑/↓の割り当ても変更が必要です。

## 単語を追加する

`CustomWords.txt` に英単語を1行1語で追加し、`BuildAndRun.command` を再実行してください。ビルド時に辞書がアプリ内へコピーされます。

大量の単語を無差別に追加すると、似た軌跡の候補が増えて精度が落ちることがあります。実用化する場合は、頻度辞書や言語モデルとの組み合わせが必要です。

## 仕組み

- QWERTYの各キーをトラックパッドの正規化座標 `(0...1, 0...1)` に配置
- 指の軌跡を48点へ再サンプリング
- 候補単語の理想軌跡との形状距離を計算
- 始点・終点の距離、通過したキー列との編集距離を加味
- 語頻度ボーナスを加えてTop-5候補を生成

`good` と `god` のような連続同一文字は、軌跡だけでは区別しにくい場合があります。今後はキー上の滞在時間、微小なループ、文脈に基づく言語モデルなどを追加する余地があります。

## テストと開発

デコーダのテストは次のいずれかで実行できます。

```bash
./RunTests.command
```

```bash
swift run -c debug TrackTypeCoreTests
```

XCTestではなく自己検証用の実行ファイルとして実装しているため、Xcodeをインストールしていない環境でもCommand Line Toolsがあればコアロジックを検証できます。

現在のテスト対象:

- 既知語のTop-1認識
- 座標ノイズを加えた複数パターンでのTop-3認識率
- 8方向ジェスチャー分類

## 権限と既知の制限

TrackTypeは生成したキーボードイベントを元のアプリへ送るため、macOSのアクセシビリティ許可が必要です。`swift run TrackTypeApp` で直接起動すると、macOSがTrackTypeではなくTerminalやXcodeに許可を求める場合があります。通常は `BuildAndRun.command` で作成した `TrackType.app` を許可してください。

開発証明書がない環境では、アプリはアドホック署名されます。ソース変更後に再ビルドすると署名ハッシュが変わり、アクセシビリティ設定でTrackTypeが有効に見えても許可が古くなっている場合があります。その場合は、一覧から古いTrackTypeを削除し、現在の `TrackType.app` を `+` ボタンで追加してからアプリを終了・再起動してください。

また、以下の制限があります。

- macOS専用です
- 文字入力は現在英単語中心です
- アプリによっては生成したキーボードイベントを受け付けない場合があります
- macOS標準のトラックパッドジェスチャーと競合する場合があります
- 署名・公証・自動アップデートには対応していません

## プロジェクト構成

```text
TrackTypePrototype/
├── Package.swift
├── BuildAndRun.command
├── RunTests.command
├── Makefile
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

## 公開API

このプロトタイプは、macOSに標準搭載されている次のAPIを使用します。

- `NSView.wantsRestingTouches` / `allowedTouchTypes`
- `NSTouch.normalizedPosition`
- `NSEvent.touches(matching:in:)`
- `CGEvent(keyboardEventSource:virtualKey:keyDown:)`
- `CGEvent.keyboardSetUnicodeString(...)`
- `CGEvent.postToPid(...)`
- `AXIsProcessTrustedWithOptions(...)`

## 今後の検証候補

実機で試した結果をもとに、次の点を測定すると改善方針を立てやすくなります。

1. 10〜20語スワイプしたときの誤認識語
2. 指を置いた位置と、意図したキー位置との系統的なズレ
3. クリック＆ドラッグ時の移動量と入力精度の関係
4. `postToPid` によるCopy/Pasteを受け付けないアプリ
5. 全画面パネルの大きさと候補選択の操作性
6. 日本語入力をローマ字スワイプにした場合の区切りと変換操作
