// Puts made-up entries into Apple Health IN THE SIMULATOR, for the [store] checks of GMHealth's self-test.
// It is built for the simulator only. The entries: see seed() and "store: seed" in scr_gh_tests.gml.
import HealthKit
import SwiftUI

@main
struct SeedApp: App {
    @State private var state = "SEED RUNNING"
    var body: some Scene {
        WindowGroup { Text(state).accessibilityIdentifier("state").task { state = await seed() } }
    }
}

func seed() async -> String {
    #if targetEnvironment(simulator)
    let store = HKHealthStore()
    let steps = HKQuantityType(.stepCount), floors = HKQuantityType(.flightsClimbed), heart = HKQuantityType(.heartRate)
    let sleep = HKCategoryType(.sleepAnalysis)
    do {
        try await store.requestAuthorization(toShare: [steps, floors, heart, sleep], read: [])
        let cal = Calendar.current
        var list: [HKSample] = []
        for back in 1...3 {
            let day = cal.date(byAdding: .day, value: -back, to: cal.startOfDay(for: Date()))!
            func at(_ h: Int, _ m: Int = 0) -> Date { cal.date(bySettingHour: h, minute: m, second: 0, of: day)! }
            func add(_ t: HKQuantityType, _ unit: HKUnit, _ v: Double, _ a: Date, _ b: Date, _ meta: [String: Any]? = nil) {
                list.append(HKQuantitySample(type: t, quantity: HKQuantity(unit: unit, doubleValue: v), start: a, end: b, metadata: meta))
            }
            for i in 0..<8 { add(steps, .count(), 500, at(9 + i), at(9 + i, 30)) }
            add(steps, .count(), 1111, at(20), at(20, 30), [HKMetadataKeyWasUserEntered: true])
            add(floors, .count(), 3, at(12), at(12, 10))
            for i in 0..<3 { add(heart, HKUnit.count().unitDivided(by: .minute()), Double(60 + i * 10), at(10, i * 10), at(10, i * 10)) }
            let bed = cal.date(byAdding: .hour, value: -1, to: day)!
            let parts: [(Int, Int, HKCategoryValueSleepAnalysis)] = [(0, 480, .inBed), (0, 180, .asleepCore), (180, 270, .asleepDeep), (270, 300, .awake), (300, 480, .asleepREM)]
            for (a, b, v) in parts {
                list.append(HKCategorySample(type: sleep, value: v.rawValue, start: bed.addingTimeInterval(Double(a * 60)), end: bed.addingTimeInterval(Double(b * 60))))
            }
        }
        try await store.save(list)
        return "SEED OK"
    } catch { return "SEED FAILED \(error)" }
    #else
    return "SEED REFUSED: not a simulator"
    #endif
}
