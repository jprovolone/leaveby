import Foundation
import XCTest
@testable import LeaveBy

/// One call the fake provider received, so tests can check the arriveBy we asked with.
private struct ProviderCall: Equatable {
    var from: String
    var to: String
    var arriveBy: Date
}

/// Builds the dictionary key for a pair of places.
private func travelKey(_ from: String, _ to: String) -> String {
    from + "->" + to
}

/// Remembers every provider call. A class so a FakeProvider struct can share it.
private final class CallRecorder: @unchecked Sendable {
    private var storage: [ProviderCall] = []
    private let lock = NSLock()

    func record(_ call: ProviderCall) {
        lock.lock()
        defer { lock.unlock() }
        storage.append(call)
    }

    var calls: [ProviderCall] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}

/// Returns a fixed travel time per (from.name, to.name) pair, or throws on demand.
private struct FakeProvider: TravelTimeProvider {
    var travelTimes: [String: TimeInterval]
    var failure: RouteError?
    let recorder = CallRecorder()

    init(travelTimes: [String: TimeInterval] = [:], failure: RouteError? = nil) {
        self.travelTimes = travelTimes
        self.failure = failure
    }

    func travelTime(from: Place, to: Place, timing: Timing) async throws -> TimeInterval {
        recorder.record(ProviderCall(from: from.name, to: to.name, arriveBy: timing.date))

        if let failure = failure {
            throw failure
        }

        let key = travelKey(from.name, to.name)
        guard let seconds = travelTimes[key] else {
            throw RouteError.noRoute(from: from.name, to: to.name)
        }
        return seconds
    }
}

final class RouteEngineTests: XCTestCase {
    private let reference = Date(timeIntervalSince1970: 1_800_000_000)

    private func place(_ name: String) -> Place {
        Place(name: name, address: name + " address", latitude: 0, longitude: 0)
    }

    private func trip(stops: [Stop], arriveBy: Date, mode: TimeMode = .arriveBy) -> Trip {
        Trip(
            start: place("Start"),
            stops: stops,
            destination: place("Destination"),
            mode: mode,
            time: arriveBy
        )
    }

    // 1) No stops: exactly one leg.
    func testNoStopsProducesOneLeg() async throws {
        let arriveBy = reference
        let provider = FakeProvider(travelTimes: [
            travelKey("Start", "Destination"): 30 * 60
        ])

        let plan = try await RouteEngine.plan(for: trip(stops: [], arriveBy: arriveBy), provider: provider)

        XCTAssertEqual(plan.legs.count, 1)
        XCTAssertEqual(plan.arriveBy, arriveBy)
        XCTAssertEqual(plan.leaveAt, arriveBy.addingTimeInterval(-30 * 60))

        let leg = try XCTUnwrap(plan.legs.first)
        XCTAssertEqual(leg.from.name, "Start")
        XCTAssertEqual(leg.to.name, "Destination")
        XCTAssertEqual(leg.travelTime, 30 * 60)
        XCTAssertEqual(leg.departure, arriveBy.addingTimeInterval(-30 * 60))
        XCTAssertEqual(leg.arrival, arriveBy)
        XCTAssertEqual(leg.dwellAtDestination, 0)

        XCTAssertEqual(provider.recorder.calls, [
            ProviderCall(from: "Start", to: "Destination", arriveBy: arriveBy)
        ])
    }

