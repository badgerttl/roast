import Foundation

struct Alarm: Codable, Identifiable {
  var id = UUID()
  var date: Date
  var text: String
  var interval: Int = 0
  static func parse(_ input: String, now: Date) -> Alarm? {
    let parts = input.split(separator: " ", maxSplits: 1)
    guard let token = parts.first else { return nil }
    let t = token.lowercased()
    let title = parts.count == 2 ? String(parts[1]) : "Reminder"
    if let unit = t.last, let factor = ["m": 60, "s": 1, "h": 3600][String(unit)],
      let n = Int(t.dropLast()), n > 0, n <= 604800 / factor
    {
      return Alarm(date: now.addingTimeInterval(Double(n * factor)), text: title)
    }
    let fmt = DateFormatter()
    fmt.locale = Locale(identifier: "en_US_POSIX")
    for format in ["h:mma", "HH:mm", "ha"] {
      fmt.dateFormat = format
      if let d = fmt.date(from: t),
        let date = Calendar.current.nextDate(
          after: now, matching: Calendar.current.dateComponents([.hour, .minute], from: d),
          matchingPolicy: .nextTime)
      {
        return Alarm(date: date, text: title)
      }
    }
    return nil
  }
}
