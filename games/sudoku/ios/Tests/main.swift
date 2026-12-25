import Foundation

let empty = Array(repeating: 0, count: 81)
precondition(Game.count(empty) == 2)
for other in [1, 9, 10] {
  var invalid = empty
  invalid[0] = 1
  invalid[other] = 1
  precondition(Game.count(invalid) == 0)
}

for i in 0..<90 {
  var game = Game(i % 3)
  precondition(Game.count(game.clues) == 1 && Game.count(game.solution) == 1)
  precondition(game.empty > 0 && game.empty <= [36, 46, 54][i % 3])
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
print("90 passed")
