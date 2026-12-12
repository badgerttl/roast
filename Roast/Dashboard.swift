import SwiftUI

let leaf = Color(red: 0.49, green: 0.91, blue: 0.71)
let ink = Color(red: 0.055, green: 0.088, blue: 0.085)
let paper = Color(red: 0.95, green: 0.95, blue: 0.89)
let faint = Color.white.opacity(0.06)
extension View {
  func tile(_ padding: CGFloat = 16) -> some View {
    self.padding(padding).background(
      Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 16)
    )
    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.white.opacity(0.08)))
  }
  func eyebrow() -> some View {
    font(.system(size: 10, weight: .bold)).tracking(1.4).foregroundStyle(.secondary)
  }
}
struct Hills: View {
  var body: some View {
    Canvas { ctx, size in
      let w = size.width
      let h = size.height
      ctx.fill(
        Path(CGRect(origin: .zero, size: size)),
        with: .linearGradient(
          Gradient(colors: [forestInk, Color(red: 0.23, green: 0.52, blue: 0.46)]),
          startPoint: .zero, endPoint: CGPoint(x: w, y: h)))
      for i in 0..<78 {
        let x = CGFloat(i * 739 % 997) / 997 * w
        let y = CGFloat(i * i * 71 % 653) / 653 * h * 0.73
        let d = CGFloat(i % 3) + 0.6
        ctx.fill(
          Path(ellipseIn: CGRect(x: x, y: y, width: d, height: d)),
          with: .color(paper.opacity(0.42)))
      }
      let sx = w * (h < 120 ? 0.61 : 0.78)
      for i in [3, 2, 1, 0] {
        let r = h * (0.23 + CGFloat(i) * 0.11)
        ctx.fill(
          Path(ellipseIn: CGRect(x: sx - r, y: h * 0.43 - r, width: r * 2, height: r * 2)),
          with: .color(i == 0 ? Color(red: 1, green: 0.83, blue: 0.55) : paper.opacity(0.07)))
      }
      let colors = [
        Color(red: 0.32, green: 0.63, blue: 0.55), Color(red: 0.14, green: 0.46, blue: 0.41),
        Color(red: 0.04, green: 0.32, blue: 0.29), forestInk,
      ]
      for i in 0..<4 {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: h))
        for j in 0...200 {
          let x = CGFloat(j) / 200
          let f = CGFloat(i)
          let base = 0.49 + f * 0.125 + 0.13 * sin(x * 11.5 + f * 1.8)
          let y = h * (base + 0.04 * sin(24 * x + f * 7) + 0.01 * cos(x * 103))
          path.addLine(to: CGPoint(x: w * x, y: y))
          if i > 1 && j % 2 == 0 {
            let height = CGFloat((j * 71) % 27 + 9) * h / 210
            path.addLine(to: CGPoint(x: w * x + 2, y: y - height))
            path.addLine(to: CGPoint(x: w * x + 5, y: y + 1))
          }
        }
        path.addLine(to: CGPoint(x: w, y: h))
        path.closeSubpath()
        ctx.fill(path, with: .color(colors[i]))
      }
      ctx.fill(
        Path(CGRect(origin: .zero, size: size)),
        with: .linearGradient(
          Gradient(colors: [forestInk, forestInk.opacity(0.94), .clear]), startPoint: .zero,
          endPoint: CGPoint(x: w * 0.78, y: 0)))
    }.clipShape(RoundedRectangle(cornerRadius: 22)).accessibilityHidden(true)
  }
  let forestInk = Color(red: 0.025, green: 0.19, blue: 0.16)
}
struct ChartLine: View {
  let points: [Double]
  let tint: Color
  var maxY: Double = 100
  var body: some View {
    Canvas { ctx, size in
      guard points.count > 1 else { return }
      var p = Path()
      for (i, v) in points.enumerated() {
        let pt = CGPoint(
          x: size.width * CGFloat(i) / CGFloat(points.count - 1),
          y: size.height * (1 - v / max(1, maxY)))
        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
      }
      ctx.stroke(p, with: .color(tint), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
      p.addLine(to: CGPoint(x: size.width, y: size.height))
      p.addLine(to: CGPoint(x: 0, y: size.height))
      ctx.fill(
        p,
        with: .linearGradient(
          Gradient(colors: [tint.opacity(0.45), .clear]), startPoint: .zero,
          endPoint: CGPoint(x: 0, y: size.height)))
    }
  }
}
struct MetricTile: View {
  let name: String, value: String, color: Color, samples: [Double]
  var ceiling: Double = 100
  var body: some View {
    VStack(alignment: .leading, spacing: 7) {
      HStack {
        Circle().fill(color).frame(width: 7, height: 7)
        Text(name).eyebrow()
        Spacer()
      }
      Text(value).font(.system(size: 23, weight: .semibold, design: .rounded)).monospacedDigit()
        .lineLimit(1).minimumScaleFactor(0.6)
      ChartLine(points: samples, tint: color, maxY: ceiling).frame(height: 32)
    }.tile(14)
  }
}
func percent(_ x: Double?) -> String { x.map { String(format: "%.0f%%", $0) } ?? "—" }

struct Dashboard: View {
  @ObservedObject var h: Hub
  @ObservedObject var brew: Model
  let preferences: (Int) -> Void
  @ObservedObject var fields: Fields
  @FocusState private var searching: Bool
  private var background: Color {
    switch h.config.theme {
    case "Midnight": return Color(red: 0.06, green: 0.07, blue: 0.14)
    case "Espresso": return Color(red: 0.14, green: 0.085, blue: 0.064)
    default: return ink
    }
  }
  private var angle: Angle {
    switch h.config.theme {
    case "Midnight": return .degrees(70)
    case "Espresso": return .degrees(-128)
    default: return .zero
    }
  }
  var body: some View {
    HStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 12) {
        HStack(spacing: 10) {
          Image(systemName: "cup.and.saucer.fill").foregroundStyle(ink).frame(width: 34, height: 34)
            .background(leaf, in: Circle())
          Text("Roast").font(.system(size: 26, weight: .bold, design: .serif))
        }.padding(.leading, 8).padding(.vertical, 6)
        nav(.Home)
        ScrollView {
          VStack(alignment: .leading, spacing: 3) {
            ForEach(["Focus", "System", "Workspace", "Developer"], id: \.self) { group in
              let tools = h.enabled.filter { $0.group == group }
              if !tools.isEmpty {
                Text(group.uppercased()).eyebrow().padding(.top, 10).padding(.leading, 11).padding(
                  .bottom, 4)
                ForEach(tools) { nav($0) }
              }
            }
          }
        }
        Divider()
        nav(.Settings)
      }.padding(12).frame(width: 195).background(Color.black.opacity(0.2))
      Divider()
      VStack(spacing: 0) {
        HStack(spacing: 10) {
          Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
          TextField("Find a tool", text: $h.query).textFieldStyle(.plain).focused($searching)
            .onSubmit { if let t = h.results.first { h.go(t) } }
          if !h.query.isEmpty {
            Button {
              h.query = ""
            } label: {
              Image(systemName: "xmark.circle.fill")
            }.buttonStyle(.plain)
          }
          Button("⌘ K") { searching = true }.keyboardShortcut("k").buttonStyle(.plain)
            .foregroundStyle(.secondary).help("Search tools")
          Spacer()
          Text(h.now, format: .dateTime.weekday().month().day()).foregroundStyle(.secondary)
          Text(h.now, style: .time).monospacedDigit()
          Button {
            h.floating.toggle()
            NSApp.keyWindow?.level = h.floating ? .floating : .normal
          } label: {
            Image(systemName: h.floating ? "pin.fill" : "pin")
          }.help("Toggle always on top")
        }.padding(.horizontal, 25).frame(height: 58)
        Divider()
        ScrollView {
          VStack(alignment: .leading, spacing: 18) {
            if !h.query.isEmpty {
              Text("Search results").font(.title)
              if h.results.isEmpty { Text("No matching tools. Try “audio” or “timer”.") }
              grid(h.results)
            } else if h.page == .Home {
              home
            } else {
              HStack(spacing: 14) {
                badge(h.page)
                VStack(alignment: .leading, spacing: 3) {
                  Text(h.page.id).font(.system(size: 28, weight: .bold, design: .serif))
                  Text(h.page.info.1).foregroundStyle(.secondary)
                }
                Spacer()
                if h.page != .Settings {
                  Button {
                    h.pin(h.page)
                  } label: {
                    Label(
                      h.config.pinned.contains(h.page) ? "Unpin" : "Pin to menu bar",
                      systemImage: "menubar.rectangle"
                    ).padding(.horizontal, 12).padding(.vertical, 7).background(
                      ink.opacity(0.94), in: Capsule())
                  }.buttonStyle(.plain)
                }
              }
              .padding(18).background(Hills().hueRotation(angle))
              Workspace(h: h, brew: brew, f: fields, preferences: preferences)
            }
          }.frame(maxWidth: .infinity, alignment: .leading).padding(24)
        }.id(h.query.isEmpty ? h.page.id : "search")
      }
    }.frame(minWidth: 890, minHeight: 620)
      .foregroundStyle(paper).tint(leaf).background(background).preferredColorScheme(.dark)
      .overlay(alignment: .bottom) {
        if !h.status.isEmpty {
          Text(h.status).fontWeight(.medium).foregroundStyle(ink).padding(12).background(
            leaf, in: Capsule()
          ).padding(20).allowsHitTesting(false)
        }
      }
  }
  func nav(_ t: Tool) -> some View {
    Button {
      h.go(t)
    } label: {
      HStack(spacing: 10) {
        Image(systemName: t.info.0).foregroundStyle(t.group.isEmpty ? leaf : t.tint).frame(
          width: 18)
        Text(t == .Home ? "Overview" : t.id).fontWeight(h.page == t ? .semibold : .regular)
        Spacer()
        if h.config.pinned.contains(t) {
          Image(systemName: "pin.fill").font(.caption2).foregroundStyle(.secondary)
        }
      }.padding(.horizontal, 10).frame(height: 32).background(
        h.page == t && h.query.isEmpty ? leaf.opacity(0.15) : .clear,
        in: RoundedRectangle(cornerRadius: 9)
      ).contentShape(Rectangle())
    }.buttonStyle(RoastTileStyle())
  }
  func badge(_ t: Tool) -> some View {
    Image(systemName: t.info.0).font(.system(size: 18, weight: .medium)).foregroundStyle(t.tint)
      .frame(width: 39, height: 39).background(
        t.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
  }
  func grid(_ tools: [Tool]) -> some View {
    LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 10)], spacing: 10) {
      ForEach(tools) { t in
        Button {
          h.go(t)
        } label: {
          HStack(spacing: 10) {
            badge(t)
            VStack(alignment: .leading, spacing: 4) {
              Text(t.id).font(.headline)
              Text(t.info.1).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
          }.tile(12).contentShape(Rectangle())
        }.buttonStyle(RoastTileStyle())
      }
    }
  }
  var home: some View {
    Group {
      VStack(alignment: .leading, spacing: 10) {
        Text("ROAST   /   \(h.enabled.count) TOOLS").eyebrow()
        Text(greeting).font(.system(size: 36, weight: .bold, design: .serif))
        if h.enabled.contains(.Brew) {
          Button {
            if h.external { h.revealBrew() } else { h.go(.Brew) }
          } label: {
            Label(
              h.external ? "Open Brew" : brew.active ? "Brew is active" : "Start a Brew session",
              systemImage: "cup.and.saucer.fill"
            )
            .fontWeight(.semibold).padding(.horizontal, 14).padding(.vertical, 8).foregroundStyle(
              ink
            ).background(leaf, in: Capsule())
          }.buttonStyle(.plain)
        }
      }.padding(24).frame(maxWidth: .infinity, minHeight: 166, alignment: .leading).background(
        Hills().hueRotation(angle))
      if h.enabled.contains(.Pulse) {
        Button {
          h.go(.Pulse)
        } label: {
          MetricsRow(h: h)
        }.buttonStyle(.plain)
      }
      if let next = h.config.timers.first, h.enabled.contains(.Steep) {
        Button {
          h.go(.Steep)
        } label: {
          HStack {
            Image(systemName: "timer").foregroundStyle(leaf)
            Text(next.text)
            Spacer()
            Text(
              next.date <= h.now ? "Due" : clockText(Int(ceil(next.date.timeIntervalSince(h.now))))
            ).monospacedDigit()
          }.tile(12)
        }.buttonStyle(.plain)
      }
      Text("Toolbox").font(.system(size: 22, weight: .bold, design: .serif))
      grid(
        ["Focus", "System", "Workspace", "Developer"].flatMap { group in
          h.enabled.filter { $0.group == group }
        })
    }
  }
  var greeting: String {
    switch Calendar.current.component(.hour, from: h.now) {
    case 5..<12: return "Good morning."
    case 12..<17: return "Good afternoon."
    default: return "Good evening."
    }
  }
}
struct MetricsRow: View {
  @ObservedObject var h: Hub
  var body: some View {
    HStack(spacing: 12) {
      MetricTile(
        name: "CPU", value: percent(h.data.cpu.last),
        color: (h.data.cpu.last ?? 0) >= Double(h.config.cpuLimit) ? .orange : leaf,
        samples: h.data.cpu)
      MetricTile(
        name: "MEMORY", value: percent(h.data.ram.last), color: Tool.Pulse.tint, samples: h.data.ram
      )
      MetricTile(
        name: "DOWNLOAD", value: bytes(h.data.down.last ?? 0) + "/s", color: Tool.Shelf.tint,
        samples: h.data.down, ceiling: h.data.down.max() ?? 1)
    }
  }
}
extension Hub {
  func pin(_ t: Tool) {
    if config.pinned.contains(t) { config.pinned.remove(t) } else { config.pinned.insert(t) }
  }
}

private struct RoastTileStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.background(
      configuration.isPressed ? leaf.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 12)
    )
    .scaleEffect(configuration.isPressed ? 0.98 : 1)
  }
}
