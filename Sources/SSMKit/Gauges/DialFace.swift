import Foundation

/// One thing printed on a dial. All sizes are on a square of 200 by 200 with the dial in the middle, so each app
/// only has to scale it and draw it: SwiftUI on the Mac, SVG on Windows, Compose on Android.
public struct DialItem: Encodable, Equatable, Sendable {
    public enum Kind: String, Encodable, Sendable { case circle, path, text }

    public var kind: Kind
    /// Circle: the middle. Text: where the baseline starts, ends or has its middle (`anchor`).
    public var x = 0.0
    public var y = 0.0
    public var radius = 0.0
    /// Path: absolute M, L, C, Q and Z commands with spaces in between.
    public var path = ""
    /// A colour (#rrggbb) or one of the materials: satin, satinInner, bezel, well, wellWhite, hub, glass, carbon.
    public var fill: String?
    public var stroke: String?
    public var width = 0.0
    public var opacity = 1.0
    public var text = ""
    public var size = 0.0
    /// michroma, jost, saira or barlow
    public var font = ""
    /// start, middle or end
    public var anchor = "middle"
    /// The slant of a text, in degrees. Below zero leans to the right.
    public var skew = 0.0
    /// Print that glows with the lighting.
    public var lit = false

    static func circle(_ x: Double, _ y: Double, _ radius: Double, _ fill: String, opacity: Double = 1) -> DialItem {
        var item = DialItem(kind: .circle)
        (item.x, item.y, item.radius, item.fill, item.opacity) = (x, y, radius, fill, opacity)
        return item
    }

    static func ring(_ radius: Double, _ stroke: String, _ width: Double, opacity: Double = 1) -> DialItem {
        var item = DialItem(kind: .circle)
        (item.x, item.y, item.radius, item.stroke, item.width, item.opacity) = (100, 100, radius, stroke, width, opacity)
        return item
    }

    static func path(_ path: String, fill: String? = nil, stroke: String? = nil, width: Double = 0, opacity: Double = 1, lit: Bool = false) -> DialItem {
        var item = DialItem(kind: .path)
        (item.path, item.fill, item.stroke, item.width, item.opacity, item.lit) = (path, fill, stroke, width, opacity, lit)
        return item
    }
}

/// A round dial with a needle, or the segmented arc of the race look, as a drawing.
public struct DialFace: Encodable, Equatable, Sendable {
    /// The value in figures. It changes all the time, so the apps draw it themselves, in Barlow Condensed.
    public struct Readout: Encodable, Equatable, Sendable {
        public let x, y, size: Double
        public let anchor: String
        public let color: String
        /// The room there is for it: a longer text is drawn smaller.
        public let room: Double
    }

    public struct Point: Encodable, Equatable, Sendable {
        public let x, y: Double
    }

    /// The race look: an arc of blocks that fills up.
    public struct Arc: Encodable, Equatable, Sendable {
        public let radius, width: Double
        /// The length of a block and of the gap behind it, along the arc.
        public let block, gap: Double
        public let track, color, redColor: String
    }

    /// Everything under the needle.
    public let items: [DialItem]
    /// The needle, pointing at three o'clock (0 degrees). It turns around the middle.
    public let needle: [DialItem]
    /// Only the needle's outline, for its shadow.
    public let needleShadow: String
    /// Under the needle but over its shadow, then the cap and the glass over everything.
    public let boss: [DialItem]
    public let top: [DialItem]
    /// The mark for the highest and the lowest value seen, pointing at three o'clock.
    public let peak: String
    public let peakColor: String
    /// Degrees clockwise from three o'clock where the scale starts, and how far it goes.
    public let start, sweep: Double
    public let readout: Readout
    /// The warning lamp. Nil on the race look, which turns red as a whole.
    public let lamp: Point?
    public let arc: Arc?
    public let glowColor: String
    public let glowRadius, glowOpacity: Double

    /// The STI logo is a trademark of Subaru. With false here (and in the Kotlin copy) every dial says SUBIESCOPE instead.
    public static let showsSTILogo = true

    /// How far the needle has turned for a place on the scale.
    public func angle(_ fraction: Double) -> Double { start + sweep * fraction }

    static func point(_ degrees: Double, _ radius: Double) -> (x: Double, y: Double) {
        let angle = degrees * .pi / 180
        return (100 + cos(angle) * radius, 100 + sin(angle) * radius)
    }

