# すみれナンプレ

[ブラウザ版](../)と同じルールで遊べる、iOS 17以降のiPhone向けSwiftUIアプリです。通信やアカウント登録は不要です。

- 入門・簡単・普通・難しい・達人の5段階。空きマスの目標は順に24・36・46・54・57マスです。解は1通りです。
- 同じ数字や関連するマスを強調し、重複は赤で表示します。
- 手動・自動の候補メモ、最大50手の取り消しとやり直し、ヒント、答え合わせ、一時停止、自動保存に対応します。
- 難易度ごとにクリア回数とヒントなしの最速タイムを端末内に保存します。

「達人」は、候補が1つのマスと各範囲で置き場所が1つの数字をすべて埋めても16マス以上が残る24種類の問題を使います。行・列は3行・3列のまとまりを保って並べ替え、数字も入れ替えます。

## 開発

Xcodeで Sumire.xcodeproj を開き、Sumire スキームとiPhoneシミュレータを選んで実行します。実機では署名チームと利用可能なBundle IDを設定してください。プロジェクト設定を変更する場合は project.yml を編集し、XcodeGen で再生成します。

ゲームロジックのテストはこのディレクトリで実行できます。

```sh
swiftc -O Sudoku/Game.swift Tests/main.swift -o "$TMPDIR/sumire-tests"
"$TMPDIR/sumire-tests"
```

[遊び方とサポート](https://toukanno.github.io/-/games/sudoku/ios/support.html) · [プライバシーポリシー](https://toukanno.github.io/-/games/sudoku/ios/support.html#privacy)
