import CoreText
import SSMKit
import SwiftUI

/// Draws what `DialFace` describes, and turns the needle.
struct DialView: View {
    let dial: Dial
    let value: Double?
    /// The value in figures.
    let text: String
    var peak: ClosedRange<Double>?
    var warns = false
    /// Goes up when the needle should run to the end and back.
    var sweeps = 0

    @State private var forced: Double?
    @State private var settling = false

    var body: some View {
        let face = dial.face
        let fraction = forced ?? dial.scale.fraction(value)
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ZStack {
                DialCanvas(items: face.items, glow: face).equatable()
                if let arc = face.arc {
                    DialArc(arc: arc, face: face, fraction: 1, red: false).opacity(1)
                        .foregroundStyle(Color(dial: arc.track))
                    DialArc(arc: arc, face: face, fraction: fraction, red: warns)
                        .foregroundStyle(Color(dial: warns ? arc.redColor : arc.color))
                        .animation(motion, value: fraction)
                }
                if let lamp = face.lamp {
                    lampView(lamp, side: side)
                }
                readout(face.readout, side: side)
                if let peak {
                    mark(face, dial.scale.fraction(peak.lowerBound)).opacity(0.45)
                    mark(face, dial.scale.fraction(peak.upperBound))
                }
                if !face.needle.isEmpty {
                    DialPath(path: face.needleShadow).fill(.black.opacity(0.4))
                        .rotationEffect(.degrees(face.angle(fraction)))
                        .offset(x: side * 0.004, y: side * 0.0075)
                        .animation(motion, value: fraction)
                    DialCanvas(items: face.boss, glow: nil).equatable()
                    DialCanvas(items: face.needle, glow: nil).equatable()
                        .rotationEffect(.degrees(face.angle(fraction)))
                        .animation(motion, value: fraction)
                    DialCanvas(items: face.top, glow: nil).equatable()
                }
            }
            .frame(width: side, height: side)
            .background { if face.arc == nil { Circle().fill(.black).padding(1).shadow(color: .black.opacity(0.75), radius: side * 0.03, y: side * 0.018) } }
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .onChange(of: sweeps) { sweep() }
    }

    /// Samples come about ten times a second: the needle glides from one to the next.
    private var motion: Animation { forced != nil ? .easeInOut(duration: 0.75) : settling ? .easeOut(duration: 0.6) : .linear(duration: 0.12) }

    private func sweep() {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        Task { @MainActor in
            forced = 1
            try? await Task.sleep(for: .milliseconds(800))
            settling = true
            forced = nil
            try? await Task.sleep(for: .milliseconds(700))
            settling = false
        }
    }

    private func mark(_ face: DialFace, _ fraction: Double) -> some View {
        DialPath(path: face.peak).fill(Color(dial: face.peakColor)).rotationEffect(.degrees(face.angle(fraction)))
    }

    private func readout(_ place: DialFace.Readout, side: CGFloat) -> some View {
        let unit = side / 200
        // Barlow Condensed's figures are a little under half as wide as they are high.
        let size = min(place.size, place.room / (Double(max(text.count, 1)) * 0.45))
        return Text(text)
            .font(GaugeFonts.font("barlow", size: size * unit))
            .monospacedDigit()
            .foregroundStyle(Color(dial: place.color))
            .fixedSize()
            .alignmentGuide(.leading) { d in place.anchor == "end" ? d.width : d.width / 2 }
            .alignmentGuide(.top) { d in d[.firstTextBaseline] }
            .frame(width: side, height: side, alignment: .topLeading)
            .offset(x: place.x * unit, y: place.y * unit)
    }

    private func lampView(_ lamp: DialFace.Point, side: CGFloat) -> some View {
        let unit = side / 200
        return ZStack {
            Circle().fill(Color(dial: "#3a0d10")).frame(width: 9.2 * unit, height: 9.2 * unit)
            if warns {
                Circle().fill(Color(dial: "#ff1838").opacity(0.28)).frame(width: 20 * unit, height: 20 * unit)
                Circle().fill(Color(dial: "#ff2748")).frame(width: 9.6 * unit, height: 9.6 * unit)
            }
        }
        .position(x: lamp.x * unit, y: lamp.y * unit)
    }
}

/// The print, the ring, the needle: everything that is drawn once and then only moved.
private struct DialCanvas: View, Equatable {
    let items: [DialItem]
    let glow: DialFace?

