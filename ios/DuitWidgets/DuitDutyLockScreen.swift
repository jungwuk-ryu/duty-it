import SwiftUI
import WidgetKit

/// What the lock screen shows of the roster. It has but one colour there, so
/// how full something is tells what colours tell elsewhere.

private let source = "duty_lock"

extension DuitDutyCard {
  fileprivate var lockLink: URL {
    (isEmpty ? DuitDutyFile.addLink : DuitDutyFile.link).from(source)
  }
}

/// Over the clock.
struct DuitDutyInline: View {
  let card: DuitDutyCard
  let now: Date

  var body: some View {
    Group {
      if let to = card.lock.counts ? card.to : nil {
        Text("\(card.lock.line) \(DuitCountdown(to: to, now: now).overClock)")
      } else {
        Text(card.lock.line)
      }
    }
    .widgetURL(card.lockLink)
  }
}

/// The next duty, and how long until it; how far along the one going on is.
struct DuitDutyNext: View {
  let card: DuitDutyCard
  /// From the start of the shift going on to its end.
  let shift: ClosedRange<Date>?
  let now: Date

  var body: some View {
    VStack(alignment: .leading, spacing: 1) {
      Text(card.lock.title).font(.system(size: 17, weight: .bold)).tracking(-0.3)
        .widgetAccentable()
      Group {
        if let to = card.lock.counts ? card.to : nil {
          Text("\(card.lock.text) \(DuitCountdown(to: to, now: now).text)").monospacedDigit()
        } else {
          Text(card.lock.text)
        }
      }
      .font(.system(size: 15, weight: .semibold)).tracking(-0.3)
      if let shift {
        ProgressView(timerInterval: shift, countsDown: false) {
          EmptyView()
        } currentValueLabel: {
          EmptyView()
        }
        .progressViewStyle(.linear).padding(.top, 5)
        .accessibilityHidden(true)
      } else if !card.lock.note.isEmpty {
        Text(card.lock.note).font(.system(size: 12.5, weight: .medium)).monospacedDigit()
          .opacity(0.8)
      }
    }
    .lineLimit(1).minimumScaleFactor(0.7)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
    .environment(\.locale, DuitCountdown.korean)
    .widgetURL(card.lockLink)
    .containerBackground(.clear, for: .widget)
  }
}

/// The duty on one's mind, in a ring that fills up to it and through it.
struct DuitDutyCircular: View {
  let ring: DuitDutyRing?

  var body: some View {
    Group {
      if let ring {
        if let span = ring.span {
          ProgressView(timerInterval: span, countsDown: false) {
            EmptyView()
          } currentValueLabel: {
            words(ring)
          }
          .progressViewStyle(.circular)
        } else {
          ZStack {
            AccessoryWidgetBackground()
            words(ring)
          }
        }
      } else {
        DuitDutyLockSign(name: "내 근무")
      }
    }
    .widgetURL(DuitDutyFile.link.from(source))
    .containerBackground(.clear, for: .widget)
  }

  private func words(_ ring: DuitDutyRing) -> some View {
    VStack(spacing: -1) {
      DuitDutyLetter(letter: ring.letter, size: 21).widgetAccentable()
      Text(ring.note).font(.system(size: 10.5, weight: .semibold)).monospacedDigit()
        .lineLimit(1).minimumScaleFactor(0.7)
    }
    .padding(.horizontal, 5)
    .accessibilityElement(children: .combine)
  }
}

/// Instead of a circle there is nothing to fill with.
private struct DuitDutyLockSign: View {
  let name: String

  var body: some View {
    ZStack {
      AccessoryWidgetBackground()
      Image(systemName: "calendar").font(.system(size: 22, weight: .semibold))
        .accessibilityLabel(name)
    }
  }
}

// MARK: - The week

/// Seven days from today, and the days until one of them is off.
struct DuitDutyWeekView: View {
  @Environment(\.widgetFamily) private var family

  let entry: DuitDutyEntry

  private var file: DuitDutyFile? {
    if case .file(let file) = entry.source { return file }
    return nil
  }

  var body: some View {
    Group {
      if family == .accessoryCircular {
        if let file {
          DuitDutyRestCircle(rest: file.rest(at: entry.date))
        } else {
          DuitDutyLockSign(name: "쉬는 날까지")
        }
      } else {
        week
      }
    }
    .widgetURL((entry.card.isEmpty ? DuitDutyFile.addLink : DuitDutyFile.link).from("duty_week"))
    .containerBackground(.clear, for: .widget)
  }

