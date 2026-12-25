import Foundation

/// How the dials look. `classic` is the plain arc the app always had, which each app draws itself;
/// the others are described by `DialFace`.
public enum GaugeLook: String, Codable, CaseIterable, Identifiable, Sendable {
    case genome, white, cluster, carbon, race, classic
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .genome: return "Genome"
        case .white: return "White STI"
        case .cluster: return "Red cluster"
        case .carbon: return "Carbon"
        case .race: return "Race digital"
        case .classic: return "Classic"
        }
    }
}

/// The colour of the print on a dial. `standard` is the look's own.
public enum GaugeLight: String, Codable, CaseIterable, Identifiable, Sendable {
    case standard, mint, amber, red, blue, white
    public var id: String { rawValue }
    public var title: String { self == .standard ? "Original" : rawValue.capitalized }
    public var color: String? {
        switch self {
        case .standard: return nil
        case .mint: return "#a5f0be"
        case .amber: return "#ffb03b"
        case .red: return "#ff5a48"
        case .blue: return "#7db8ff"
        case .white: return "#f5f5f2"
        }
    }
}

/// The colour of the needle. `standard` is the look's own.
public enum GaugeNeedle: String, Codable, CaseIterable, Identifiable, Sendable {
    case standard, red, yellow, white, blue
    public var id: String { rawValue }
    public var title: String { self == .standard ? "Original" : rawValue.capitalized }
    public var color: String? {
        switch self {
        case .standard: return nil
        case .red: return "#ff2a1c"
        case .yellow: return "#ffd21f"
        case .white: return "#ffffff"
        case .blue: return "#3f9bff"
        }
    }
}

/// Everything a person can choose about the gauges.
public struct GaugeOptions: Codable, Equatable, Hashable, Sendable {
    public var look = GaugeLook.genome
    public var light = GaugeLight.standard
    public var needle = GaugeNeedle.standard
    /// Darker surroundings and a stronger glow; the white dials turn dark with lit print.
    public var night = false
    public var shiftLights = false
    /// Marks at the highest and the lowest value seen.
    public var peaks = true
    /// The needles run to the end and back once when the car connects.
    public var sweep = true
    /// Engine speed where the red zone starts, in rpm. 8000 is a JDM STI (EJ207); many others are lower.
    public var redline = 8000.0

    public static let redlines = stride(from: 5000.0, through: 9000.0, by: 250).map { $0 }

    public init() {}

    // A setting saved by an older or newer version may miss a field: that one is then the default.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        look = (try? c.decode(GaugeLook.self, forKey: .look)) ?? look
        light = (try? c.decode(GaugeLight.self, forKey: .light)) ?? light
        needle = (try? c.decode(GaugeNeedle.self, forKey: .needle)) ?? needle
        night = (try? c.decode(Bool.self, forKey: .night)) ?? night
        shiftLights = (try? c.decode(Bool.self, forKey: .shiftLights)) ?? shiftLights
        peaks = (try? c.decode(Bool.self, forKey: .peaks)) ?? peaks
        sweep = (try? c.decode(Bool.self, forKey: .sweep)) ?? sweep
        redline = (try? c.decode(Double.self, forKey: .redline)) ?? redline
        if !redline.isFinite { redline = 8000 }
        redline = min(9000, max(5000, redline))
    }
}

/// The row of lights over the gauges that says when to shift.
public enum ShiftLights {
    public static let count = 12

    /// How many are lit. The first comes on 3000 rpm before the red zone, the last just before it.
    public static func lit(rpm: Double?, redline: Double) -> Int {
        guard let rpm, rpm.isFinite else { return 0 }
        return min(count, max(0, Int((rpm - (redline - 3000)) / 2900 * Double(count) + 0.001)))
    }

    /// green, yellow or red
    public static func color(_ index: Int) -> String {
        index < 5 ? "#35e07a" : index < 9 ? "#ffc62b" : "#ff2f3f"
    }
}

/// The scale printed on a dial: round numbers around the range of a value.
public struct DialScale: Hashable, Sendable {
    /// The ends of the scale, in the value's own units.
    public let low: Double
    public let high: Double
    /// From one number to the next.
    public let step: Double
    /// The small marks between two numbers divide the step in this many parts.
    public let subdivisions: Int
    /// The numbers are printed divided by this: 1000 for engine speed.
    public let divisor: Double
    /// Where the red zone starts, when there is one.
    public let redFrom: Double?
    /// The name of the value in one or two short lines, in capitals.
    public let words: [String]
    /// What is printed as units.
    public let units: String

    /// Whether this is engine speed, which gets the logo and the widest scale.
    public var isEngineSpeed: Bool { divisor == 1000 }

    public var steps: Int { Int(((high - low) / step).rounded()) }

    /// Where a value sits on the scale, from 0 to 1.
    public func fraction(_ value: Double?) -> Double {
        guard let value, value.isFinite, high > low else { return 0 }
        return min(1, max(0, (value - low) / (high - low)))
    }

    /// The number at a step: "4", "0.5", "-10".
    public func label(_ index: Int) -> String {
        let value = (low + Double(index) * step) / divisor
        let size = step / divisor
        var decimals = 0
        while decimals < 5, abs(size * pow(10, Double(decimals)) - (size * pow(10, Double(decimals))).rounded()) > 1e-6 { decimals += 1 }
        // Steps of a half read better without the ".0" on every other number.
        if decimals == 1, abs(size - 0.5) < 1e-9, abs(value - value.rounded()) < 1e-9 { decimals = 0 }
        let text = String(format: "%.\(decimals)f", value)
        // No minus sign in front of a zero.
        return Double(text) == 0 ? String(text.drop { $0 == "-" }) : text
    }

