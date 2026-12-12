import XCTest
@testable import LeaveBy

final class SiriIntentTests: XCTestCase {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Chicago")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    private func place(_ name: String) -> Place {
        Place(name: name, address: "", latitude: 36, longitude: -86)
    }

    func testArrivalTimeAlreadyPassedMeansTomorrow() {
        let now = date(12, 14)
        XCTAssertEqual(TripIntentSupport.arrivalDate(date(12, 9), now: now, calendar: calendar), date(13, 9))
    }

    func testArrivalTimeLaterTodayStaysToday() {
        let now = date(12, 8)
        XCTAssertEqual(TripIntentSupport.arrivalDate(date(12, 9), now: now, calendar: calendar), date(12, 9))
    }

    private func plan(legs: Int, leave: Date, arrive: Date) -> (Trip, Plan) {
        let stops = (1..<max(legs, 1)).map { Stop(place: place("Stop \($0)"), minutes: 10) }
        let trip = Trip(start: place("Home"), stops: stops, destination: place("Office"), mode: .arriveBy, time: arrive)
        let drives = (0..<legs).map { _ in
            Leg(from: place("A"), to: place("B"), travelTime: 1_200, departure: leave, arrival: arrive, dwellAtDestination: 0)
        }
        return (trip, Plan(leaveAt: leave, arriveBy: arrive, legs: drives, mode: .arriveBy))
    }

    func testAnswerNamesLeaveTimeDestinationAndDriveLength() {
        let (trip, plan) = plan(legs: 1, leave: date(12, 8, 10), arrive: date(12, 9))
        let text = TripIntentSupport.answer(trip: trip, plan: plan, now: date(12, 7), calendar: calendar)
        XCTAssertTrue(text.contains("Office"))
        XCTAssertTrue(text.contains("20 minutes"))
        XCTAssertFalse(text.contains("stop"))
    }

    func testAnswerListsEveryStop() {
        let (trip, plan) = plan(legs: 3, leave: date(12, 8), arrive: date(12, 10))
        let text = TripIntentSupport.answer(trip: trip, plan: plan, now: date(12, 7), calendar: calendar)
        XCTAssertTrue(text.contains("Stop 1 and Stop 2"))
    }

    func testAnswerSaysWhenTheLeaveTimeHasPassed() {
        let (trip, plan) = plan(legs: 1, leave: date(12, 8), arrive: date(12, 9))
        let text = TripIntentSupport.answer(trip: trip, plan: plan, now: date(12, 8, 30), calendar: calendar)
        XCTAssertTrue(text.contains("has passed"))
    }

    func testAnswerSaysTomorrowWhenLeavingTomorrow() {
        let (trip, plan) = plan(legs: 1, leave: date(13, 8), arrive: date(13, 9))
        let text = TripIntentSupport.answer(trip: trip, plan: plan, now: date(12, 20), calendar: calendar)
        XCTAssertTrue(text.contains("tomorrow at"))
    }
}
