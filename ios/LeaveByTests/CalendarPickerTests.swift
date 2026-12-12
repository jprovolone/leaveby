import XCTest
@testable import LeaveBy

final class CalendarPickerTests: XCTestCase {

    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func event(
        _ title: String,
        in minutes: Double,
        location: String = "Office\n2950 Kraft Dr, Nashville, TN",
        allDay: Bool = false
    ) -> CalendarCandidate {
        CalendarCandidate(
            id: title,
            title: title,
            start: now.addingTimeInterval(minutes * 60),
            end: now.addingTimeInterval((minutes + 30) * 60),
            isAllDay: allDay,
            location: location
        )
    }

    func testPicksTheSoonestEventWithAPlace() {
        let events = [event("Later", in: 300), event("Soon", in: 60), event("Middle", in: 120)]
        XCTAssertEqual(CalendarPicker.next(events, now: now)?.title, "Soon")
    }

    func testSkipsEventsWithNoLocation() {
        let events = [event("Call", in: 30, location: ""), event("Lunch", in: 90)]
        XCTAssertEqual(CalendarPicker.next(events, now: now)?.title, "Lunch")
    }

    func testSkipsVideoCallLinks() {
        let events = [
            event("Standup", in: 10, location: "https://zoom.us/j/123"),
            event("Sync", in: 20, location: "Microsoft Teams Meeting"),
            event("Dentist", in: 200, location: "Dental Care, 12 Main St")
        ]
        XCTAssertEqual(CalendarPicker.upcoming(events, now: now).map(\.title), ["Dentist"])
    }

    func testSkipsAllDayAndAlreadyStartedEvents() {
        let events = [event("Holiday", in: 60, allDay: true), event("Started", in: -15), event("Ahead", in: 45)]
        XCTAssertEqual(CalendarPicker.upcoming(events, now: now).map(\.title), ["Ahead"])
    }

    func testNoEventsMeansNil() {
        XCTAssertNil(CalendarPicker.next([], now: now))
    }

    func testPlaceNameIsTheFirstLineAndSearchTextJoinsTheLines() {
        let item = event("Meeting", in: 60, location: "Salas O'Brien\n2950 Kraft Dr\nNashville, TN")
        XCTAssertEqual(item.placeName, "Salas O'Brien")
        XCTAssertEqual(item.searchText, "Salas O'Brien, 2950 Kraft Dr, Nashville, TN")
    }
}
