import Charts
import ShellRSCore
import SwiftUI

/// How full or busy something is, by the core's levels, the desktop's: high
/// from 70%, critical from 90%.
enum Severity {
    case normal
    case high
    case critical

    init(percent: Double?) {
        switch loadLevel(percent: percent ?? 0) {
        case .normal: self = .normal
        case .high: self = .high
        case .critical: self = .critical
        }
    }

    /// Of a ring, a bar or a line that shows it.
    var mark: Color {
        switch self {
        case .normal: Palette.okMark
        case .high: Palette.warnMark
        case .critical: Palette.dangerMark
        }
    }

    /// Of the words that say it, beside others as muted as a normal one's.
    var words: Color {
        switch self {
        case .normal: Palette.textMuted
        case .high: Palette.warn
        case .critical: Palette.danger
        }
    }
}

/// How big a ring is, everywhere.
let ringSize: CGFloat = 56

/// A share's track and the arc of it filled, from the top, in the colour
/// of how full it is.
struct RingArc: View {
    /// 0 to 100; `nil` until known, an empty track.
    let percent: Double?
    let lineWidth: CGFloat

    var body: some View {
        let share = min(max((percent ?? 0) / 100, 0), 1)
        ZStack {
            Circle()
                .stroke(Palette.track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: share)
                .stroke(
                    Severity(percent: percent).mark,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.5), value: share)
        }
        .padding(lineWidth / 2)
        .accessibilityHidden(true)
    }
}

/// A share as a ring, the figure in it.
private struct RingGauge: View {
    /// 0 to 100; `nil` until known.
    let percent: Double?

    var body: some View {
        ZStack {
            RingArc(percent: percent, lineWidth: ringSize * 6 / 56)
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(verbatim: percent.map { String(Int($0.rounded())) } ?? "—")
                    .type(.figureStrong)
                    // Digits roll rather than two figures crossfading.
                    .contentTransition(.numericText(value: percent ?? 0))
                    .animation(.snappy, value: percent.map { Int($0.rounded()) })
                if percent != nil {
                    Text(verbatim: "%")
                        .type(TypeStyle(size: 9, line: 20, weight: .regular, mono: true), Palette.textMuted)
                }
            }
            .fixedSize()
        }
        .frame(width: ringSize, height: ringSize)
        // Never past the ring, however large the system's text is.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

/// A ring with its name under it; a critical one is marked as well, not by
/// its colour alone. As wide as its ring, so that the rings of every card
/// line up; its name may take `room`, centred under it.
struct RingTile: View {
    let title: String
    let percent: Double?
    let room: CGFloat

    var body: some View {
        Tile(
            title: title, value: percent.map(StatusFormat.percent) ?? "—",
            severity: Severity(percent: percent), room: room
        ) {
            RingGauge(percent: percent)
        }
    }
}

/// The load over the last one, five and fifteen minutes as three rings one
/// inside the other, the last minute outermost, each the load's share of the
/// cores: as big as a `RingTile`'s ring, the figures only for VoiceOver.
struct LoadTile: View {
    let load: LoadAverage?
    /// The host's cores; 0 when unknown, and the rings stay empty.
    let cores: Int
    let room: CGFloat

    private static let lineWidth = ringSize * 5 / 56

    var body: some View {
        let values = load.map { [$0.one, $0.five, $0.fifteen] }
        let said = values.map {
            String(
                localized:
                    "1 分钟 \(StatusFormat.load($0[0]))，5 分钟 \(StatusFormat.load($0[1]))，15 分钟 \(StatusFormat.load($0[2]))"
            )
        }
        Tile(
            title: String(localized: "负载"), value: said ?? "—",
            severity: Severity(percent: values.flatMap { share($0[0]) }), room: room
        ) {
            ZStack {
                ForEach(0..<3, id: \.self) { index in
                    RingArc(percent: values.flatMap { share($0[index]) }, lineWidth: Self.lineWidth)
                        .padding(CGFloat(index) * (Self.lineWidth + 2))
                }
            }
            .frame(width: ringSize, height: ringSize)
        }
    }

