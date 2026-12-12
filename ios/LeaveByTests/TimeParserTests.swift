import XCTest
@testable import LeaveBy

final class TimeParserTests: XCTestCase {

    private let calendar = Calendar(identifier: .gregorian)

    private func date(hour: Int, minute: Int = 0) -> Date {
        var parts = DateComponents()
        parts.year = 2026
        parts.month = 12
        parts.day = 14
        parts.hour = hour
        parts.minute = minute
        return calendar.date(from: parts)!
    }

    /// Parses `text` against a morning trip (9:00 AM) unless told otherwise, and returns hour and minute.
    private func parse(_ text: String, reference: Date? = nil) -> (Int, Int)? {
        let day = date(hour: 0)
        guard let result = TimeParser.parse(text, on: day, like: reference ?? date(hour: 9), calendar: calendar) else {
            return nil
        }
        return (calendar.component(.hour, from: result), calendar.component(.minute, from: result))
    }

    func testClockWithMarker() {
        XCTAssertEqual(parse("8:30 AM")?.0, 8)
        XCTAssertEqual(parse("8:30 AM")?.1, 30)
        XCTAssertEqual(parse("8:30pm")?.0, 20)
        XCTAssertEqual(parse("12:15 am")?.0, 0)
        XCTAssertEqual(parse("12:15 pm")?.0, 12)
    }

    func testShortForms() {
        XCTAssertEqual(parse("8a")?.0, 8)
        XCTAssertEqual(parse("8p")?.0, 20)
        XCTAssertEqual(parse("830am")?.1, 30)
        XCTAssertEqual(parse("830am")?.0, 8)
    }

    func testTwentyFourHour() {
        XCTAssertEqual(parse("0830")?.0, 8)
        XCTAssertEqual(parse("1745")?.0, 17)
        XCTAssertEqual(parse("1745")?.1, 45)
        XCTAssertEqual(parse("17:45")?.0, 17)
    }

    func testBareTimeFollowsTheReference() {
        XCTAssertEqual(parse("5:30", reference: date(hour: 9))?.0, 5)
        XCTAssertEqual(parse("5:30", reference: date(hour: 15))?.0, 17)
    }

    func testRejectsNonsense() {
        XCTAssertNil(parse(""))
        XCTAssertNil(parse("banana"))
        XCTAssertNil(parse("25:00"))
        XCTAssertNil(parse("8:75"))
        XCTAssertNil(parse("13pm"))
    }

    func testKeepsTheDay() {
        let day = date(hour: 0)
        let result = TimeParser.parse("8:30 AM", on: day, like: date(hour: 9), calendar: calendar)!
        XCTAssertEqual(calendar.component(.day, from: result), 14)
    }
}
