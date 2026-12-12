import SwiftUI

/// The timeline of the plan: a vertical rail with a dot for each place, the time you
/// are there, and the drive in between. Rows sit inside a `List` section, so the whole
/// sheet stays one scroll view.
struct ResultsView: View {

    let plan: Plan
    /// Called with the leg and the index of the route the user tapped.
    var onChoose: (Leg, Int) -> Void = { _, _ in }

    var body: some View {
        ForEach(rows) { row in
            TimelineRow(row: row, onChoose: onChoose)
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
                traffic: TrafficNote(leg: leg),
                leg: leg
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
        var leg: Leg? = nil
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
    let onChoose: (Leg, Int) -> Void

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
                    .padding(.top, 10)
                    .padding(.bottom, row.leg.map { $0.options.count > 1 } == true ? 6 : 10)

                    if let leg = row.leg, leg.options.count > 1 {
                        RoutePicker(leg: leg, onChoose: onChoose)
                            .padding(.bottom, 10)
                    }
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
                .fill(Color.secondary.opacity(0.35))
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

/// The routes offered for one drive, like the route cards in Apple Maps. Tap one to use it.
private struct RoutePicker: View {

    let leg: Leg
    let onChoose: (Leg, Int) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(leg.options.indices, id: \.self) { index in
                Button {
                    onChoose(leg, index)
                } label: {
                    row(for: index)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("routeOption\(index)")

                if index < leg.options.count - 1 {
                    Divider().padding(.leading, 36)
                }
            }
        }
        .background(RoundedRectangle(cornerRadius: 12).fill(Brand.card))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.secondary.opacity(0.2), lineWidth: 1))
    }

    private func row(for index: Int) -> some View {
        let option = leg.options[index]
        let selected = index == leg.choice
        let extra = TripFormat.minutes(option.travelTime - leg.options[0].travelTime)

        return HStack(spacing: 10) {
            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(selected ? Brand.blue : Color.secondary)

            VStack(alignment: .leading, spacing: 1) {
                Text(title(for: option, index: index))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(detail(for: option, index: index))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            Text("\(TripFormat.minutes(option.travelTime)) min")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.primary)

            if extra > 0 {
                Text("+\(extra)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }

    private func title(for option: RouteInfo, index: Int) -> String {
        option.name.isEmpty ? "Route \(index + 1)" : "via \(option.name)"
    }

    private func detail(for option: RouteInfo, index: Int) -> String {
        var parts: [String] = [index == 0 ? "Fastest" : "Alternate"]
        if option.distance > 0 {
            let distance = Measurement(value: option.distance, unit: UnitLength.meters)
            parts.append(distance.formatted(.measurement(width: .abbreviated, usage: .road)))
        }
        return parts.joined(separator: ", ")
    }
}