    /// The load as a share of the cores: 100% when each has a task.
    private func share(_ load: Double) -> Double? {
        cores > 0 ? load / Double(cores) * 100 : nil
    }
}

private struct Tile<Ring: View>: View {
    let title: String
    let value: String
    let severity: Severity
    let room: CGFloat
    @ViewBuilder let ring: Ring

    var body: some View {
        VStack(spacing: Space.x6) {
            ring
            HStack(spacing: 3) {
                if severity == .critical {
                    LucideIcon(
                        .triangleAlert, size: 12, color: Palette.danger, weight: Lucide.Weight.strong)
                }
                Text(verbatim: title)
                    .type(.note, Palette.textMuted)
                    .lineLimit(1)
                    // 「Memory」 and the like: a little smaller rather than cut.
                    .minimumScaleFactor(0.8)
            }
            .frame(width: room)
        }
        .frame(width: ringSize)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(verbatim: value))
    }
}

/// Two faces of a tile, the back's turned to like a card's: `angle` 0
/// shows the front, 180 the back, and between them it turns about its
/// upright. Where motion is reduced, the one fades into the other.
struct Flip<Front: View, Back: View>: View, Animatable {
    var angle: Double
    let front: Front
    let back: Back

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(showsBack: Bool, @ViewBuilder front: () -> Front, @ViewBuilder back: () -> Back) {
        angle = showsBack ? 180 : 0
        self.front = front()
        self.back = back()
    }

    // Not the main actor's: a plain value of a value, as the animation
    // reads and writes it.
    nonisolated var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        // Past the edge, the back faces us.
        let backShows = angle >= 90
        ZStack {
            front
                .opacity(reduceMotion ? 1 - angle / 180 : backShows ? 0 : 1)
                .accessibilityHidden(backShows)
            back
                .rotation3DEffect(.degrees(reduceMotion ? 0 : 180), axis: (x: 0, y: 1, z: 0))
                .opacity(reduceMotion ? angle / 180 : backShows ? 1 : 0)
                .accessibilityHidden(!backShows)
        }
        .rotation3DEffect(
            .degrees(reduceMotion ? 0 : angle), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
    }
}

/// A tile that a tap turns over, with all the others. One with no back stays
/// as it is and turns the others.
struct TurningTile<Front: View, Back: View>: View {
    @Binding var turned: Bool
    /// Whether it has a back.
    var turns = true
    @ViewBuilder let front: Front
    @ViewBuilder let back: Back

    var body: some View {
        Button {
            turned.toggle()
        } label: {
            if turns {
                Flip(showsBack: turned) {
                    front
                } back: {
                    back
                }
                .animation(.easeInOut(duration: 0.5), value: turned)
            } else {
                front
            }
        }
        .buttonStyle(TileButtonStyle())
        .accessibilityHint(
            turned ? Text("轻点改为显示 CPU、内存和磁盘空间") : Text("轻点改为显示负载、交换空间和磁盘繁忙程度"))
    }
}

/// Dimmed and a little smaller while pressed, nothing else.
private struct TileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.55 : 1)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// A share as a thin bar, filled in the colour of how full it is, or in
/// `fill` where being full is no worry.
struct ThinMeter: View {
    /// 0 to 100; `nil` until known.
    let percent: Double?
    var fill: Color?

    private static let height: CGFloat = 4

    var body: some View {
        let share = min(max((percent ?? 0) / 100, 0), 1)
        Capsule()
            .fill(Palette.track)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(fill ?? Severity(percent: percent).mark)
                        // A sliver still shows as a dot.
                        .frame(width: share > 0 ? max(Self.height, proxy.size.width * share) : 0)
                }
            }
            .frame(height: Self.height)
            .animation(.easeInOut(duration: 0.5), value: share)
            .accessibilityHidden(true)
    }
}