    private static func number(_ value: Double) -> String { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), value) }

    private static func at(_ degrees: Double, _ radius: Double) -> String {
        let p = point(degrees, radius)
        return number(p.x) + " " + number(p.y)
    }

    private struct Style {
        var start = 135.0, sweep = 270.0
        var face = "#0b0c0c", ink = "#b4f0c8", red = "#ff4236", ticks: String?
        var needle = "#f0281e", ring = "bezel", ringWidth = 6.0
        var font = "michroma", size = 10.0, skew = 0.0, bold = false
        /// How wide one figure is, as a part of its size.
        var figure = 0.5
        var cap = 13.0, needleWidth = 2.6
        /// White dials in daylight.
        var bright = false
    }

    private static func style(_ options: GaugeOptions) -> Style {
        var s = Style()
        switch options.look {
        case .genome:
            (s.start, s.sweep, s.ring, s.ringWidth) = (90, 270, "satin", 9)
            (s.red, s.size, s.skew, s.figure) = ("#ff5a48", 10.2, -10, 0.8)
        case .white:
            (s.face, s.ink, s.red, s.needle, s.ringWidth) = ("#eceae4", "#161616", "#c9202f", "#ff2a1c", 7)
            (s.size, s.skew, s.bold, s.figure, s.cap, s.bright) = (11, -8, true, 0.82, 17, true)
            if options.night { (s.face, s.ink, s.red, s.bright) = ("#1a1b1d", "#ff7a5c", "#ff2f2f", false) }
        case .cluster:
            (s.start, s.sweep, s.ring, s.ringWidth, s.face) = (140, 260, "satin", 9, "#0b0909")
            (s.ink, s.red, s.ticks, s.needle, s.needleWidth) = ("#ff9c5a", "#ff3a2a", "#ff5b38", "#ff8a3c", 1.8)
            (s.font, s.size) = ("jost", 14)
        default:
            (s.face, s.ink, s.needle, s.font, s.size) = ("carbon", "#f5f5f2", "#ffd21f", "saira", 14.5)
        }
        if let color = options.light.color, !s.bright { (s.ink, s.ticks) = (color, nil) }
        if let color = options.needle.color { s.needle = color }
        return s
    }

    /// Nil for the classic look, which the apps draw themselves. `plain` leaves out what is too small to see on a preview.
    public static func make(scale: DialScale, options: GaugeOptions, plain: Bool = false) -> DialFace? {
        switch options.look {
        case .classic: return nil
        case .race: return race(scale: scale, options: options)
        default: return dial(scale: scale, options: options, plain: plain)
        }
    }

    private static func race(scale: DialScale, options: GaugeOptions) -> DialFace {
        let ink = options.light.color ?? "#f4f6f8", color = options.light.color ?? "#35d0ff"
        var items: [DialItem] = []
        func text(_ y: Double, _ size: Double, _ color: String, _ words: String) {
            var item = DialItem(kind: .text)
            (item.x, item.y, item.size, item.fill, item.text, item.font) = (100, y, size, color, words, "barlow")
            items.append(item)
        }
        text(137, 16, "#a5a8ab", scale.isEngineSpeed ? "rpm" : scale.units)
        text(174, 15, "#c9cbcd", scale.words.joined(separator: " "))
        if let red = scale.redFrom {
            let from = 150 + 240 * scale.fraction(red)
            items.append(.path(curve(96, from, 390), stroke: "#ff3b3b", width: 3))
        }
        return DialFace(items: items, needle: [], needleShadow: "", boss: [], top: [],
                        peak: "M 196 97.5 L 186 97.5 L 186 102.5 L 196 102.5 Z", peakColor: "#ffd21f", start: 150, sweep: 240,
                        readout: Readout(x: 100, y: 118, size: 52, anchor: "middle", color: ink, room: 116), lamp: nil,
                        arc: Arc(radius: 82, width: 18, block: 6.4, gap: 1.6, track: "#23262b", color: color, redColor: "#ff3b3b"),
                        glowColor: color, glowRadius: 0, glowOpacity: 0)
    }

    /// Part of a circle as short straight lines: the readers of a path need no arcs.
    static func curve(_ radius: Double, _ from: Double, _ to: Double, start: String = "M") -> String {
        let steps = max(2, Int(abs(to - from) / 4))
        return (0...steps).map { ($0 == 0 ? start : "L") + " " + at(from + (to - from) * Double($0) / Double(steps), radius) }.joined(separator: " ")
    }

    private static func dial(scale: DialScale, options: GaugeOptions, plain: Bool) -> DialFace {
        let s = style(options), genome = options.look == .genome, cluster = options.look == .cluster
        let radius = 100 - s.ringWidth, edge = radius - 5
        var items: [DialItem] = [
            .circle(100, 100, 99.5, s.ring), .circle(100, 100, radius + 2, s.ring == "satin" ? "satinInner" : "#000000"),
            .circle(100, 100, radius, s.face), .circle(100, 100, radius, s.bright ? "wellWhite" : "well"),
        ]

        // The marks, in as few paths as there are kinds of marks.
        var marks: [(key: String, path: String, color: String, width: Double)] = []
        func mark(_ color: String, _ width: Double, _ path: String) {
            let key = color + number(width)
            if let i = marks.firstIndex(where: { $0.key == key }) { marks[i].path += " " + path } else { marks.append((key, path, color, width)) }
        }
        func text(_ x: Double, _ y: Double, _ size: Double, _ color: String, _ words: String, anchor: String = "middle", font: String? = nil, skew: Double = 0, stroke: Bool = false) -> DialItem {
            var item = DialItem(kind: .text)
            (item.x, item.y, item.size, item.fill, item.text, item.anchor) = (x, y, size, color, words, anchor)
            (item.font, item.skew, item.lit) = (font ?? s.font, skew, true)
            if stroke { (item.stroke, item.width) = (color, 1) }
            return item
        }
        let numbers = (0...scale.steps).map(scale.label)
        let longest = numbers.map(\.count).max() ?? 1
        var size = s.size * (scale.isEngineSpeed ? 1.28 : scale.steps > 11 ? 0.74 : scale.steps > 8 ? 0.88 : 1)
        if longest > 3 { size *= longest > 4 ? 0.74 : 0.86 }
        var figures: [DialItem] = []
        let count = scale.steps * scale.subdivisions
        for i in 0...count {
            let share = Double(i) / Double(count), angle = s.start + s.sweep * share, value = scale.low + (scale.high - scale.low) * share
            let red = scale.redFrom.map { value >= $0 - 1e-6 } ?? false
            let major = i % scale.subdivisions == 0
            let middle = !major && scale.subdivisions % 2 == 0 && i % scale.subdivisions == scale.subdivisions / 2
            let length = major ? 13.0 : middle ? 10 : 6.5
            let width = major ? (s.bold ? 3.8 : 2.6) : middle ? (s.bold ? 2.6 : 1.3) : (s.bold ? 1.5 : 1.1)
            mark(red ? s.red : (s.ticks ?? s.ink), width, "M \(at(angle, edge)) L \(at(angle, edge - length))")
            guard major else { continue }
            let label = numbers[i / scale.subdivisions]
            let half = Double(label.count) * size * s.figure / 2
            // Room for the width of the number where the scale runs beside it, for its height where it runs over it.
            let away = 17 + size * 0.36 * abs(sin(angle * .pi / 180)) + max(half - size * 0.1, size * 0.36) * abs(cos(angle * .pi / 180))
            var p = point(angle, edge - away)
            // The Genome scale starts at the bottom, where the needle rests: its first number stands beside the mark.
            if genome, i == 0 { p.x -= half + 3 }
            figures.append(text(p.x, p.y + size * 0.36, size, red ? s.red : s.ink, label, skew: s.skew, stroke: s.bold))
        }
        items += marks.map { .path($0.path, stroke: $0.color, width: $0.width, lit: true) }
        items += figures

        let wide = s.font == "michroma"
        let pink = s.bright ? "#b3267f" : "#e8418c"
        func brand(_ y: Double, _ width: Double) {
            guard showsSTILogo else {
                items.append(text(100, y + width * 0.3, width * 0.19, pink, "SUBIESCOPE", font: "michroma"))
                return
            }
            items.append(.path(STILogo.path(x: 100 - width / 2, y: y, width: width), fill: pink))
        }
        let readout: Readout
        let lamp: Point
        let words = scale.words.joined(separator: " ")
        /// Shrinks a line until it fits between the numbers.
        func fit(_ size: Double, _ words: String, _ room: Double) -> Double { min(size, room / (Double(max(words.count, 1)) * (wide ? 0.86 : 0.52))) }
        if genome {
            for (i, word) in scale.words.enumerated() {
                items.append(text(175 - Double(i) * 3, 117 + Double(i) * 9.5, fit(7.6, word, 52), s.ink, word, anchor: "end"))
            }
            brand(52, 33)
            if showsSTILogo { items.append(text(100, 71.5, 5.6, "#f39a3d", "GENOME")) }
            items.append(text(100, scale.isEngineSpeed ? 130 : 129, scale.isEngineSpeed ? 5.4 : fit(7.4, scale.units, 34), s.ink, scale.units))
            readout = Readout(x: 162, y: scale.words.count > 1 ? 147 : 139, size: 19, anchor: "end", color: s.ink, room: 44)
            lamp = Point(x: 124, y: 155)
        } else if cluster {
            if scale.isEngineSpeed {
                items.append(text(100, 64, 9, s.ink, scale.units))
                brand(120, 32)
            } else {
                items.append(text(100, 66, fit(9.5, words, 52), s.ink, words))
                items.append(text(100, 78, 9.5, s.ink, scale.units))
            }
            items.append(.path("M 77 144 L 123 144 Q 126 144 126 147 L 126 164 Q 126 167 123 167 L 77 167 Q 74 167 74 164 L 74 147 Q 74 144 77 144 Z", fill: "#7a1a0c"))
            readout = Readout(x: 100, y: 162.5, size: 21, anchor: "middle", color: "#ffc88a", room: 46)
            lamp = Point(x: 100, y: 175)
        } else {
            if scale.isEngineSpeed {
                brand(51, 40)
                items.append(text(100, 76.5, wide ? 6.6 : 10, s.ink, "x1000r/min"))
            } else {
                items.append(text(100, wide ? 66 : 68, fit(wide ? 6.8 : 11, words, 56), s.ink, words))
                items.append(text(100, 77, wide ? 6.4 : 10, s.ink, scale.units))
            }
            // The dark window at the bottom, where the real one has its warning lights.
            let bottom = 100 + (radius * radius - 34 * 34).squareRoot() - 1
            let corner = asin(34 / radius) * 180 / .pi
            items.append(.path("M 66 \(number(bottom)) L 78 146 Q 80 141 86 140 Q 100 138 114 140 Q 120 141 122 146 L 134 \(number(bottom)) "
                               + curve(radius, 90 - corner, 90 + corner, start: "L") + " Z", fill: "#0b0b0c"))
            readout = Readout(x: 100, y: 163, size: 21, anchor: "middle", color: s.bright ? "#f3f1ec" : s.ink, room: 42)
            lamp = Point(x: 100, y: 174)
        }

        let tip = 100 + edge - 4, from = 100 + (genome ? 8.0 : 0), w = s.needleWidth
        let outline = "M \(number(from)) \(number(100 - w - 0.5)) L \(number(tip)) 99.2 L \(number(tip)) 100.8 L \(number(from)) \(number(100 + w + 0.5)) Z"
        var needle: [DialItem] = [.path(outline, fill: s.needle)]
        var boss: [DialItem] = [], top: [DialItem] = []
        if genome {
            boss = [.circle(100, 100, 14.5, "#2b2c2e"), .ring(14.5, "#6d6f72", 1), .circle(100, 100, 11, "#151617")]
            needle.append(.path("M 76 97.5 L 92 95 L 122 95 L 126 98 L 126 102 L 122 105 L 92 105 L 76 102.5 Z", fill: "#1b1c1e", stroke: "#4b4d50", width: 0.6))
            needle.append(.path("M 112 97.6 L 140 98 L 140 102 L 112 102.4 Z", fill: s.needle))
            top = [.circle(100, 100, 7, "hub")]
        } else {
            boss = [.circle(101, 101.8, s.cap + 0.8, "#000000", opacity: 0.35)]
            top = [.circle(100, 100, s.cap, "hub"), .ring(s.cap - 2.5, "#ffffff", 1, opacity: 0.08)]
        }
        if !plain {
            let end = at(195, radius - 3)
            top.append(.path(curve(radius - 3, 195, 318) + " Q 112 48 \(end) Z", fill: "glass", opacity: 0.5))
        }
        return DialFace(items: items, needle: needle, needleShadow: outline, boss: boss, top: top,
                        peak: "M \(number(100 + edge + 3)) 96 L \(number(100 + edge - 7)) 100 L \(number(100 + edge + 3)) 104 Z",
                        peakColor: s.bright ? "#1766d6" : "#ffd21f", start: s.start, sweep: s.sweep, readout: readout, lamp: lamp, arc: nil,
                        glowColor: s.ink, glowRadius: s.bright ? 0 : options.night ? 2.6 : 1, glowOpacity: options.night ? 0.8 : 0.33)
    }

    /// What is behind the dials: dash, metal, or flat for the race look. Classic keeps the app's own background.
    public static func material(_ look: GaugeLook) -> String {
        switch look {
        case .genome, .cluster: return "dash"
        case .white, .carbon: return "metal"
        case .race: return "flat"
        case .classic: return "none"
        }
    }

    /// The colour for bars, graphs and figures next to the dials.
    public static func print(_ options: GaugeOptions) -> String {
        if options.look == .race || options.look == .classic { return options.light.color ?? "#f4f6f8" }
        let s = style(options)
        return s.bright ? "#f1efe9" : s.ink
    }

    /// The colour that fills a bar, or draws a graph. Never the needle's: a red bar would look like a warning.
    public static func fill(_ options: GaugeOptions) -> String {
        options.look == .race ? (options.light.color ?? "#35d0ff") : print(options)
    }
}

