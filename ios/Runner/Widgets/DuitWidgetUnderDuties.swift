import Foundation

/// What kind of entry it is, by which it has its colours: the app's
/// `CalendarTone`.
enum DuitUnderTone: String, Sendable {
  case application, deadline, event, opening, neutral
}

/// An appointment, an application or a bookmark over its days.
struct DuitUnderEntry: Hashable, Sendable {
  let first: Date
  let last: Date
  let tone: DuitUnderTone
  /// What may stand for it by the room there is, the best first. Where not
  /// even the last fits, letters leave its end.
  let names: [String]
  /// "채용 마감 이음병원".
  let spoken: String
  /// How many entries it stands for.
  var count = 1

  func isOn(_ day: Date) -> Bool { first <= day && day <= last }
}

extension DuitUnderEntry {
  init?(json: Any?) {
    guard let object = DuitJSON.object(json), let first = DuitTime.parse(object["from"]),
      let last = DuitTime.parse(object["to"]), first <= last
    else { return nil }
    let names = DuitJSON.list(object["names"]).compactMap(DuitJSON.string)
    guard let name = names.first else { return nil }
    self.init(
      first: first, last: last,
      tone: DuitJSON.string(object["tone"]).flatMap(DuitUnderTone.init(rawValue:)) ?? .neutral,
      names: names, spoken: DuitJSON.string(object["spoken"]) ?? name,
      count: max(1, DuitJSON.int(object["count"]) ?? 1))
  }
}

/// A name in a line of a week.
struct DuitUnderMark: Hashable, Sendable {
  let entry: DuitUnderEntry
  /// The columns it covers, from Sunday at 0.
  let first: Int
  let last: Int
  /// Whether it goes on from the week before, or into the one after.
  let fromBefore: Bool
  let goesOn: Bool
}

/// The names a week has room for under its duties, and how many entries each
/// day leaves out: the app's `DutyWeekMarks`.
struct DuitUnderWeek: Hashable, Sendable {
  let lines: [[DuitUnderMark]]
  let left: [Int]

  /// Sets the [entries] of the seven [days] into so many [lines], in the order
  /// they come in. Only the [columns] have anything under them.
  init(
    _ entries: [DuitUnderEntry], days: [Date], lines: Int, columns: ClosedRange<Int> = 0...6
  ) {
    var grid = Array(repeating: [Int?](repeating: nil, count: days.count), count: lines)
    var left = [Int](repeating: 0, count: days.count)
    for (index, entry) in entries.enumerated() {
      let covered = columns.filter { entry.isOn(days[$0]) }
      guard !covered.isEmpty else { continue }
      if let line = grid.firstIndex(where: { cells in covered.allSatisfy { cells[$0] == nil } }) {
        for column in covered { grid[line][column] = index }
      } else {
        for column in covered { left[column] += entry.count }
      }
    }
    self.left = left
    self.lines = grid.map { cells in
      cells.indices.compactMap { column in
        guard let index = cells[column], column == 0 || cells[column - 1] != index else {
          return nil
        }
        var last = column
        while last < cells.count - 1, cells[last + 1] == index { last += 1 }
        let entry = entries[index]
        return DuitUnderMark(
          entry: entry, first: column, last: last, fromBefore: entry.first < days[column],
          goesOn: entry.last > days[last])
      }
    }
  }
}

/// A day of a friend's roster, as far as they show it.
struct DuitUnderFriendDay: Hashable, Sendable {
  let letter: String
  let name: String
  let isOff: Bool
  /// I have it off as well.
  let isShared: Bool
}

/// What stands together on a friend's line.
struct DuitUnderRun: Hashable, Sendable {
  let duty: DuitUnderFriendDay
  let first: Int
  let last: Int
}

/// A friend whose duties stand under mine.
struct DuitUnderFriend: Sendable {
  /// "아래는 김서연님 근무".
  let title: String
  let plainTitle: String
  /// "김서연님".
  let name: String
  let plainName: String
  /// The light and the dark one of the friend's own colour.
  let colors: [UInt32]
  let days: [Date: DuitUnderFriendDay]