/// A share as a row of a list of them: its name, how much of what and the
/// percentage at its end, or under it where a long one leaves no room, and a
/// bar coloured by how full it is.
struct MeterRow: View {
    let title: String
    /// 0 to 100; `nil` until known.
    let percent: Double?
    /// 「3.1 / 9.2 GB」.
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: Space.x8) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.x12) {
                    name
                    Spacer(minLength: 0)
                    figures
                }
                VStack(alignment: .leading, spacing: Space.x2) {
                    name
                    figures
                }
            }
            ThinMeter(percent: percent)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(verbatim: "\(share) \(detail)"))
    }

    private var share: String { percent.map(StatusFormat.percent) ?? "—" }

    private var name: some View {
        Text(verbatim: title)
            .type(.dataLg)
            .lineLimit(1)
            .truncationMode(.middle)
    }

    private var figures: some View {
        HStack(spacing: Space.x4) {
            if Severity(percent: percent) == .critical {
                LucideIcon(
                    .triangleAlert, size: 14, color: Palette.danger, weight: Lucide.Weight.strong)
            }
            Text(verbatim: "\(detail) · \(share)")
                .type(.data, Palette.textMuted)
                .lineLimit(1)
        }
    }
}

/// Each core's load as a column filled from the bottom, as the desktop draws
/// them: as many to a row as fit, the rows evenly filled, so a hundred cores
/// take a few rows. A tap on one says which and how busy; again, the
/// busiest.
struct CoreBars: View {
    /// 0 to 100 each.
    let cores: [Double]
    @State private var width: CGFloat = 0
    @State private var selected: Int?

    private nonisolated static let gap: CGFloat = 3
    /// Between the columns of a few cores, which all have their full width.
    private nonisolated static let wideGap: CGFloat = 6
    private nonisolated static let rowGap: CGFloat = 6
    private nonisolated static let height: CGFloat = 32
    private nonisolated static let narrowest: CGFloat = 6
    private nonisolated static let widest: CGFloat = 24

    /// How the columns lie in `width`.
    struct Geometry: Equatable {
        var bar: CGFloat
        var perRow: Int
        var rows: Int
        var gap = CoreBars.gap

        var height: CGFloat {
            CGFloat(rows) * CoreBars.height + CGFloat(max(rows - 1, 0)) * CoreBars.rowGap
        }
    }

    static func geometry(width: CGFloat, count: Int) -> Geometry {
        guard count > 0, width > 0 else {
            return Geometry(bar: narrowest, perRow: max(count, 1), rows: 1)
        }
        if CGFloat(count) * (widest + wideGap) - wideGap <= width {
            return Geometry(bar: widest, perRow: count, rows: 1, gap: wideGap)
        }
        let fitting = max(1, Int((width + gap) / (narrowest + gap)))
        // 100 cores at 41 a row are rows of 34, not 41, 41 and 18.
        let rows = (count + fitting - 1) / fitting
        let perRow = (count + rows - 1) / rows
        let bar = min(widest, (width + gap) / CGFloat(perRow) - gap)
        return Geometry(bar: max(bar, 1), perRow: perRow, rows: rows)
    }

