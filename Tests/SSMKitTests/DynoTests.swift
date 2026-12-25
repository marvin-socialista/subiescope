import Foundation
import Testing
@testable import SSMKit

@Suite("Virtual dyno")
struct DynoTests {
    /// A simulated 3rd gear pull written as a RomRaider style log. With `emptyBoostEvery`, every so
    /// many rows have no boost value, as in a log where the car did not answer in time.
    func pullLog(emptyBoostEvery gap: Int? = nil) -> RecordedLog {
        let world = DemoWorld()
        world.setScenario(.wotPull)
        var csv = "Time (msec),Engine Speed (rpm),Throttle Opening Angle (%),Vehicle Speed (km/h),Intake Air Temperature (C),Manifold Relative Pressure (kPa)\n"
        var t = 0.0
        var row = 0
        while t < 40 {
            let v = world.sample(at: t)
            let boost = gap.map { row % $0 == 0 } == true ? "" : "\(v["mrp"]!)"
            csv += "\(Int(t * 1000)),\(v["rpm"]!),\(v["throttle"]!),\(v["speed"]!),\(v["iat"]!),\(boost)\n"
            t += 0.07
            row += 1
        }
        return RecordedLog.parse(csv)
    }

    @Test func findsPullsAndComputesPower() throws {
        let log = pullLog()
        let pulls = VirtualDyno.findPulls(in: log)
        #expect(pulls.count == 2)   // 40 s of the 20 s pull cycle
        var settings = DynoSettings()
        settings.gear = nil
        #expect(VirtualDyno.detectGear(log: log, rows: pulls[0], settings: settings) == 3)
        let run = try #require(VirtualDyno.run(log: log, rows: pulls[0], settings: settings))
        let peak = try #require(run.peakPower)
        // The simulator accelerates steadily from 2,600 to 6,800 rpm in 8 s:
        // about 160 kW at the wheels near the top for a 1,560 kg car.
        #expect(peak.wheelPower > 130_000 && peak.wheelPower < 200_000, "\(peak.wheelPower)")
        #expect(peak.rpm > 6000)
        #expect((run.peakTorque?.torque ?? 0) > 150)
    }

    @Test func emptyBoostCellsDoNotSpoilTheCurve() throws {
        let full = pullLog()
        let gaps = pullLog(emptyBoostEvery: 3)
        let settings = DynoSettings()
        let whole = try #require(VirtualDyno.run(log: full, rows: VirtualDyno.findPulls(in: full)[0], settings: settings))
        let run = try #require(VirtualDyno.run(log: gaps, rows: VirtualDyno.findPulls(in: gaps)[0], settings: settings))
        // Every rpm step still has a boost value, from the rows that did have one.
        let boost = run.points.compactMap(\.boost)
        #expect(boost.allSatisfy { $0.isFinite }, "\(boost)")
        #expect(boost.count >= run.points.count * 3 / 4, "\(boost.count) of \(run.points.count)")
        // And the peak is where it was with every row filled in.
        let peak = try #require(boost.max())
        let wholePeak = try #require(whole.points.compactMap(\.boost).max())
        #expect(abs(peak - wholePeak) < 5, "\(peak) against \(wholePeak)")
    }

    /// A 3rd gear pull from 2,600 rpm, 562 rpm a second, 10 rows a second, with room to spoil it.
    func steadyPull(_ change: (Int, Double) -> Double) -> RecordedLog {
        var csv = "Time (msec),Engine Speed (rpm),Throttle Opening Angle (%)\n0,850,1\n"
        for row in 1...80 {
            csv += "\(row * 100),\(change(row, 2600 + 56.2 * Double(row - 1))),100\n"
        }
        return RecordedLog.parse(csv)
    }

    @Test func leavesOutAJumpAtTheStart() throws {
        // The throttle is already open while engine speed still shows idle, for one row and for three.
        for stale in [1, 3] {
            let log = steadyPull { row, rpm in row <= stale ? 850 : rpm }
            let run = try #require(VirtualDyno.runs(log: log, settings: DynoSettings()).first)
            #expect((run.points.first?.rpm ?? 0) >= 2600)
            let peak = try #require(run.peakPower)
            #expect(peak.rpm > 6000 && peak.wheelPower < 200_000, "\(peak)")
            #expect(run.quality.verdict == .good, "\(run.quality.issues)")
        }
    }

    @Test func aJumpHalfwayIsNotTrusted() throws {
        let log = steadyPull { row, rpm in row > 40 ? rpm + 900 : rpm }
        let run = try #require(VirtualDyno.runs(log: log, settings: DynoSettings()).first)
        #expect(run.quality.verdict == .retry)
    }

    /// The demo car's own drive, with engine speed read one row before the throttle, as over OBD-II.
    @Test func demoDriveGivesBelievablePower() throws {
        for step in [0.05, 0.1] {
            let world = DemoWorld()
            var csv = "Time (msec),Engine Speed (rpm),Throttle Opening Angle (%),Vehicle Speed (km/h)\n"
            var before = 850.0
            for row in 0..<Int(100 / step) {
                let v = world.sample(at: Double(row) * step)
                csv += "\(Int(Double(row) * step * 1000)),\(before),\(v["throttle"]!),\(v["speed"]!)\n"
                before = v["rpm"]!
            }
            var settings = DynoSettings()
            settings.gear = nil
            let runs = VirtualDyno.runs(log: RecordedLog.parse(csv), settings: settings)
            #expect(runs.count >= 4)
            for run in runs {
                let peak = try #require(run.peakPower)
                #expect(peak.rpm > 4500 && PowerUnit.ps.convert(run.crankPower(peak.wheelPower)) < 350, "\(run.id): \(peak)")
            }
        }
    }

    @Test func tireMaths() {
        let s = DynoSettings()
        #expect(abs(s.tireDiameterM - 0.6532) < 0.001)                  // 245/40R18
        #expect(abs(s.speed(rpm: 6000, gear: 3) * 3.6 - 107.6) < 1)      // km/h in 3rd at 6,000 rpm
    }
}
