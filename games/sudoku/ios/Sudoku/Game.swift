import Foundation

struct Game: Codable {
  static let levels = ["簡単", "普通", "難しい"]
  static func related(_ i: Int, _ j: Int) -> Bool {
    i / 9 == j / 9 || i % 9 == j % 9 || (i / 27 == j / 27 && i % 9 / 3 == j % 9 / 3)
  }
  static let peers = (0..<81).map { i in (0..<81).filter { $0 != i && related(i, $0) } }

  // Stop after a second solution. Branch on the most constrained cell.
  static func count(_ board: [Int]) -> Int {
    var masks = Array(repeating: 0, count: 27)
    var grid = board
    func units(_ i: Int) -> [Int] { [i / 9, 9 + i % 9, 18 + i / 27 * 3 + i % 9 / 3] }
    for i in grid.indices where grid[i] != 0 {
      let bit = 1 << grid[i]
      for u in units(i) {
        if masks[u] & bit != 0 { return 0 }
        masks[u] |= bit
      }
    }
    func search() -> Int {
      var best = -1
      var choices = 1023
      for i in grid.indices where grid[i] == 0 {
        let available =
          1022 & ~(masks[i / 9] | masks[9 + i % 9] | masks[18 + i / 27 * 3 + i % 9 / 3])
        if available == 0 { return 0 }
        if available.nonzeroBitCount < choices.nonzeroBitCount {
          best = i
          choices = available
          if choices.nonzeroBitCount == 1 { break }
        }
      }
      if best < 0 { return 1 }
      var total = 0
      let groups = units(best)
      while choices != 0 {
        let bit = choices & -choices
        choices ^= bit
        grid[best] = bit.trailingZeroBitCount
        for u in groups { masks[u] |= bit }
        total += search()
        for u in groups { masks[u] ^= bit }
        grid[best] = 0
        if total >= 2 { return 2 }
      }
      return total
    }
    return search()
  }

  struct Position: Codable {
    var cells: [Int]
    var notes = Array(repeating: Set<Int>(), count: 81)
  }
  let level: Int
  let solution: [Int]
  let clues: [Int]
  var position: Position
  var history = [Position]()
  var selected: Int
  var seconds = 0
  var won: Bool { position.cells == solution }
  var empty: Int { position.cells.filter { $0 == 0 }.count }
  var time: String { String(format: "%02d:%02d", seconds / 60, seconds % 60) }

  init(_ level: Int) {
    self.level = level
    func order() -> [Int] {
      (0..<3).shuffled().flatMap { group in (0..<3).shuffled().map { group * 3 + $0 } }
    }
    let rows = order()
    let cols = order()
    let numbers = (1...9).shuffled()
    var puzzle = [Int]()
    for r in rows {
      for c in cols { puzzle.append(numbers[(3 * r + r / 3 + c) % 9]) }
    }
    solution = puzzle
    var left = [36, 46, 54][level]
    for i in puzzle.indices.shuffled() {
      puzzle[i] = 0
      if Self.count(puzzle) == 1 { left -= 1 } else { puzzle[i] = solution[i] }
      if left == 0 { break }
    }
    clues = puzzle
    position = Position(cells: puzzle)
    selected = puzzle.firstIndex(of: 0)!
  }

  mutating func enter(_ n: Int, note: Bool = false) {
    let i = selected
    guard !won, clues[i] == 0 else { return }
    if note && position.cells[i] != 0 { return }
    history.append(position)
    if history.count > 50 { history.removeFirst() }
    if note && n != 0 {
      if !position.notes[i].insert(n).inserted { position.notes[i].remove(n) }
    } else {
      position.cells[i] = n
      position.notes[i] = []
      for j in Self.peers[i] { position.notes[j].remove(n) }
    }
  }

  mutating func hint() {
    guard !won else { return }
    if position.cells[selected] == solution[selected] {
      selected = solution.indices.first { solution[$0] != position.cells[$0] }!
    }
    enter(solution[selected])
  }

  static var file: URL { URL.applicationSupportDirectory.appending(path: "game.json") }
  func save() {
    do {
      try FileManager.default.createDirectory(
        at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
      try JSONEncoder().encode(self).write(to: Self.file, options: .atomic)
    } catch { print("保存に失敗しました", error) }
  }
  static func load() -> Game {
    if let data = try? Data(contentsOf: file),
      let game = try? JSONDecoder().decode(Game.self, from: data)
    {
      return game
    }
    return Game(0)
  }
}
