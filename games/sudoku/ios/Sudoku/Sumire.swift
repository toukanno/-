import SwiftUI

@main struct Sumire: App {
  var body: some Scene { WindowGroup { Play() } }
}

struct Play: View {
  @Environment(\.scenePhase) var phase
  @State private var game = Game.load()
  @State private var memo = false
  @State private var paused = false
  @State private var newGame = false
  @State private var stats = false
  @State private var help = false
  @State private var message = ""
  @State private var alert = false
  private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
  private let violet = Color.indigo
  private var locked: Bool { paused || game.won }

  var body: some View {
    GeometryReader { geo in
      let side = min(geo.size.width - 28, max(260, geo.size.height - 285), 540)
      ScrollView {
        VStack(spacing: geo.size.height < 700 ? 10 : 20) {
          HStack {
            Image(systemName: "camera.macro").foregroundStyle(violet)
            Text("すみれナンプレ").font(.title2.bold())
            Spacer()
            Button {
              stats = true
            } label: {
              Image(systemName: "chart.bar.fill").font(.title3).frame(width: 40, height: 44)
            }.accessibilityLabel("プレイ記録")
            Button {
              help = true
            } label: {
              Image(systemName: "questionmark.circle").font(.title2).frame(width: 44, height: 44)
            }.accessibilityLabel("遊び方")
          }
          HStack {
            Button {
              newGame = true
            } label: {
              Label(Game.levels[game.level], systemImage: "chevron.down").bold().foregroundStyle(
                violet
              )
              .padding(.horizontal, 14).padding(.vertical, 6).background(
                violet.opacity(0.12), in: Capsule())
            }.accessibilityLabel("難易度を選ぶ、" + Game.levels[game.level])
            Spacer()
            Text(game.won ? "クリア！" : "残り \(game.empty) マス")
            Spacer()
            Button {
              paused.toggle()
            } label: {
              Label(game.time, systemImage: paused ? "play.fill" : "pause.fill").monospacedDigit()
                .frame(minHeight: 44)
            }.disabled(game.won)
          }.font(.subheadline)
          if paused || phase != .active {
            Button("タップして再開") { paused = false }
              .frame(width: side, height: side).background(
                .regularMaterial, in: RoundedRectangle(cornerRadius: 12))
          } else {
            grid(side)
          }
          HStack(spacing: 0) {
            tool("戻す", "arrow.uturn.backward") {
              game.undo()
            }.disabled(game.history.isEmpty)
            tool("進む", "arrow.uturn.forward") { game.redo() }.disabled(
              game.future?.isEmpty != false)
            tool("消す", "delete.left") { game.enter(0) }
            tool("メモ", "pencil", memo) { memo.toggle() }
            tool("自動", "wand.and.stars") { game.fillNotes() }.accessibilityLabel("全マスの候補を自動入力")
            tool("ヒント", "lightbulb") { game.hint() }
            tool("確認", "checkmark.circle") { check() }
          }.disabled(locked)
          HStack(spacing: 3) {
            ForEach(1...9, id: \.self) { n in
              Button {
                game.enter(n, note: memo)
              } label: {
                VStack(spacing: 3) {
                  Text(String(n)).font(
                    .system(size: side / 14, weight: .semibold, design: .rounded))
                  Text(String(max(0, 9 - game.position.cells.filter { $0 == n }.count))).font(
                    .caption2)
                }.frame(maxWidth: .infinity, minHeight: 56)
                  .background(
                    violet.opacity(memo ? 0.2 : 0.09), in: RoundedRectangle(cornerRadius: 9))
              }.accessibilityLabel("数字 \(n)")
            }
          }.disabled(locked)
          Button {
            newGame = true
          } label: {
            Label("新しいゲーム", systemImage: "plus").font(.headline).frame(
              maxWidth: .infinity, minHeight: 34)
          }.buttonStyle(.borderedProminent)
        }.frame(width: side).padding(.vertical, 8).frame(
          maxWidth: .infinity, minHeight: geo.size.height)
      }
    }
    .background(
      LinearGradient(
        colors: [violet.opacity(0.09), Color(uiColor: .systemBackground)], startPoint: .top,
        endPoint: .bottom
      ).ignoresSafeArea()
    )
    .tint(violet)
    .onAppear { game.save() }
    .onChange(of: paused) { if paused { game.save() } }
    .onReceive(tick) { _ in
      if phase == .active && !locked && !help && !newGame && !stats && !alert {
        game.seconds += 1
        if game.seconds.isMultiple(of: 15) { game.save() }
      }
    }
    .onChange(of: phase) { game.save() }
    .onChange(of: game.position.cells) { game.save() }
    .onChange(of: game.position.notes) { game.save() }
    .sensoryFeedback(.success, trigger: game.won) { _, won in won }
    .onChange(of: game.won) { if game.won { check() } }
    .sheet(isPresented: $newGame) {
      NavigationStack {
        List {
          Section {
            ForEach(Game.levelOrder, id: \.self) { id in
              Button {
                game.start(id)
                game.save()
                memo = false
                paused = false
                newGame = false
              } label: {
                HStack(spacing: 16) {
                  HStack(alignment: .bottom, spacing: 2) {
                    ForEach(0..<5, id: \.self) { k in
                      Capsule().fill(
                        k <= Game.levelOrder.firstIndex(of: id)! ? violet : violet.opacity(0.15)
                      )
                      .frame(width: 4, height: CGFloat(8 + k * 5))
                    }
                  }.accessibilityHidden(true)
                  VStack(alignment: .leading, spacing: 4) {
                    Text(Game.levels[id]).font(.headline).foregroundStyle(.primary)
                    Text(Game.details[id]).font(.caption).foregroundStyle(.secondary)
                  }
                  Spacer()
                  Image(systemName: "chevron.right").font(.caption.bold())
                }.padding(.vertical, 7)
              }.buttonStyle(.plain)
            }
          } footer: {
            Text("難易度を選ぶと現在の問題を終了し、新しい問題を始めます。")
          }
        }.navigationTitle("難易度を選ぶ").navigationBarTitleDisplayMode(.inline)
          .toolbar { Button("キャンセル") { newGame = false } }
      }
    }
    .sheet(isPresented: $stats) {
      NavigationStack {
        List {
          Section {
            ForEach(Game.levelOrder, id: \.self) { id in
              let record = game.records?[id] ?? Game.Record()
              HStack {
                Text(Game.levels[id]).bold().frame(width: 64, alignment: .leading)
                Text("\(record.clears) 回").foregroundStyle(.secondary)
                Spacer()
                Label(
                  record.best.map { String(format: "%02d:%02d", $0 / 60, $0 % 60) } ?? "—",
                  systemImage: "trophy"
                )
                .foregroundStyle(violet).monospacedDigit()
              }.padding(.vertical, 6)
            }
          } header: {
            Text("難易度別のクリア回数と最速タイム")
          } footer: {
            Text("最速タイムはヒントを使わずにクリアした場合に記録します。旧版から引き継いだ問題は回数のみ集計します。")
          }
        }.navigationTitle("プレイ記録").navigationBarTitleDisplayMode(.inline)
          .toolbar { Button("閉じる") { stats = false } }
      }.presentationDetents([.medium, .large])
    }
    .alert(message, isPresented: $alert) { Button("OK") {} }
    .alert("遊び方", isPresented: $help) {
      Button("閉じる") {}
    } message: {
      Text(
        "縦・横・太線で囲まれた3×3の枠に、1〜9を一度ずつ入れます。空きマスを選び、下の数字を押してください。小さな数字は残りの個数です。\n\n重複した数字は赤くなります。メモをオンにすると候補を書き込めます。「自動」は全空きマスのメモを現在入れられる候補に置き換えます。「戻す」で元に戻せます。ヒントは選択中のマスか、次に修正が必要なマスを埋めます。時計を押すと一時停止します。"
      )
    }
  }

