import XCTest
@testable import LeaveBy

/// A provider that offers two routes for every drive: a fast one and a slower one.
private struct TwoRouteProvider: TravelTimeProvider {
    var fastest: TimeInterval = 20 * 60
    var slower: TimeInterval = 28 * 60

    func travelTime(from: Place, to: Place, timing: Timing) async throws -> TimeInterval { fastest }

    func routes(from: Place, to: Place, timing: Timing) async throws -> [RouteInfo] {
        [
            RouteInfo(travelTime: fastest, path: [], name: "I-65"),
            RouteInfo(travelTime: slower, path: [], name: "US-31")
        ]
    }
}

final class RouteChoiceTests: XCTestCase {

    private let home = Place(name: "Home", address: "", latitude: 35.7, longitude: -86.9)
    private let office = Place(name: "Office", address: "", latitude: 36.1, longitude: -86.78)
    private let arrival = Date(timeIntervalSince1970: 2_000_000_000)

    private func trip(choices: [String: String] = [:]) -> Trip {
        Trip(start: home, destination: office, mode: .arriveBy, time: arrival, routeChoices: choices)
    }

    func testDefaultsToFastestRoute() async throws {
        let plan = try await RouteEngine.plan(for: trip(), provider: TwoRouteProvider())
        let leg = try XCTUnwrap(plan.legs.first)
        XCTAssertEqual(leg.options.count, 2)
        XCTAssertEqual(leg.choice, 0)
        XCTAssertEqual(leg.travelTime, 20 * 60)
        XCTAssertEqual(plan.leaveAt, arrival.addingTimeInterval(-20 * 60))
    }

    func testChosenRouteMovesTheLeaveTime() async throws {
        let key = Trip.legKey(from: home, to: office)
        let plan = try await RouteEngine.plan(for: trip(choices: [key: "US-31"]), provider: TwoRouteProvider())
        let leg = try XCTUnwrap(plan.legs.first)
        XCTAssertEqual(leg.choice, 1)
        XCTAssertEqual(leg.travelTime, 28 * 60)
        XCTAssertEqual(plan.leaveAt, arrival.addingTimeInterval(-28 * 60))
    }

    func testUnknownRouteNameFallsBackToFastest() async throws {
        let key = Trip.legKey(from: home, to: office)
        let plan = try await RouteEngine.plan(for: trip(choices: [key: "Nowhere Rd"]), provider: TwoRouteProvider())
        XCTAssertEqual(plan.legs.first?.choice, 0)
    }

    func testProviderWithoutAlternatesGivesOneOption() async throws {
        struct OneRoute: TravelTimeProvider {
            func travelTime(from: Place, to: Place, timing: Timing) async throws -> TimeInterval { 600 }
        }
        let plan = try await RouteEngine.plan(for: trip(), provider: OneRoute())
        XCTAssertEqual(plan.legs.first?.options.count, 1)
        XCTAssertEqual(plan.legs.first?.choice, 0)
    }

    @MainActor
    func testViewModelStoresTheChoiceByRoadName() async throws {
        let model = TripViewModel(provider: TwoRouteProvider(), trip: trip())
        await model.calculate()
        let leg = try XCTUnwrap(model.plan?.legs.first)

        model.chooseRoute(1, for: leg)
        XCTAssertEqual(model.routeChoices[leg.key], "US-31")
        XCTAssertEqual(model.trip?.routeChoices[leg.key], "US-31")

        await model.calculate()
        XCTAssertEqual(model.plan?.legs.first?.choice, 1)
    }
}