    var body: some View {
        Canvas(rendersAsynchronously: false) { context, size in
            let unit = size.width / 200
            for item in items {
                var context = context
                context.opacity = item.opacity
                if item.lit, let glow, glow.glowRadius > 0 {
                    context.addFilter(.shadow(color: Color(dial: glow.glowColor).opacity(glow.glowOpacity), radius: glow.glowRadius * unit * 1.4))
                }
                switch item.kind {
                case .circle:
                    let path = Path(ellipseIn: CGRect(x: (item.x - item.radius) * unit, y: (item.y - item.radius) * unit, width: item.radius * 2 * unit, height: item.radius * 2 * unit))
                    paint(path, item, in: context, unit: unit)
                case .path:
                    paint(Path(dial: item.path, unit: unit), item, in: context, unit: unit)
                case .text:
                    context.translateBy(x: item.x * unit, y: item.y * unit)
                    if item.skew != 0 { context.concatenate(CGAffineTransform(a: 1, b: 0, c: tan(item.skew * .pi / 180), d: 1, tx: 0, ty: 0)) }
                    let text = context.resolve(Text(item.text).font(GaugeFonts.font(item.font, size: item.size * unit)).foregroundStyle(Color(dial: item.fill ?? "#ffffff")))
                    let room = CGSize(width: 4000, height: 4000)
                    let measured = text.measure(in: room)
                    let left = item.anchor == "end" ? -measured.width : item.anchor == "start" ? 0 : -measured.width / 2
                    let origin = CGPoint(x: left, y: -text.firstBaseline(in: room))
                    context.draw(text, at: origin, anchor: .topLeading)
                    // Heavier print: the same text again, a hair to either side.
                    if item.stroke != nil {
                        for shift in [-0.35, 0.35] { context.draw(text, at: CGPoint(x: origin.x + shift * unit, y: origin.y), anchor: .topLeading) }
                    }
                }
            }
        }
    }

    private func paint(_ path: Path, _ item: DialItem, in context: GraphicsContext, unit: CGFloat) {
        if let fill = item.fill { context.fill(path, with: shading(fill, item, unit)) }
        if let fill = item.fill, fill == "carbon", let image = GaugeFonts.texture("carbon") {
            var inner = context
            inner.clip(to: path)
            inner.draw(Image(nsImage: image), in: CGRect(x: 0, y: 0, width: 200 * unit, height: 200 * unit))
        }
        if let stroke = item.stroke { context.stroke(path, with: .color(Color(dial: stroke)), lineWidth: item.width * unit) }
    }

    private func shading(_ name: String, _ item: DialItem, _ unit: CGFloat) -> GraphicsContext.Shading {
        let box = CGRect(x: (item.x - item.radius) * unit, y: (item.y - item.radius) * unit, width: item.radius * 2 * unit, height: item.radius * 2 * unit)
        func linear(_ stops: [(String, Double)], from: UnitPoint, to: UnitPoint) -> GraphicsContext.Shading {
            .linearGradient(Gradient(stops: stops.map { .init(color: Color(dial: $0.0), location: $0.1) }),
                            startPoint: CGPoint(x: box.minX + box.width * from.x, y: box.minY + box.height * from.y),
                            endPoint: CGPoint(x: box.minX + box.width * to.x, y: box.minY + box.height * to.y))
        }
        func edge(_ stops: [(Double, Double)]) -> GraphicsContext.Shading {
            .radialGradient(Gradient(stops: stops.map { .init(color: .black.opacity($0.0), location: $0.1) }),
                            center: CGPoint(x: box.midX, y: box.midY), startRadius: 0, endRadius: box.width / 2)
        }
        switch name {
        case "satin":
            return linear([("#f4f3ee", 0), ("#b9b8b2", 0.3), ("#8b8a86", 0.55), ("#c9c8c3", 0.8), ("#77767a", 1)], from: UnitPoint(x: 0.15, y: 0), to: UnitPoint(x: 0.85, y: 1))
        case "satinInner": return linear([("#5b5a5c", 0), ("#dddcd7", 1)], from: UnitPoint(x: 0.15, y: 0), to: UnitPoint(x: 0.85, y: 1))
        case "bezel": return linear([("#4a4b4e", 0), ("#17181a", 0.35), ("#050506", 1)], from: UnitPoint(x: 0.2, y: 0), to: UnitPoint(x: 0.8, y: 1))
        case "well": return edge([(0, 0), (0, 0.78), (0.45, 0.95), (0.8, 1)])
        case "wellWhite": return edge([(0, 0), (0, 0.82), (0.42, 1)])
        case "hub":
            return .radialGradient(Gradient(stops: [.init(color: Color(dial: "#55565a"), location: 0), .init(color: Color(dial: "#1c1d1f"), location: 0.5), .init(color: Color(dial: "#070708"), location: 1)]),
                                   center: CGPoint(x: box.minX + box.width * 0.38, y: box.minY + box.height * 0.3), startRadius: 0, endRadius: box.width * 0.6)
        case "glass":
            return .linearGradient(Gradient(colors: [.white.opacity(0.2), .white.opacity(0.02)]), startPoint: CGPoint(x: 60 * unit, y: 12 * unit), endPoint: CGPoint(x: 120 * unit, y: 125 * unit))
        case "carbon": return .color(Color(dial: "#151515"))
        default: return .color(Color(dial: name))
        }
    }
}