    /// `name` and `units` as the app shows them ("Coolant Temperature", "°C").
    public init(name: String, units: String, range: ClosedRange<Double>, look: GaugeLook, redline: Double) {
        let key = name.lowercased(), unit = units.lowercased()
        words = Self.words(for: name)
        var lo = range.lowerBound.isFinite ? range.lowerBound : 0
        var hi = range.upperBound.isFinite ? range.upperBound : 100
        if hi <= lo { hi = lo + 1 }

        // Before the engine has revved the range is only what was seen so far: idle. The plain engine speed needs no proof.
        if unit == "rpm", key == "engine speed" || (hi >= 3000 && key.contains("engine speed")) {
            // The white dials of the STI run to ten, the others to nine.
            low = 0
            high = max(look == .white ? 10000 : 9000, (hi / 1000).rounded(.up) * 1000)
            step = 1000
            subdivisions = look == .white ? 10 : 5
            divisor = 1000
            redFrom = redline
            self.units = "x1000 r/min"
            return
        }
        divisor = 1
        self.units = units
        if key.contains("vehicle speed"), lo >= 0 {
            low = 0
            step = 20
            high = max(unit == "mph" ? 160 : 260, (hi / 20).rounded(.up) * 20)
            subdivisions = 4
            redFrom = nil
            return
        }
        // The smallest round step that needs ten numbers or fewer.
        var size = pow(10, floor(log10((hi - lo) / 10)))
        var parts = 5
        search: while true {
            for (factor, division) in [(1.0, 5), (2, 4), (5, 5)] {
                let candidate = size * factor
                let from = (lo / candidate + 1e-9).rounded(.down) * candidate, to = (hi / candidate - 1e-9).rounded(.up) * candidate
                if (to - from) / candidate <= 10.001 {
                    (lo, hi, size, parts) = (from, to, candidate, division)
                    break search
                }
            }
            size *= 10
        }
        low = lo
        high = hi
        step = size
        subdivisions = parts
        let fahrenheit = unit.hasSuffix("f")
        var red: Double?
        if key.contains("coolant temperature") { red = fahrenheit ? 221 : 105 }
        if key.contains("oil temperature") { red = fahrenheit ? 266 : 130 }
        redFrom = red.flatMap { $0 < hi ? $0 : nil }
    }

    /// Short names for what is on most dashboards. Anything else is shortened word by word.
    static func words(for name: String) -> [String] {
        let known: [(String, [String])] = [
            ("engine speed", ["ENGINE", "SPEED"]), ("vehicle speed", ["SPEED"]),
            ("manifold relative pressure", ["BOOST"]), ("manifold absolute pressure", ["MANIFOLD", "PRESS"]),
            ("target boost", ["TARGET", "BOOST"]), ("atmospheric pressure", ["ATMO", "PRESS"]),
            ("coolant temperature", ["WATER", "TEMP"]), ("oil temperature", ["OIL", "TEMP"]),
            ("intake air temperature", ["INTAKE", "TEMP"]), ("exhaust gas temperature", ["EXHAUST", "TEMP"]),
            ("feedback knock correction", ["FEEDBACK", "KNOCK"]), ("fine learning knock correction", ["LEARNED", "KNOCK"]),
            ("ignition total timing", ["IGNITION", "TIMING"]), ("ignition timing", ["IGNITION", "TIMING"]),
            ("throttle opening angle", ["THROTTLE"]), ("accelerator pedal", ["PEDAL"]),
            ("mass airflow", ["AIRFLOW"]), ("battery voltage", ["VOLTS"]), ("gear position", ["GEAR"]),
            ("short term fuel trim", ["SHORT", "TRIM"]), ("long term fuel trim", ["LONG", "TRIM"]),
            ("engine load", ["ENGINE", "LOAD"]), ("wideband", ["WIDEBAND"]), ("wastegate duty", ["WASTEGATE"]),
            ("a/f sensor", ["AIR/FUEL"]), ("a/f correction", ["A/F", "CORR"]), ("a/f learning", ["A/F", "LEARNED"]),
        ]
        let key = name.lowercased()
        if let match = known.first(where: { key.contains($0.0) }) { return match.1 }
        let short = ["TEMPERATURE": "TEMP", "PRESSURE": "PRESS", "CORRECTION": "CORR", "POSITION": "POS", "VOLTAGE": "VOLTS",
                     "INJECTOR": "INJ", "PRIMARY": "PRIM", "SECONDARY": "SEC", "RELATIVE": "REL", "ABSOLUTE": "ABS"]
        let parts = name.uppercased().split { $0 == " " || $0 == "(" || $0 == ")" }.map { short[String($0)] ?? String($0) }.filter { !$0.hasPrefix("#") }
        var lines: [String] = []
        for part in parts {
            let word = String(part.prefix(10))
            if let last = lines.last, last.count + 1 + word.count <= 9 {
                lines[lines.count - 1] = last + " " + word
            } else if lines.count < 2 {
                lines.append(word)
            } else {
                break
            }
        }
        return lines.isEmpty ? [""] : lines
    }
}
