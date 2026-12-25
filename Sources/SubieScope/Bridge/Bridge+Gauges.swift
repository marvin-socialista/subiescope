#if os(Windows) || DEBUG
import Foundation
import SSMKit

/// The realistic dials: how they look, and their drawings for the page to show (`js/dials.js`).
extension Bridge {
    struct GaugeLooks: Encodable {
        struct Choice: Encodable {
            let value: String
            let label: String
            /// Nil: the look's own colour.
            let color: String?
        }
        struct Look: Encodable {
            let value: String
            let label: String
            /// Nil for the classic look.
            let dial: DialDrawing?
        }

        let options: GaugeOptions
        /// The texture behind the gauges: dash, metal, flat or none.
        let material: String
        /// The colours for the tiles next to the dials.
        let print: String
        let fill: String
        let looks: [Look]
        let lights: [Choice]
        let needles: [Choice]
        let redlines: [Double]
    }

    struct DialDrawing: Encodable {
        let low: Double
        let high: Double
        let redFrom: Double?
        let face: DialFace

        init(_ dial: Dial) {
            (low, high, redFrom, face) = (dial.scale.low, dial.scale.high, dial.scale.redFrom, dial.face)
        }
    }

    struct ShiftLightState: Encodable {
        let lit: Int
        let colors: [String]
    }

    func registerGauges() {
        slice("gauges.looks") { [model] in
            let options = model.gaugeOptions
            return GaugeLooks(
                options: options, material: DialFace.material(options.look), print: DialFace.print(options), fill: DialFace.fill(options),
                looks: GaugeLook.allCases.map { .init(value: $0.rawValue, label: $0.title, dial: model.previewDial($0).map(DialDrawing.init)) },
                lights: GaugeLight.allCases.map { .init(value: $0.rawValue, label: $0.title, color: $0.color) },
                needles: GaugeNeedle.allCases.map { .init(value: $0.rawValue, label: $0.title, color: $0.color) },
                redlines: GaugeOptions.redlines)
        }

        // The drawing of every dial on the dashboard, by gauge. It only changes with the look, or when a value
        // without a known range runs off its scale.
        slice("gauges.dials", atMost: 4) { [model] in
            var dials: [String: DialDrawing] = [:]
            guard model.gaugeOptions.look != .classic else { return dials }
            for id in model.visibleDashboardIDs {
                guard let parameter = model.parametersByID[id], parameter.kind != .switchBit, model.tileConfig(for: id).style == .dial else { continue }
                let conversion = model.conversion(for: parameter)
                let range = Bridge.gaugeRange(parameter: parameter, conversion: conversion, extremes: model.extremes[id])
                dials[id] = model.dial(name: parameter.displayName, units: conversion?.displayUnits ?? "", range: range).map(DialDrawing.init)
            }
            return dials
        }

        slice("gauges.shiftLights", atMost: 20) { [model] () -> ShiftLightState? in
            guard model.gaugeOptions.shiftLights else { return nil }
            return ShiftLightState(lit: ShiftLights.lit(rpm: model.engineSpeed, redline: model.gaugeOptions.redline),
                                   colors: (0..<ShiftLights.count).map(ShiftLights.color))
        }

        // Goes up when the needles should run to the end of their scale and back.
        slice("gauges.sweeps") { [model] in model.needleSweeps }

        // The fonts and the textures, as data: they are SSMKit's, so the page has no copies of its own.
        request("gauges.assets") { _ in
            var assets: [String: String] = [:]
            for name in GaugeAssets.fonts.keys {
                if let data = GaugeAssets.font(name).flatMap({ try? Data(contentsOf: $0) }) { assets[name] = "data:font/ttf;base64," + data.base64EncodedString() }
            }
            for name in ["carbon", "dash", "metal"] {
                if let data = GaugeAssets.texture(name).flatMap({ try? Data(contentsOf: $0) }) { assets[name] = "data:image/jpeg;base64," + data.base64EncodedString() }
            }
            return assets
        }

        action("gauges.set") { [model] arguments in
            let value = arguments.string("value") ?? "", on = arguments.bool("on")
            switch arguments.string("name") {
            case "look": if let look = GaugeLook(rawValue: value) { model.gaugeOptions.look = look }
            case "light": if let light = GaugeLight(rawValue: value) { model.gaugeOptions.light = light }
            case "needle": if let needle = GaugeNeedle(rawValue: value) { model.gaugeOptions.needle = needle }
            case "redline": if let redline = Double(value), GaugeOptions.redlines.contains(redline) { model.gaugeOptions.redline = redline }
            case "night": model.gaugeOptions.night = on
            case "peaks": model.gaugeOptions.peaks = on
            case "sweep": model.gaugeOptions.sweep = on
            case "shiftLights": model.gaugeOptions.shiftLights = on
            default: break
            }
        }
    }
}
#endif
