import Foundation

struct Game: Codable {
  // Preserve the level IDs stored by version 1.0.
  static let levels = ["簡単", "普通", "難しい", "入門", "達人"]
  static let levelOrder = [3, 0, 1, 2, 4]
  static let blanks = [36, 46, 54, 24, 57]
  static let details = ["少しずつ手順を覚える", "候補を絞って進める", "メモを活用して挑戦", "空きマスが少なく、初めての方に", "候補の組み合わせを読み解く"]

  // Each mask has one solution and leaves at least 16 cells after
  // exhausting naked and hidden singles on the canonical grid.
  static let expertMasks = [
    "000000100001010000100001110101010001000001100100010010011000100100000000011010001",
    "001010101000001011000100000000010111000001001100010100000001010100100000001010100",
    "011100010000001010000100100000001110000010010101100000001100000010001011100010000",
    "100010001001100110100000000110000101010000000000111010000100000000101010010000101",
    "010001001100001000000100110000001000100000011110000100000100110010101000001001010",
    "010001110000000011000101000101100011000000101000010000001000001100010101000000110",
    "010100000001100100000001010101110010011000001000000100010111000110000101000000000",
    "000100001010000100010001010001110000001000000111000001100001001110110000010000001",
    "011100000000011100000000000100101100100100010011010000000010100101110000000001010",
    "110000000010100001001000011100001010000100001100010010000101000001011100000001010",
    "110010100000011101001000000001101000001010000100000010011100000000010000010100101",
    "000011000000101100100010011100000010011100100000011000000000100100011000000001011",
    "000101111000000001000011100110000000101110100000001000110000001001010000100100000",
    "111001000000010000001010100000101100000001011010100100100011100100000010001000000",
    "000100100000010001001100110100100000000011000001101010101010001010100010000001000",
    "101000001100000010010000111000101000000011100001000010100011101000000110001000000",
    "011010100000001100000110000001101010100011000100000010000000001111000000000110100",
    "000000100000111100001001010110010001111100000100000000010000100000101000000100011",
    "000000000001000110111000001011100000010100010000000101100110010010000001101100000",
    "110000001001000000000000110000111000011000001000110100000001101000010000101100110",
    "100011000001001000010010100011000101001110000000000100010001001000100101000000110",
    "010100000010001110001000001010110000000100101011000100000110000001000101011000000",
    "000001100100010001110110000101010000010011000000000100100001001000000010110001100",
    "110100010010000111001000000001010000101011000010100000001010100100010000010000001",
  ]
  struct Record: Codable {
    var clears = 0
    var best: Int?
  }
  var records: [Int: Record]?
  var hints: Int?
  var future: [Position]?

  mutating func start(_ id: Int) {
    let saved = records
    self = Game(id)
    records = saved
  }
  mutating func undo() {
    guard !won, let previous = history.popLast() else { return }
    if future == nil { future = [] }
    future?.append(position)
    position = previous
  }
  mutating func redo() {
    guard !won, let next = future?.popLast() else { return }
    history.append(position)
    position = next
  }
  mutating func commit(_ next: Position) {
    guard !won, next != position else { return }
    future = nil
    history.append(position)
    if history.count > 50 { history.removeFirst() }
    position = next
    if won {
      var record = records?[level] ?? Record()
      record.clears += 1
      if hints == 0 { record.best = min(seconds, record.best ?? seconds) }
      if records == nil { records = [:] }
      records?[level] = record
    }
  }
  mutating func fillNotes() {
    var next = position
    for i in next.cells.indices where next.cells[i] == 0 {
      next.notes[i] = Set(1...9).subtracting(Self.peers[i].map { position.cells[$0] })
    }
    commit(next)
  }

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

  struct Position: Codable, Equatable {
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
    hints = 0
    if level == 4 {
      let mask = Array(Self.expertMasks.randomElement()!)
      for i in puzzle.indices where mask[rows[i / 9] * 9 + cols[i % 9]] == "0" { puzzle[i] = 0 }
    } else {
      var left = Self.blanks[level]
      for i in puzzle.indices.shuffled() {
        puzzle[i] = 0
        if Self.count(puzzle) == 1 { left -= 1 } else { puzzle[i] = solution[i] }
        if left == 0 { break }
      }
    }
    clues = puzzle
    position = Position(cells: puzzle)
    selected = puzzle.firstIndex(of: 0)!
  }

  mutating func enter(_ n: Int, note: Bool = false) {
    let i = selected
    guard !won, clues[i] == 0 else { return }
    if note && position.cells[i] != 0 { return }
    var next = position
    if note && n != 0 {
      if !next.notes[i].insert(n).inserted { next.notes[i].remove(n) }
    } else {
      next.cells[i] = n
      next.notes[i] = []
      for j in Self.peers[i] { next.notes[j].remove(n) }
    }
    commit(next)
  }

  mutating func hint() {
    guard !won else { return }
    if position.cells[selected] == solution[selected] {
      selected = solution.indices.first { solution[$0] != position.cells[$0] }!
    }
    hints = (hints ?? 0) + 1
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
