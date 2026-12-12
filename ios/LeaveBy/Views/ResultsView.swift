import SwiftUI

/// The timeline of the plan: a vertical rail with a dot for each place, the time you
/// are there, and the drive in between. Rows sit inside a `List` section, so the whole
/// sheet stays one scroll view.
struct ResultsView: View {

    let plan: Plan

    var body: some View {
        ForEach(rows) { row in
            TimelineRow(row: row)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
        }
    }

    // MARK: Rows

    private var rows: [Row] {
        var result: [Row] = []
        let lastIndex = plan.legs.count - 1

        for (index, leg) in plan.legs.enumerated() {
            if index == 0 {
                result.append(Row(
                    id: "start-\(leg.id)",
                    kind: .place(tint: Brand.blue, symbol: "location.circle.fill"),
                    time: leg.departure,
                    title: leg.from.name,
                    detail: plan.mode == .leaveAt ? "Leave" : "Leave here"
                ))
            }

            result.append(Row(
                id: "drive-\(leg.id)",
                kind: .drive,
                time: nil,
                title: "\(TripFormat.minutes(leg.travelTime)) min drive",
                detail: nil,
                traffic: TrafficNote(leg: leg)
            ))

            if index == lastIndex {
                result.append(Row(
                    id: "end-\(leg.id)",
                    kind: .place(tint: Brand.red, symbol: "flag.checkered.circle.fill"),
                    time: leg.arrival,
                    title: leg.to.name,
                    detail: "Arrive"
                ))
            } else {
                let leaves = leg.arrival.addingTimeInterval(leg.dwellAtDestination)
                result.append(Row(
                    id: "stop-\(leg.id)",
                    kind: .place(tint: Brand.sunrise, symbol: "\(index + 1).circle.fill"),
                    time: leg.arrival,
                    title: leg.to.name,
                    detail: "\(TripFormat.minutes(leg.dwellAtDestination)) min here, leave \(TripFormat.clockTime(leaves))"
                ))
            }
        }
        return result
    }

    struct Row: Identifiable {
        enum Kind {
            case place(tint: Color, symbol: String)
            case drive
        }

        let id: String
        let kind: Kind
        let time: Date?
        let title: String
        let detail: String?
        var traffic: TrafficNote? = nil
    }

    /// What traffic adds to one drive, ready to show.
    struct TrafficNote {
        let text: String
        let color: Color

        init?(leg: Leg) {
            let level = leg.trafficLevel
            if level == .unknown { return nil }
            let minutes = TripFormat.minutes(leg.trafficDelay)
            text = leg.trafficDelay >= 60 ? "+\(minutes) min traffic" : "No traffic delay"
            color = Brand.labelColor(for: level)
        }
    }
}

/// One line of the timeline: time on the left, the rail in the middle, text on the right.
private struct TimelineRow: View {

    let row: ResultsView.Row

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(row.time.map { TripFormat.clockTime($0) } ?? "")
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 64, alignment: .trailing)
                .padding(.top, 3)

            rail

            VStack(alignment: .leading, spacing: 2) {
                switch row.kind {
                case .place:
                    Text(row.title)
                        .font(.body.weight(.semibold))
                    if let detail = row.detail {
                        Text(detail)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                case .drive:
                    HStack(spacing: 8) {
                        Label(row.title, systemImage: "car.fill")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        if let traffic = row.traffic {
                            Pill(text: traffic.text, color: traffic.color)
                        }
                    }
                    .padding(.vertical, 10)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, isPlace ? 8 : 0)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var isPlace: Bool {
        if case .place = row.kind { return true }
        return false
    }

    /// The vertical line, with a symbol on top of it for places.
    private var rail: some View {
        ZStack(alignment: .top) {
            Rectangle()
                .fill(Brand.timelineColor.opacity(0.35))
                .frame(width: 3)
                .frame(maxHeight: .infinity)

            if case .place(let tint, let symbol) = row.kind {
                Image(systemName: symbol)
                    .font(.title3)
                    .foregroundStyle(tint)
                    .background(Circle().fill(Color(.systemBackground)).padding(1))
            }
        }
        .frame(width: 24)
    }
}
