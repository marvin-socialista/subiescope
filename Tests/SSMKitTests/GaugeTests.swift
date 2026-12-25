import Foundation
import Testing
@testable import SSMKit

@Suite struct GaugeTests {
    private func scale(_ name: String, _ units: String, _ range: ClosedRange<Double>, _ look: GaugeLook = .genome) -> DialScale {
        DialScale(name: name, units: units, range: range, look: look, redline: 8000)
    }

    @Test func engineSpeedIsPrintedInThousands() {
        let s = scale("Engine Speed", "rpm", 0...8000)
        #expect(s.high == 9000 && s.steps == 9 && s.label(9) == "9" && s.redFrom == 8000)
        #expect(scale("Engine Speed", "rpm", 0...8000, .white).high == 10000)
        #expect(scale("Engine Speed", "rpm", 0...10400).high == 11000)
        // Only idle seen so far: still the whole scale.
        #expect(scale("Engine Speed", "rpm", 830...870).high == 9000)
        // A small speed such as an idle correction is an ordinary value.
        #expect(scale("Idle Speed Error", "rpm", -500...500).divisor == 1)
    }

    @Test func scalesHaveRoundNumbers() {
        let coolant = scale("Coolant Temperature", "°C", -20...120)
        #expect(coolant.low == -20 && coolant.high == 120 && coolant.step == 20 && coolant.redFrom == 105)
        #expect(scale("Coolant Temperature", "°F", 0...250).redFrom == 221)
        let boost = scale("Manifold Relative Pressure", "bar", -1...2)
        #expect(boost.step == 0.5 && boost.label(0) == "-1" && boost.label(1) == "-0.5" && boost.label(2) == "0" && boost.words == ["BOOST"])
        let lambda = scale("A/F Sensor #1", "Lambda", 0.6...1.4)
        #expect(lambda.steps == 8 && lambda.label(8) == "1.4")
        #expect(scale("Vehicle Speed", "km/h", 0...240).high == 260)
        #expect(scale("Vehicle Speed", "mph", 0...150).high == 160)
    }

    @Test(arguments: [(-120.0, 280.0), (0, 1), (0, 255), (13.71, 14.02), (-0.004, 0.003), (200, 1500), (5, 5), (0, 65535)])
    func anyRangeFits(_ low: Double, _ high: Double) {
        let s = scale("Something", "x", low...high)
        #expect(s.low <= low && s.high >= high)
        #expect(s.steps >= 1 && s.steps <= 10)
        #expect(s.fraction(low) >= 0 && s.fraction(high) <= 1 && s.fraction(nil) == 0 && s.fraction(.nan) == 0)
        #expect(Set((0...s.steps).map(s.label)).count == s.steps + 1, "two marks have the same number")
    }

    @Test func namesAreShort() {
        #expect(scale("Fine Learning Knock Correction", "degrees", -12...8).words == ["LEARNED", "KNOCK"])
        for name in ["Tumble Valve Position Sensor Right", "CO Adjustment", "Gear", "X"] {
            let words = scale(name, "x", 0...10).words
            #expect((1...2).contains(words.count) && words.allSatisfy { $0.count <= 10 && !$0.isEmpty })
        }
    }

    @Test func everyLookHasAFace() throws {
        for look in GaugeLook.allCases {
            var options = GaugeOptions()
            options.look = look
            for night in [false, true] {
                options.night = night
                let face = DialFace.make(scale: scale("Engine Speed", "rpm", 0...8000, look), options: options)
                #expect((face == nil) == (look == .classic))
                guard let face else { continue }
                #expect(face.needle.isEmpty == (look == .race))
                for item in face.items + face.needle + face.boss + face.top where item.kind == .path {
                    #expect(item.path.hasPrefix("M ") && !item.path.contains("nan"))
                }
                _ = try JSONEncoder().encode(face)
            }
        }
        #expect(GaugeAssets.fonts.keys.allSatisfy { GaugeAssets.font($0) != nil })
        #expect(["carbon", "dash", "metal"].allSatisfy { GaugeAssets.texture($0) != nil })
    }

    @Test func savedOptionsSurviveMissingAndUnknownFields() throws {
        var options = GaugeOptions()
        options.look = .carbon
        options.redline = 6700
        #expect(try JSONDecoder().decode(GaugeOptions.self, from: JSONEncoder().encode(options)) == options)
        let old = try JSONDecoder().decode(GaugeOptions.self, from: Data(#"{"look":"hologram","night":true}"#.utf8))
        #expect(old.look == .genome && old.night && old.redline == 8000)
    }

    @Test func shiftLightsFillUpToTheRedZone() {
        #expect(ShiftLights.lit(rpm: nil, redline: 8000) == 0)
        #expect(ShiftLights.lit(rpm: 5000, redline: 8000) == 0)
        #expect(ShiftLights.lit(rpm: 6500, redline: 8000) == 6)
        #expect(ShiftLights.lit(rpm: 7950, redline: 8000) == ShiftLights.count)
    }
}