    var body: some View {
        let geometry = Self.geometry(width: width, count: cores.count)
        VStack(alignment: .leading, spacing: Space.x8) {
            HStack(spacing: Space.x8) {
                Text("每个核")
                Spacer(minLength: 0)
                Text(verbatim: caption)
                    .monospacedDigit()
            }
            .type(.note, Palette.textMuted)
            Canvas { context, _ in
                for (index, load) in cores.enumerated() {
                    let column = index % geometry.perRow
                    let row = index / geometry.perRow
                    let frame = CGRect(
                        x: CGFloat(column) * (geometry.bar + geometry.gap),
                        y: CGFloat(row) * (Self.height + Self.rowGap),
                        width: geometry.bar, height: Self.height)
                    let radius = min(4, geometry.bar / 3)
                    let faded = selected.map { $0 != index } ?? false
                    context.opacity = faded ? 0.3 : 1
                    context.fill(
                        Path(roundedRect: frame, cornerRadius: radius), with: .color(Palette.track))
                    let filled = frame.height * min(max(load / 100, 0), 1)
                    if filled > 0 {
                        let bar = CGRect(
                            x: frame.minX, y: frame.maxY - filled, width: frame.width, height: filled)
                        context.fill(
                            Path(roundedRect: bar, cornerRadius: radius),
                            with: .color(Severity(percent: load).mark))
                    }
                }
            }
            .frame(height: geometry.height)
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .contentShape(Rectangle())
            .onTapGesture { location in
                let index = Self.index(at: location, in: geometry, count: cores.count)
                selected = index == selected ? nil : index
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("每个核"))
        .accessibilityValue(Text(verbatim: summary))
    }

    static func index(at point: CGPoint, in geometry: Geometry, count: Int) -> Int? {
        let column = Int(point.x / (geometry.bar + geometry.gap))
        let row = Int(point.y / (height + rowGap))
        let index = row * geometry.perRow + column
        guard point.x >= 0, point.y >= 0, column < geometry.perRow, index < count else {
            return nil
        }
        return index
    }

    /// The core tapped, or the busiest.
    private var caption: String {
        if let selected, cores.indices.contains(selected) {
            String(localized: "核 \(String(selected)) · \(StatusFormat.percent(cores[selected]))")
        } else {
            summary
        }
    }

    /// 「最忙 核 5 · 98.0%」.
    private var summary: String {
        guard let busiest = cores.indices.max(by: { cores[$0] < cores[$1] }) else {
            return ""
        }
        return String(
            localized: "最忙 核 \(String(busiest)) · \(StatusFormat.percent(cores[busiest]))")
    }
}

/// The last three minutes as lines, now at the right, up to `top`, which has
/// its line with its figure on it, as has the half. The area under a line
/// alone is shaded. Dragged across, it says what it was at a moment.
struct HistoryChart: View {
    struct Series {
        let name: String
        let color: Color
        let value: (HostMonitor.Point) -> Double?
    }

    let points: [HostMonitor.Point]
    let series: [Series]
    let top: Double
    var height: CGFloat = 96
    let axis: (Double) -> String
    let format: (Double) -> String
    @State private var selected: Date?
    @Environment(\.typeScale) private var scale

    /// As long as the core keeps the readings.
    private static let span: TimeInterval = 180

    var body: some View {
        let now = points.last?.at ?? .now
        VStack(spacing: Space.x6) {
            chart(now)
                // The highest line's figure is over it.
                .padding(.top, TypeStyle.dataSm.line * scale)
                .overlay(alignment: .topLeading) { tooltip(now) }
            HStack {
                Text("3 分钟前")
                Spacer()
                Text("现在")
            }
            .type(.dataSm, Palette.textMuted)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: series.map(\.name).joined(separator: ", ")))
    }

