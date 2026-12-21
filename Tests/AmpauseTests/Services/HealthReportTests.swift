import Foundation
import Testing

@testable import Ampause

@Test func healthReportIncludesCyclesAndCondition() throws {
    let data = try JSONSerialization.data(withJSONObject: [
        "SPPowerDataType": [
            [
                "sppower_battery_health_info": [
                    "sppower_battery_health_maximum_capacity": "94%",
                    "sppower_battery_cycle_count": 123,
                    "sppower_battery_health": "Good",
                ]
            ]
        ]
    ])
    #expect(HealthReport.parse(data) == HealthReport(capacity: 94, cycles: 123, condition: .normal))
}

@Test func systemHealthReport() throws {
    func read(_ raw: Any) throws -> Int? {
        let data = try JSONSerialization.data(withJSONObject: [
            "SPPowerDataType": [
                [:],
                [
                    "sppower_battery_health_info": [
                        "sppower_battery_health_maximum_capacity": raw
                    ]
                ],
            ]
        ])
        return HealthReport.maximumCapacity(in: data)
    }
    #expect(try read("93\u{00a0}%") == 93)
    #expect(try read("99%") == 99)
    #expect(try read(100) == 100)
    #expect(try read(true) == nil)
    #expect(try read(91.5) == nil)
    #expect(try read("9%1") == nil)
    #expect(try read("9 1 %") == nil)
    #expect(try read("91%%") == nil)
    #expect(try read("101%") == nil)
    #expect(try read("unknown") == nil)
    #expect(HealthReport.maximumCapacity(in: Data()) == nil)
}