/// The STI logo as a path, from "STi logo.svg" on Wikimedia Commons. 81.86 wide and 29.86 high.
enum STILogo {
    static let outline = "M 69.312 0 L 65.938 5.906 L 12.281 5.875 C 7.672 5.875 3.906 9.643 3.906 14.25 C 3.906 16.479 4.798 18.579 6.375 20.156 C 7.957 21.733 10.042 22.625 12.281 22.625 L 26.094 22.594 L 26.094 19.219 L 12.281 19.219 C 10.951 19.219 9.695 18.695 8.75 17.75 C 7.812 16.81 7.312 15.581 7.312 14.25 C 7.312 12.922 7.812 11.661 8.75 10.719 C 9.695 9.776 10.951 9.281 12.281 9.281 C 12.281 9.281 66.632 9.281 67.875 9.281 L 71.25 3.375 L 76.031 3.375 L 72.625 9.281 C 74.068 9.281 75.396 9.281 76.531 9.281 L 81.844 0 L 69.312 0 Z M 12.281 12.531 L 12.281 15.906 L 26.469 15.906 C 27.904 15.906 29.234 16.456 30.25 17.469 C 31.261 18.482 31.812 19.822 31.812 21.25 C 31.812 24.207 29.425 26.469 26.469 26.469 L 1.688 26.469 L 0 29.844 L 26.469 29.844 C 28.803 29.844 30.977 29.081 32.625 27.438 C 34.275 25.782 35.188 23.584 35.188 21.25 C 35.188 19.282 34.501 17.43 33.312 15.906 L 38.938 15.906 L 38.938 29.844 L 42.312 29.844 L 42.312 12.531 L 12.281 12.531 Z M 47.188 12.531 L 47.188 29.844 L 50.562 29.844 L 50.562 15.906 L 60.156 15.906 L 52.125 29.844 L 56.031 29.844 L 66 12.531 L 47.188 12.531 Z M 70.75 12.531 L 60.781 29.844 L 64.688 29.844 L 74.656 12.531 L 70.75 12.531 Z"

    static func path(x: Double, y: Double, width: Double) -> String {
        let scale = width / 81.86
        var horizontal = true
        return outline.split(separator: " ").map { part -> String in
            guard let value = Double(part) else { horizontal = true; return String(part) }
            defer { horizontal.toggle() }
            return String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), value * scale + (horizontal ? x : y))
        }.joined(separator: " ")
    }
}

/// The files the dials are drawn with.
public enum GaugeAssets {
    public static let fonts = ["michroma": "Michroma-Regular", "jost": "Jost-Medium", "saira": "SairaSemiCondensed-SemiBold", "barlow": "BarlowCondensed-SemiBold"]

    public static func font(_ name: String) -> URL? { fonts[name].flatMap { SSMResources.url(forGauges: $0 + ".ttf") } }
    /// carbon, dash or metal
    public static func texture(_ name: String) -> URL? { SSMResources.url(forGauges: name + ".jpg") }
}