    private func chart(_ now: Date) -> some View {
        Chart {
            ForEach([top, top / 2, 0], id: \.self) { value in
                RuleMark(y: .value("刻度", value))
                    .foregroundStyle(Palette.line)
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
            ForEach(series.indices, id: \.self) { index in
                line(series[index])
            }
            if let point = selectedPoint {
                RuleMark(x: .value("时间", point.at))
                    .foregroundStyle(Palette.control)
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
        }
        .chartLegend(.hidden)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartXScale(domain: now.addingTimeInterval(-Self.span)...now)
        .chartYScale(domain: 0...top)
        .chartXSelection(value: $selected)
        .frame(height: height)
        .overlay(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                ForEach([0, 0.5], id: \.self) { down in
                    Text(verbatim: axis(top * (1 - down)))
                        .type(.dataSm, Palette.textMuted)
                        .offset(y: height * down - TypeStyle.dataSm.line * scale)
                }
            }
            .allowsHitTesting(false)
        }
    }

    @ChartContentBuilder
    private func line(_ one: Series) -> some ChartContent {
        let line = points.compactMap { point in one.value(point).map { (at: point.at, value: min($0, top)) } }
        ForEach(line, id: \.at) { point in
            if series.count == 1 {
                AreaMark(x: .value("时间", point.at), y: .value(one.name, point.value))
                    .foregroundStyle(one.color.opacity(0.1))
            }
            LineMark(
                x: .value("时间", point.at), y: .value(one.name, point.value),
                series: .value("系列", one.name)
            )
            .foregroundStyle(one.color)
            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        if let last = line.last {
            PointMark(x: .value("时间", last.at), y: .value(one.name, last.value))
                .symbol {
                    Circle()
                        .fill(one.color)
                        .stroke(Palette.chrome, lineWidth: 1)
                        .frame(width: 9, height: 9)
                }
        }
    }

    private var selectedPoint: HostMonitor.Point? {
        guard let selected else { return nil }
        return points.min {
            abs($0.at.timeIntervalSince(selected)) < abs($1.at.timeIntervalSince(selected))
        }
    }

    /// What each was at the moment dragged to, over the chart about it.
    @ViewBuilder
    private func tooltip(_ now: Date) -> some View {
        if let point = selectedPoint {
            let shape = RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
            Beside(share: 1 - now.timeIntervalSince(point.at) / Self.span) {
                VStack(alignment: .leading, spacing: Space.x2) {
                    Text(point.at.formatted(date: .omitted, time: .standard))
                        .type(.dataSm, Palette.textMuted)
                    ForEach(series.indices, id: \.self) { index in
                        let one = series[index]
                        HStack(spacing: Space.x4) {
                            Circle()
                                .fill(one.color)
                                .frame(width: 8, height: 8)
                            Text(verbatim: one.name).type(.note, Palette.textSoft)
                            Text(verbatim: one.value(point).map(format) ?? "—").type(.data)
                        }
                    }
                }
                .padding(.horizontal, Space.x8)
                .padding(.vertical, Space.x6)
                .background(Palette.surface, in: shape)
                .overlay { shape.strokeBorder(Palette.line) }
                .fixedSize()
            }
            .allowsHitTesting(false)
        }
    }

    /// Puts what it holds about a `share` of the width, all of it inside.
    private struct Beside: Layout {
        let share: Double

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            CGSize(width: proposal.replacingUnspecifiedDimensions().width, height: 0)
        }

        func placeSubviews(
            in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
        ) {
            for view in subviews {
                let size = view.sizeThatFits(.unspecified)
                let x = min(max(bounds.width * share - size.width / 2, 0), max(bounds.width - size.width, 0))
                view.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY), proposal: .unspecified)
            }
        }
    }
}

/// Which way bytes go and how fast, the figure of one width whatever it is,
/// so that nothing beside it moves.
struct RateFigure: View {
    let value: Double?
    let received: Bool

    init(received value: Double?) {
        self.value = value
        received = true
    }

    init(sent value: Double?) {
        self.value = value
        received = false
    }

    var body: some View {
        HStack(spacing: Space.x6) {
            LucideIcon(
                received ? .arrowDown : .arrowUp, size: 14,
                color: received ? Palette.chartIn : Palette.chartOut, weight: 2.25)
            Text(verbatim: StatusFormat.evenRate(value))
                .type(.data)
                .lineLimit(1)
        }
        .fixedSize()
    }
}

/// Figures as 状态 shows them.
enum StatusFormat {
    /// 「43.3%」.
    static func percent(_ percent: Double) -> String {
        (percent / 100).formatted(.percent.precision(.fractionLength(1)))
    }