  @ViewBuilder
  private var week: some View {
    let week = file?.week(at: entry.date) ?? []
    if week.contains(where: { $0.duty != nil }) {
      HStack(spacing: 2.5) {
        ForEach(week, id: \.day) { cell in
          VStack(spacing: 4) {
            Text(DuitWidgetDay.weekday(cell.day))
              .font(.system(size: 12, weight: cell.isToday ? .heavy : .semibold))
              .underline(cell.isToday).opacity(cell.isToday ? 1 : 0.85)
            DuitDutyLockTile(duty: cell.duty)
          }
          .frame(maxWidth: .infinity)
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(cell.spoken)
        }
      }
    } else {
      VStack(alignment: .leading, spacing: 1) {
        Text(entry.card.title).font(.system(size: 15, weight: .bold)).widgetAccentable()
        Text(entry.card.detail).font(.system(size: 13, weight: .medium)).opacity(0.8)
      }
      .lineLimit(2).minimumScaleFactor(0.75)
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityElement(children: .combine)
    }
  }
}

/// A night is full, a day off an empty frame, and the day a night is slept
/// away on half of each.
private struct DuitDutyLockTile: View {
  let duty: DuitDutyDay?

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
    ZStack {
      switch duty?.kind {
      case nil: EmptyView()
      case .night: shape.fill(.white)
      case .off, .leave, .unknown:
        if duty?.isRecovery == true {
          shape.fill(
            LinearGradient(
              stops: [(0.36, 0), (0.36, 0.5), (0, 0.5), (0, 1)].map {
                .init(color: .white.opacity($0.0), location: $0.1)
              },
              startPoint: .leading, endPoint: .trailing))
        }
        shape.strokeBorder(.white.opacity(0.6), lineWidth: 1.3)
      default: shape.fill(.white.opacity(0.25))
      }
      if let duty {
        DuitDutyLetter(letter: duty.letter, size: 16)
          .foregroundStyle(duty.kind == .night ? .black : .white)
      } else {
        Text("·").font(.system(size: 16, weight: .heavy))
      }
    }
    .frame(height: 34).frame(maxWidth: 22)
  }
}

/// The days until one off, inside one piece of ring for each shift before it.
private struct DuitDutyRestCircle: View {
  let rest: DuitDutyRest?

  var body: some View {
    ZStack {
      AccessoryWidgetBackground()
      if let rest {
        ring(rest)
        VStack(spacing: -1) {
          Text(rest.title).font(.system(size: rest.days > 1 ? 21 : 18, weight: .heavy))
            .tracking(-0.8).monospacedDigit().widgetAccentable()
          Text(rest.days > 1 ? "뒤 쉬어요" : "쉬어요").font(.system(size: 10.5, weight: .semibold))
            .tracking(-0.3)
        }
        .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 9)
      } else {
        VStack(spacing: -1) {
          Text("–").font(.system(size: 21, weight: .heavy))
          Text("쉬는 날").font(.system(size: 10.5, weight: .semibold))
        }
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(rest?.spoken ?? "다음 쉬는 날 미정")
  }

  private func ring(_ rest: DuitDutyRest) -> some View {
    let piece = 1 / CGFloat(max(rest.shifts, 1))
    let gap = rest.shifts > 1 ? min(0.03, piece / 4) : 0
    return ZStack {
      ForEach(0..<rest.shifts, id: \.self) { index in
        Circle().inset(by: 2.5)
          .trim(from: CGFloat(index) * piece + gap, to: CGFloat(index + 1) * piece - gap)
          .stroke(style: StrokeStyle(lineWidth: 5, lineCap: .round))
          .opacity(index < rest.done ? 1 : 0.32)
      }
    }
    .rotationEffect(.degrees(-90))
  }
}

extension DuitDutyCell {
  var spoken: String {
    [
      "\(DuitFormat.shortDay(day)) \(DuitWidgetDay.weekday(day))요일", isToday ? "오늘" : nil,
      duty?.name ?? "근무 없음", duty?.isRecovery == true ? "나이트 뒤" : nil,
    ].compactMap { $0 }.joined(separator: ", ")
  }
}

/// On the lock screen alone.
struct DuitDutyWeekWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: DuitWidgetKind.dutyWeek, provider: DuitDutyProvider()) {
      DuitDutyWeekView(entry: $0)
    }
    .configurationDisplayName("이번 주")
    .description("오늘부터 7일의 근무와 쉬는 날까지 며칠 남았는지 봐요.")
    .supportedFamilies([.accessoryRectangular, .accessoryCircular])
    .contentMarginsDisabled()
  }
}
