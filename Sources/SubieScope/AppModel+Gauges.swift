import Foundation
import SSMKit

/// A dial as it is drawn: the numbers around it and the drawing itself.
struct Dial: Equatable {
    let scale: DialScale
    let face: DialFace
}

extension AppModel {
    static func savedGaugeOptions() -> GaugeOptions {
        let defaults = UserDefaults.standard
        var options = defaults.data(forKey: "gaugeOptions").flatMap { try? JSONDecoder().decode(GaugeOptions.self, from: $0) } ?? GaugeOptions()
        if let look = defaults.string(forKey: "gaugeLook").flatMap(GaugeLook.init(rawValue:)) { options.look = look }
        return options
    }

    /// The dial for a value, or nil when the classic look is on. The drawing is made once for every scale.
    func dial(name: String, units: String, range: ClosedRange<Double>, options: GaugeOptions? = nil, plain: Bool = false) -> Dial? {
        let options = options ?? gaugeOptions
        guard options.look != .classic else { return nil }
        let scale = DialScale(name: name, units: units, range: range, look: options.look, redline: options.redline)
        return DialCache.shared.dial(scale: scale, options: options, plain: plain)
    }

    /// A tachometer to show what a look is like.
    func previewDial(_ look: GaugeLook) -> Dial? {
        var options = gaugeOptions
        options.look = look
        return dial(name: "Engine Speed", units: "rpm", range: 0...8000, options: options, plain: true)
    }

    /// Engine speed, for the shift lights: nil when the car is not asked for it.
    var engineSpeed: Double? { resolve("Engine Speed").flatMap { latest[$0.id] } }

    /// The red zone, or knock and a dropped IAM: the dial's warning lamp is on.
    static func dialWarns(_ scale: DialScale, value: Double?, tint: String) -> Bool {
        guard let value, value.isFinite else { return false }
        return scale.redFrom.map { value >= $0 } ?? false || tint == "red" || tint == "orange"
    }
}

@MainActor
private final class DialCache {
    static let shared = DialCache()

    private struct Key: Hashable {
        let scale: DialScale
        let options: GaugeOptions
        let plain: Bool
    }

    private var dials: [Key: Dial] = [:]

    func dial(scale: DialScale, options: GaugeOptions, plain: Bool) -> Dial? {
        let key = Key(scale: scale, options: options, plain: plain)
        if let dial = dials[key] { return dial }
        guard let face = DialFace.make(scale: scale, options: options, plain: plain) else { return nil }
        // Scales that follow an unknown value change now and then: start over instead of growing for ever.
        if dials.count > 200 { dials.removeAll() }
        let dial = Dial(scale: scale, face: face)
        dials[key] = dial
        return dial
    }
}
