import XCTest
@testable import LeaveBy

final class TrafficTests: XCTestCase {

    private func leg(travel: TimeInterval, freeFlow: TimeInterval?) -> Leg {
        let place = Place(name: "A", address: "", latitude: 0, longitude: 0)
        let now = Date()
        return Leg(
            from: place,
            to: place,
            travelTime: travel,
            departure: now,
            arrival: now.addingTimeInterval(travel),
            dwellAtDestination: 0,
            path: [],
            freeFlowTime: freeFlow
        )
    }

    func testUnknownWithoutBaseline() {
        let result = leg(travel: 1_200, freeFlow: nil)
        XCTAssertEqual(result.trafficLevel, .unknown)
        XCTAssertEqual(result.trafficDelay, 0)
    }

    func testClearUnderNinetySeconds() {
        let result = leg(travel: 1_260, freeFlow: 1_200)
        XCTAssertEqual(result.trafficLevel, .clear)
    }

    func testModerateAndHeavy() {
        XCTAssertEqual(leg(travel: 1_320, freeFlow: 1_200).trafficLevel, .moderate)
        XCTAssertEqual(leg(travel: 1_600, freeFlow: 1_200).trafficLevel, .heavy)
    }

    func testDelayNeverNegative() {
        XCTAssertEqual(leg(travel: 1_000, freeFlow: 1_200).trafficDelay, 0)
    }

    func testPlanTotalsDelays() {
        let plan = Plan(
            leaveAt: Date(),
            arriveBy: Date(),
            legs: [leg(travel: 1_500, freeFlow: 1_200), leg(travel: 900, freeFlow: 800)],
            mode: .arriveBy
        )
        XCTAssertEqual(plan.totalTrafficDelay, 400)
    }
}
