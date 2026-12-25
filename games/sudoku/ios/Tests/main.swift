import Foundation

let empty = Array(repeating: 0, count: 81)
precondition(Game.count(empty) == 2)
for other in [1, 9, 10] {
  var invalid = empty
  invalid[0] = 1
  invalid[other] = 1
  precondition(Game.count(invalid) == 0)
}

for i in 0..<150 {
  var game = Game(i % 5)
  precondition(Game.count(game.clues) == 1 && Game.count(game.solution) == 1)
  precondition(game.empty > 0 && game.empty <= Game.blanks[i % 5])
  let start = game.selected
  game.selected = game.clues.firstIndex(where: { $0 != 0 })!
  game.enter(0)
  precondition(game.history.isEmpty)
  game.selected = start
  game.enter(3, note: true)
  precondition(game.position.notes[start].contains(3))
  game.enter(0)
  precondition(game.position.notes[start].isEmpty)
  game.position = game.history.removeLast()
  precondition(game.position.notes[start].contains(3))
  game.enter(game.solution[start] % 9 + 1)
  game.hint()
  precondition(game.position.cells[start] == game.solution[start])
  let restored = try JSONDecoder().decode(Game.self, from: JSONEncoder().encode(game))
  precondition(
    restored.position.cells == game.position.cells && restored.history.count == game.history.count)
  for _ in 0..<81 where !game.won { game.hint() }
  precondition(game.won && game.empty == 0 && game.history.count <= 50)
}

for mask in Game.expertMasks {
  let canonical = (0..<81).map { i -> Int in
    let r = i / 9
    return (r * 3 + r / 3 + i % 9) % 9 + 1
  }
  let clues = zip(mask, canonical).map { $0.0 == "0" ? 0 : $0.1 }
  precondition(Game.count(clues) == 1 && clues.filter { $0 == 0 }.count == 57)
}
var g = Game(3)
precondition(g.empty == 24)
g.fillNotes()
for i in g.clues.indices where g.clues[i] == 0 {
  let allowed = Set(1...9).subtracting(Game.peers[i].map { g.clues[$0] })
  precondition(g.position.notes[i] == allowed && allowed.contains(g.solution[i]))
}
let notes = g.position
g.undo()
precondition(g.position.notes.allSatisfy { $0.isEmpty })
g.redo()
precondition(g.position == notes)
g.undo()
g.enter(g.solution[g.selected])
precondition(g.future == nil)
g.seconds = 42
for i in g.clues.indices where g.clues[i] == 0 {
  g.selected = i
  g.enter(g.solution[i])
}
precondition(g.won && g.records?[3]?.best == 42)
g.start(3)
while !g.won { g.hint() }
precondition(g.records?[3]?.best == 42 && g.records?[3]?.clears == 2)
g.start(4)
let data = try JSONEncoder().encode(g)
let resumed = try JSONDecoder().decode(Game.self, from: data)
precondition(resumed.records?[3]?.clears == 2 && resumed.level == 4)
var old = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Game(2))) as! [String: Any]
old.removeValue(forKey: "hints")
let legacy = try JSONDecoder().decode(Game.self, from: JSONSerialization.data(withJSONObject: old))
precondition(legacy.level == 2 && legacy.hints == nil)
print("150 puzzles, all expert masks, notes, history, records and migration passed")