  func tool(_ title: String, _ icon: String, _ active: Bool = false, _ action: @escaping () -> Void)
    -> some View
  {
    ToolButton(title: title, icon: icon, active: active, action: action)
  }
  struct ToolButton: View {
    @Environment(\.isEnabled) var enabled
    let title: String, icon: String, active: Bool, action: () -> Void
    let violet = Color.indigo
    var body: some View {
      Button(action: action) {
        VStack(spacing: 6) {
          Image(systemName: icon).font(.title3)
          Text(title).font(.caption.bold())
        }.frame(maxWidth: .infinity, minHeight: 56)
          .background(active ? violet : Color.clear, in: RoundedRectangle(cornerRadius: 10))
          .foregroundStyle(active ? Color.white : violet)
      }.opacity(enabled ? 1 : 0.36)
    }
  }

  func check() {
    let cells = game.position.cells
    let wrong = cells.indices.filter { cells[$0] != 0 && cells[$0] != game.solution[$0] }
    if let i = wrong.first { game.selected = i }
    message =
      game.won ? "クリア！  \(game.time)" : wrong.isEmpty ? "ここまで正解です" : "\(wrong.count) マスに間違いがあります"
    alert = true
  }

  func grid(_ side: CGFloat) -> some View {
    VStack(spacing: 0) {
      ForEach(0..<9, id: \.self) { r in
        HStack(spacing: 0) {
          ForEach(0..<9, id: \.self) { c in cell(r * 9 + c, side / 9) }
        }
      }
    }.background(Color(uiColor: .systemBackground))
      .overlay {
        Canvas { context, size in
          for i in 0...9 {
            let p = CGFloat(i) * side / 9
            var lines = Path()
            lines.move(to: CGPoint(x: p, y: 0))
            lines.addLine(to: CGPoint(x: p, y: side))
            lines.move(to: CGPoint(x: 0, y: p))
            lines.addLine(to: CGPoint(x: side, y: p))
            let major = i % 3 == 0
            context.stroke(
              lines, with: .color(.primary.opacity(major ? 0.78 : 0.23)),
              lineWidth: major ? 1.8 : 0.6)
          }
        }.allowsHitTesting(false)
      }
  }

  func cell(_ i: Int, _ width: CGFloat) -> some View {
    let cells = game.position.cells
    let n = cells[i]
    let s = game.selected
    let conflict = n != 0 && Game.peers[i].contains { cells[$0] == n }
    let match = n != 0 && n == cells[s]
    let tint = i == s ? 0.34 : match ? 0.21 : Game.related(i, s) ? 0.085 : 0
    return Button {
      game.selected = i
    } label: {
      ZStack {
        if n != 0 {
          Text(String(n)).font(
            .system(
              size: width * 0.63, weight: game.clues[i] == 0 ? .medium : .semibold, design: .rounded
            )
          )
          .foregroundStyle(conflict ? Color.red : game.clues[i] == 0 ? violet : Color.primary)
        } else {
          ForEach(game.position.notes[i].sorted(), id: \.self) { digit in
            Text(String(digit)).font(.system(size: width * 0.27))
              .offset(
                x: CGFloat((digit - 1) % 3 - 1) * width / 3,
                y: CGFloat((digit - 1) / 3 - 1) * width / 3)
          }
        }
      }.frame(width: width, height: width).background(violet.opacity(tint)).contentShape(
        Rectangle())
    }.buttonStyle(.plain).accessibilityLabel("\(i/9+1)行 \(i%9+1)列 " + (n == 0 ? "空き" : String(n)))
  }
}