/// The blocks of the race look.
private struct DialArc: View {
    let arc: DialFace.Arc
    let face: DialFace
    let fraction: Double
    let red: Bool

    var body: some View {
        GeometryReader { geo in
            let unit = geo.size.width / 200
            RoundArc(start: face.start, sweep: face.sweep, radius: arc.radius, fraction: fraction)
                .stroke(style: StrokeStyle(lineWidth: arc.width * unit, dash: [arc.block * unit, arc.gap * unit]))
        }
    }

    private struct RoundArc: Shape {
        let start, sweep, radius: Double
        var fraction: Double
        var animatableData: Double { get { fraction } set { fraction = newValue } }

        func path(in rect: CGRect) -> Path {
            var path = Path()
            guard fraction > 0.001 else { return path }
            path.addArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: radius * rect.width / 200, startAngle: .degrees(start),
                        endAngle: .degrees(start + sweep * fraction), clockwise: false)
            return path
        }
    }
}

private struct DialPath: Shape {
    let path: String
    func path(in rect: CGRect) -> Path { Path(dial: path, unit: rect.width / 200) }
}

private extension Path {
    /// Reads the paths of `DialFace`: absolute M, L, C, Q and Z commands with spaces in between.
    init(dial text: String, unit: CGFloat) {
        self.init()
        let parts = text.split(separator: " ")
        var i = 0
        func point() -> CGPoint {
            defer { i += 2 }
            guard i + 1 < parts.count, let x = Double(parts[i]), let y = Double(parts[i + 1]) else { return .zero }
            return CGPoint(x: x * unit, y: y * unit)
        }
        while i < parts.count {
            let command = parts[i]
            i += 1
            switch command {
            case "M": move(to: point())
            case "L": addLine(to: point())
            case "Q": let c = point(); addQuadCurve(to: point(), control: c)
            case "C": let a = point(), b = point(); addCurve(to: point(), control1: a, control2: b)
            case "Z": closeSubpath()
            default: break
            }
        }
    }
}

extension Color {
    /// "#rrggbb"
    init(dial hex: String) {
        let value = Int(hex.dropFirst(), radix: 16) ?? 0xffffff
        self.init(red: Double(value >> 16 & 255) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255)
    }
}

/// The dials' own fonts and textures, loaded from SSMKit's resources the first time they are needed.
@MainActor
enum GaugeFonts {
    private static let registered: Void = {
        for name in GaugeAssets.fonts.keys {
            if let url = GaugeAssets.font(name) { CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) }
        }
    }()
    private static var textures: [String: NSImage] = [:]

    nonisolated static func font(_ name: String, size: CGFloat) -> Font {
        MainActor.assumeIsolated { _ = registered }
        return .custom(GaugeAssets.fonts[name] ?? "", fixedSize: size)
    }

    nonisolated static func texture(_ name: String) -> NSImage? {
        MainActor.assumeIsolated {
            if let image = textures[name] { return image }
            guard let url = GaugeAssets.texture(name), let image = NSImage(contentsOf: url) else { return nil }
            textures[name] = image
            return image
        }
    }
}

/// The panel the dials sit in.
struct GaugePanel: View {
    let options: GaugeOptions

    var body: some View {
        let material = DialFace.material(options.look)
        GeometryReader { geo in
            if let image = GaugeFonts.texture(material) {
                Image(nsImage: image).resizable().scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height).clipped()
                    .overlay(RadialGradient(colors: [.clear, .black.opacity(0.62)], center: .top, startRadius: geo.size.width * 0.25, endRadius: max(geo.size.width, geo.size.height)))
                    .overlay(Color.black.opacity(options.night ? 0.5 : 0))
            } else if material == "flat" {
                Color(dial: "#0b0c0e")
            }
        }
        .ignoresSafeArea()
    }
}