    // 2) Two stops, dwell 10 and 20 minutes, legs 15/25/35 minutes.
    func testTwoStopsTimingAndProviderQueries() async throws {
        let arriveBy = reference
        let minute: TimeInterval = 60

        let stop1 = Stop(place: place("Stop1"), minutes: 10)
        let stop2 = Stop(place: place("Stop2"), minutes: 20)

        let provider = FakeProvider(travelTimes: [
            travelKey("Start", "Stop1"): 15 * minute,
            travelKey("Stop1", "Stop2"): 25 * minute,
            travelKey("Stop2", "Destination"): 35 * minute
        ])

        let plan = try await RouteEngine.plan(
            for: trip(stops: [stop1, stop2], arriveBy: arriveBy),
            provider: provider
        )

        XCTAssertEqual(plan.legs.count, 3)
        XCTAssertEqual(plan.arriveBy, arriveBy)
        XCTAssertEqual(plan.leaveAt, arriveBy.addingTimeInterval(-105 * minute))

        // Leg 1: Start -> Stop1.
        XCTAssertEqual(plan.legs[0].from.name, "Start")
        XCTAssertEqual(plan.legs[0].to.name, "Stop1")
        XCTAssertEqual(plan.legs[0].travelTime, 15 * minute)
        XCTAssertEqual(plan.legs[0].departure, arriveBy.addingTimeInterval(-105 * minute))
        XCTAssertEqual(plan.legs[0].arrival, arriveBy.addingTimeInterval(-90 * minute))
        XCTAssertEqual(plan.legs[0].dwellAtDestination, 10 * minute)

        // Leg 2: Stop1 -> Stop2.
        XCTAssertEqual(plan.legs[1].from.name, "Stop1")
        XCTAssertEqual(plan.legs[1].to.name, "Stop2")
        XCTAssertEqual(plan.legs[1].travelTime, 25 * minute)
        XCTAssertEqual(plan.legs[1].departure, arriveBy.addingTimeInterval(-80 * minute))
        XCTAssertEqual(plan.legs[1].arrival, arriveBy.addingTimeInterval(-55 * minute))
        XCTAssertEqual(plan.legs[1].dwellAtDestination, 20 * minute)

        // Leg 3: Stop2 -> Destination.
        XCTAssertEqual(plan.legs[2].from.name, "Stop2")
        XCTAssertEqual(plan.legs[2].to.name, "Destination")
        XCTAssertEqual(plan.legs[2].travelTime, 35 * minute)
        XCTAssertEqual(plan.legs[2].departure, arriveBy.addingTimeInterval(-35 * minute))
        XCTAssertEqual(plan.legs[2].arrival, arriveBy)
        XCTAssertEqual(plan.legs[2].dwellAtDestination, 0)

        // Queried backwards, and each stop's dwell is subtracted from the time
        // we must be standing at that stop.
        XCTAssertEqual(provider.recorder.calls, [
            ProviderCall(from: "Stop2", to: "Destination", arriveBy: arriveBy),
            ProviderCall(from: "Stop1", to: "Stop2", arriveBy: arriveBy.addingTimeInterval(-55 * minute)),
            ProviderCall(from: "Start", to: "Stop1", arriveBy: arriveBy.addingTimeInterval(-90 * minute))
        ])
    }

    // 3) A provider error comes straight back out.
    func testProviderErrorIsRethrown() async throws {
        let failure = RouteError.noRoute(from: "Start", to: "Destination")
        let provider = FakeProvider(
            travelTimes: [travelKey("Start", "Destination"): 30 * 60],
            failure: failure
        )

        do {
            _ = try await RouteEngine.plan(for: trip(stops: [], arriveBy: reference), provider: provider)
            XCTFail("Expected RouteEngine.plan to throw")
        } catch let error as RouteError {
            XCTAssertEqual(error, failure)
        }
    }

    // 4) isLate is true once now is past the leave time.
    func testIsLateWhenNowIsAfterLeaveAt() async throws {
        let arriveBy = reference
        let provider = FakeProvider(travelTimes: [
            travelKey("Start", "Destination"): 30 * 60
        ])

        let plan = try await RouteEngine.plan(for: trip(stops: [], arriveBy: arriveBy), provider: provider)

        XCTAssertEqual(plan.leaveAt, arriveBy.addingTimeInterval(-30 * 60))
        XCTAssertTrue(plan.isLate(now: arriveBy))
        XCTAssertTrue(plan.isLate(now: plan.leaveAt.addingTimeInterval(1)))
        XCTAssertFalse(plan.isLate(now: plan.leaveAt))
        XCTAssertFalse(plan.isLate(now: plan.leaveAt.addingTimeInterval(-1)))
    }

    // 5) Leave at: plan forwards, dwell added after each stop, arrival is the output.
    func testLeaveAtPlansForwards() async throws {
        let start = reference
        let minute: TimeInterval = 60
        let stop1 = Stop(place: place("Stop1"), minutes: 10)

        let provider = FakeProvider(travelTimes: [
            travelKey("Start", "Stop1"): 15 * minute,
            travelKey("Stop1", "Destination"): 25 * minute
        ])

        let plan = try await RouteEngine.plan(
            for: trip(stops: [stop1], arriveBy: start, mode: .leaveAt),
            provider: provider
        )

        XCTAssertEqual(plan.mode, .leaveAt)
        XCTAssertEqual(plan.leaveAt, start)
        XCTAssertEqual(plan.legs.count, 2)
        XCTAssertEqual(plan.legs[0].departure, start)
        XCTAssertEqual(plan.legs[0].arrival, start.addingTimeInterval(15 * minute))
        XCTAssertEqual(plan.legs[1].departure, start.addingTimeInterval(25 * minute))
        XCTAssertEqual(plan.legs[1].arrival, start.addingTimeInterval(50 * minute))
        XCTAssertEqual(plan.arriveBy, start.addingTimeInterval(50 * minute))

        XCTAssertEqual(provider.recorder.calls, [
            ProviderCall(from: "Start", to: "Stop1", arriveBy: start),
            ProviderCall(from: "Stop1", to: "Destination", arriveBy: start.addingTimeInterval(25 * minute))
        ])
    }
}
