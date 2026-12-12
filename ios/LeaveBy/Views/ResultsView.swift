import SwiftUI

/// The timeline of the current plan: when to leave, how long each drive takes, and
/// the time spent at each stop before the next leg.
///
/// The rows are meant to sit inside a `List` section, so the whole sheet stays one
/// single scroll view.
struct ResultsView: View {

    let plan: Plan

    var body: some View {
        ForEach(plan.legs) { leg in
            LegTimelineRow(leg: leg)
        }
    }
}

/// One drive in the timeline.
private struct LegTimelineRow: View {

    let leg: Leg

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(systemName: "car.fill")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Text("Leave \(leg.from.name) at \(TripFormat.clockTime(leg.departure))")
            }
            .font(.subheadline.weight(.semibold))

            Text("\(TripFormat.minutes(leg.travelTime)) min drive to \(leg.to.name), arriving \(TripFormat.clockTime(leg.arrival))")
                .font(.footnote)
                .foregroundStyle(.secondary)

            if leg.dwellAtDestination > 0 {
                Text("\(TripFormat.minutes(leg.dwellAtDestination)) min at \(leg.to.name)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}