    /// Memory and network in powers of 1024, as the desktop shows them.
    static func bytes(_ bytes: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: bytes), countStyle: .memory)
    }

    /// 「5.4 KB/s」.
    static func rate(_ bytesPerSecond: Double?) -> String {
        guard let bytesPerSecond else {
            return "—"
        }
        return bytes(UInt64(max(bytesPerSecond, 0).rounded())) + "/s"
    }

    /// The units of `compactRate`.
    static let rateUnits = ["B/s", "K/s", "M/s", "G/s", "T/s"]

    /// 「900」「B/s」, 「2」「K/s」, 「10.7」「M/s」: a rate in powers of 1024
    /// as `rate`, in at most four characters, its unit apart to be shown
    /// smaller. Whole bytes; one decimal under 100, none from it.
    static func compactRate(_ bytesPerSecond: Double?) -> (number: String, unit: String) {
        guard let bytesPerSecond else {
            return ("—", rateUnits[0])
        }
        var value = max(bytesPerSecond, 0)
        var unit = 0
        // 999.5 rounds to 1000, a fifth character.
        while value >= 999.5, unit < rateUnits.count - 1 {
            value /= 1024
            unit += 1
        }
        let decimals = unit > 0 && value < 99.95 ? 0...1 : 0...0
        return (value.formatted(.number.precision(.fractionLength(decimals))), rateUnits[unit])
    }

    /// `compactRate` in one piece and of one width whatever it is, in a face
    /// whose letters are all as wide: 「 2.4 M/s」.
    static func evenRate(_ bytesPerSecond: Double?) -> String {
        let rate = compactRate(bytesPerSecond)
        return String(repeating: " ", count: max(0, 4 - rate.number.count)) + "\(rate.number) \(rate.unit)"
    }

    private static let rateSteps: [Double] = [2, 4, 8, 10, 20, 40, 80, 100, 200, 400, 800]

    /// Where a chart of rates ends: a round figure whose half is round too,
    /// no lower than `highest`.
    static func rateTop(_ highest: Double) -> Double {
        var unit = 1024.0
        while highest > 800 * unit {
            unit *= 1024
        }
        return (rateSteps.first { $0 * unit >= highest } ?? 800) * unit
    }

    /// 「0.4 / 4 GB」, 「512 MB / 4 GB」: some of all there is, the unit once
    /// where it is the same.
    static func outOf(_ some: String, _ all: String) -> String {
        guard let space = all.lastIndex(where: \.isWhitespace) else {
            return "\(some) / \(all)"
        }
        let unit = all[space...]
        return "\(some.hasSuffix(unit) ? String(some.dropLast(unit.count)) : some) / \(all)"
    }

    /// Disks as the Files app sizes them.
    static func size(_ bytes: UInt64) -> String {
        Format.size(bytes)
    }

    /// 「62 天 3 小时」.
    static func uptime(_ seconds: TimeInterval) -> String {
        Duration.seconds(Int64(seconds)).formatted(
            .units(
                allowed: [.days, .hours, .minutes], width: .abbreviated, maximumUnitCount: 2))
    }

    /// 「3 天 4 小时」「2 分 5 秒」: a while, in its two biggest units.
    static func span(_ seconds: UInt64) -> String {
        Duration.seconds(Int64(clamping: seconds)).formatted(
            .units(
                allowed: [.days, .hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2))
    }

    /// 「12d 6h」「15h 8m」「8m」: an uptime short enough for a card's line,
    /// whole, in its two biggest units, the second left out when 0.
    static func shortUptime(_ seconds: TimeInterval) -> String {
        let minutes = Int(max(seconds, 0)) / 60
        let days = minutes / (24 * 60)
        let hours = minutes / 60 % 24
        let rest = minutes % 60
        func pair(_ big: Int, _ bigUnit: String, _ small: Int, _ smallUnit: String) -> String {
            small > 0 ? "\(big)\(bigUnit) \(small)\(smallUnit)" : "\(big)\(bigUnit)"
        }
        if days > 0 {
            return pair(days, "d", hours, "h")
        }
        if hours > 0 {
            return pair(hours, "h", rest, "m")
        }
        return "\(rest)m"
    }

    /// 「0.20」: a load average, as `uptime` gives it.
    static func load(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(2)))
    }
}
