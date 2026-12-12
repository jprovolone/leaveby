import Foundation

/// Turns what a person types into a clock time on a given day.
///
/// Accepts "8:30 AM", "8:30pm", "830", "0830", "17:45", "8a", "8". Without am or pm,
/// a time from 1 to 11 takes the same half of the day as `like`, so typing "5:30"
/// while the trip is set for the evening means 5:30 PM. Hours 13 to 23 and "0830"
/// style input are always read as a 24 hour clock.
enum TimeParser {

    static func parse(
        _ text: String,
        on day: Date,
        like reference: Date,
        calendar: Calendar = .current
    ) -> Date? {
        var input = text.lowercased()
        input.removeAll { $0 == " " || $0 == "." }
        guard !input.isEmpty else { return nil }

        // Peel off an am or pm marker, if any.
        var marker: Marker? = nil
        for (suffix, value) in [("am", Marker.am), ("pm", Marker.pm), ("a", Marker.am), ("p", Marker.pm)] {
            if input.hasSuffix(suffix) {
                marker = value
                input.removeLast(suffix.count)
                break
            }
        }

        guard let (hourText, minuteText) = split(input) else { return nil }
        guard var hour = Int(hourText), let minute = Int(minuteText), (0..<60).contains(minute) else {
            return nil
        }

        if let marker = marker {
            guard (1...12).contains(hour) else { return nil }
            switch marker {
            case .am: hour = hour == 12 ? 0 : hour
            case .pm: hour = hour == 12 ? 12 : hour + 12
            }
        } else {
            guard (0...23).contains(hour) else { return nil }
            // A bare 1 to 11 keeps the half of the day the trip already has.
            let leadingZero = hourText.hasPrefix("0")
            let referenceIsPM = calendar.component(.hour, from: reference) >= 12
            if (1...11).contains(hour), !leadingZero, referenceIsPM {
                hour += 12
            }
        }

        var parts = calendar.dateComponents([.year, .month, .day], from: day)
        parts.hour = hour
        parts.minute = minute
        parts.second = 0
        return calendar.date(from: parts)
    }

    private enum Marker {
        case am
        case pm
    }

    /// "8:30" gives ("8", "30"). "830" gives ("8", "30"). "0830" gives ("08", "30"). "8" gives ("8", "0").
    private static func split(_ input: String) -> (String, String)? {
        if input.contains(":") {
            let pieces = input.split(separator: ":", omittingEmptySubsequences: false)
            guard pieces.count == 2, !pieces[0].isEmpty, pieces[0].count <= 2, pieces[1].count == 2 else { return nil }
            guard pieces.allSatisfy({ $0.allSatisfy { $0.isNumber } }) else { return nil }
            return (String(pieces[0]), String(pieces[1]))
        }

        guard input.allSatisfy({ $0.isNumber }) else { return nil }
        switch input.count {
        case 1, 2: return (input, "0")
        case 3: return (String(input.prefix(1)), String(input.suffix(2)))
        case 4: return (String(input.prefix(2)), String(input.suffix(2)))
        default: return nil
        }
    }
}