/// The row of lights over the gauges that says when to shift.
struct ShiftLightRow: View {
    let rpm: Double?
    let redline: Double

    var body: some View {
        let lit = ShiftLights.lit(rpm: rpm, redline: redline)
        HStack(spacing: 9) {
            ForEach(0..<ShiftLights.count, id: \.self) { i in
                let color = Color(dial: ShiftLights.color(i))
                Circle().fill(i < lit ? color : Color(dial: "#26272a"))
                    .shadow(color: i < lit ? color : .clear, radius: 7)
                    .frame(width: 20, height: 20)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Shift lights, \(lit) of \(ShiftLights.count) on")
    }
}

/// Choosing how the gauges look: the examples show a real dial, so what is picked is what the dashboard gets.
struct GaugeLookView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 14) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(GaugeLook.allCases) { look in
                    let selected = model.gaugeOptions.look == look
                    Button { model.gaugeOptions.look = look } label: {
                        VStack(spacing: 7) {
                            Group {
                                if let dial = model.previewDial(look) {
                                    DialView(dial: dial, value: 6200, text: "6200")
                                } else {
                                    ArcGauge(value: 6200, range: 0...8000, peak: nil, tint: .scopeBlue).overlay {
                                        Text("6200").font(.system(size: 22, weight: .semibold, design: .rounded))
                                    }
                                }
                            }
                            .frame(height: 104)
                            Text(look.title).font(.callout.weight(.medium)).foregroundStyle(.white)
                        }
                        .padding(9)
                        .frame(maxWidth: .infinity)
                        .background(Color(dial: selected ? "#2c3850" : "#26282c"), in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(selected ? Color.scopeBlue : .clear, lineWidth: 2))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .environment(\.colorScheme, .dark)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            if model.gaugeOptions.look != .classic {
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 10) {
                    GridRow {
                        Text("Lighting")
                        swatches(GaugeLight.allCases, selection: $model.gaugeOptions.light, title: \.title) { $0.color }
                    }
                    if model.gaugeOptions.look != .race {
                        GridRow {
                            Text("Needle")
                            swatches(GaugeNeedle.allCases, selection: $model.gaugeOptions.needle, title: \.title) { $0.color }
                        }
                    }
                }
                Toggle("Night: darker, with a stronger glow", isOn: $model.gaugeOptions.night)
                Toggle("Marks at the highest and lowest value", isOn: $model.gaugeOptions.peaks)
                Toggle("Needles sweep once when the car connects", isOn: $model.gaugeOptions.sweep)
            }
            Toggle("Shift lights above the gauges", isOn: $model.gaugeOptions.shiftLights)
            Picker("Red line", selection: $model.gaugeOptions.redline) {
                ForEach(GaugeOptions.redlines, id: \.self) { Text("\(Int($0)) rpm").tag($0) }
            }
            .frame(maxWidth: 230)
            Text("Set the red line to where your own engine's red zone starts. It moves the red part of the dial, the warning lamp and the shift lights.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func swatches<Choice: Identifiable & Equatable>(_ choices: [Choice], selection: Binding<Choice>, title: KeyPath<Choice, String>, color: @escaping (Choice) -> String?) -> some View {
        HStack(spacing: 6) {
            ForEach(choices) { choice in
                Button { selection.wrappedValue = choice } label: {
                    Group {
                        if let hex = color(choice) {
                            Circle().fill(Color(dial: hex))
                        } else {
                            Circle().fill(AngularGradient(colors: [Color(dial: "#b4f0c8"), Color(dial: "#ff9c5a"), Color(dial: "#f0281e"), Color(dial: "#b4f0c8")], center: .center))
                        }
                    }
                    .frame(width: 22, height: 22)
                    .overlay(Circle().strokeBorder(.black.opacity(0.2)))
                    .padding(3)
                    .overlay(Circle().strokeBorder(selection.wrappedValue == choice ? Color.primary : .clear, lineWidth: 2))
                }
                .buttonStyle(.plain)
                .help(choice[keyPath: title])
                .accessibilityLabel(choice[keyPath: title])
                .accessibilityAddTraits(selection.wrappedValue == choice ? .isSelected : [])
            }
        }
    }
}