  init?(json: Any?) {
    guard let object = DuitJSON.object(json), let title = DuitJSON.string(object["title"]),
      let name = DuitJSON.string(object["name"])
    else { return nil }
    self.title = title
    self.name = name
    plainTitle = DuitJSON.string(object["hiddenTitle"]) ?? "아래는 친구 근무"
    plainName = DuitJSON.string(object["hiddenName"]) ?? "친구"
    let codes = DuitJSON.list(object["colors"]).compactMap(DuitJSON.int)
      .filter { 0...0xFFFFFF ~= $0 }
    colors = codes.count == 2 ? codes.map(UInt32.init) : DuitTogetherColors().theirs
    var days: [Date: DuitUnderFriendDay] = [:]
    for value in DuitJSON.list(object["days"]) {
      guard let entry = DuitJSON.object(value), let day = DuitTime.parse(entry["day"]),
        let letter = DuitJSON.string(entry["letter"])
      else { continue }
      days[day] = DuitUnderFriendDay(
        letter: letter, name: DuitJSON.string(entry["name"]) ?? letter,
        isOff: DuitWidgetFormat.flag(entry["isOff"]) ?? false,
        isShared: DuitWidgetFormat.flag(entry["isShared"]) ?? false)
    }
    self.days = days
  }

  /// Work of one kind runs together, days off stand alone. A day nobody knows
  /// of has nothing.
  func runs(_ cells: [DuitDutyCell]) -> [DuitUnderRun] {
    var runs: [DuitUnderRun] = []
    for (column, cell) in cells.enumerated() {
      guard let duty = days[cell.day] else { continue }
      if let run = runs.last, run.last == column - 1, !duty.isOff, !run.duty.isOff,
        run.duty.letter == duty.letter, run.duty.name == duty.name,
        cells[run.first].isFaded == cell.isFaded
      {
        runs[runs.count - 1] = DuitUnderRun(duty: run.duty, first: run.first, last: column)
      } else {
        runs.append(DuitUnderRun(duty: duty, first: column, last: column))
      }
    }
    return runs
  }
}

/// What stands under the duties where there are weeks of them: the Dart
/// `WidgetUnderDuties`. Without it, or with one it cannot use, the duties
/// stand alone.
enum DuitUnderDuties: Sendable {
  case nothing
  /// In the order they get their room.
  case entries([DuitUnderEntry])
  case friend(DuitUnderFriend)

  init(json: Any?) {
    self = .nothing
    guard let object = DuitJSON.object(json), DuitWidgetFormat.supports(object) else { return }
    if let friend = DuitUnderFriend(json: object["friend"]) {
      self = .friend(friend)
    } else if object["entries"] != nil {
      self = .entries(DuitJSON.list(object["entries"]).compactMap(DuitUnderEntry.init))
    }
  }

  /// Whether there is anything on the [days].
  func isOn(_ days: [Date]) -> Bool {
    switch self {
    case .nothing: return false
    case .entries(let entries): return entries.contains { days.contains(where: $0.isOn) }
    case .friend(let friend): return days.contains { friend.days[$0] != nil }
    }
  }

  /// What a [day] adds for a screen reader.
  func spoken(on day: Date, hidesNames: Bool) -> String {
    switch self {
    case .nothing: return ""
    case .entries(let entries):
      let found = entries.filter { $0.isOn(day) }
      if hidesNames, !found.isEmpty {
        return "일정 \(found.reduce(0) { $0 + $1.count })개"
      }
      return found.map(\.spoken).joined(separator: ", ")
    case .friend(let friend):
      guard let duty = friend.days[day] else { return "" }
      return "\(hidesNames ? friend.plainName : friend.name) \(duty.name)"
        + (duty.isShared ? ", 같이 쉬는 날" : "")
    }
  }
}
