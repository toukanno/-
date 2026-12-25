# すみれナンプレ

[ブラウザ版](../)と同じルールで遊べる、iOS 17以降のiPhone向けSwiftUIアプリです。通信やアカウント登録は不要です。

- 3段階の難易度から選択。問題を生成するときに解が1つであることを確認します。
- 同じ数字や関連するマスを強調し、重複は赤で表示します。
- 候補メモ、最大50手の取り消し、ヒント、答え合わせ、一時停止、自動保存に対応します。

## 開発

Xcodeで Sumire.xcodeproj を開き、Sumire スキームとiPhoneシミュレータを選んで実行します。実機では署名チームと利用可能なBundle IDを設定してください。プロジェクト設定を変更する場合は project.yml を編集し、XcodeGen で再生成します。

ゲームロジックのテストはこのディレクトリで実行できます。

```sh
swiftc -O Sudoku/Game.swift Tests/main.swift -o "$TMPDIR/sumire-tests"
"$TMPDIR/sumire-tests"
```

[遊び方とサポート](https://toukanno.github.io/-/games/sudoku/ios/support.html) · [プライバシーポリシー](https://toukanno.github.io/-/games/sudoku/ios/support.html#privacy)
