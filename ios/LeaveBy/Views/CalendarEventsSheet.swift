import SwiftUI
import UIKit

/// Upcoming calendar events that have a place. Tapping one fills in the trip: the event's place
/// as the destination, and its start as the time you must arrive by.
struct CalendarEventsSheet: View {

    @ObservedObject var model: TripViewModel
    @ObservedObject var location: LocationService
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private enum Phase {
        case loading
        case ready
        case denied
        case failed(String)
    }

    @State private var phase: Phase = .loading
    @State private var events: [CalendarCandidate] = []
    @State private var busyID: String? = nil
    @State private var pickError: String? = nil

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("From your calendar")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { dismiss() }
                    }
                }
        }
        .task { await load() }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .loading:
            ProgressView("Looking at your calendar")
        case .denied:
            ContentUnavailableView {
                Label("Calendar is off", systemImage: "calendar.badge.exclamationmark")
            } description: {
                Text("Allow calendar access in Settings to plan a trip from an event.")
            } actions: {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
        case .failed(let message):
            ContentUnavailableView("Could not read your calendar", systemImage: "exclamationmark.triangle", description: Text(message))
        case .ready:
            if events.isEmpty {
                ContentUnavailableView(
                    "No trips ahead",
                    systemImage: "calendar",
                    description: Text("Events in the next 7 days that have a place will show up here.")
                )
            } else {
                list
            }
        }
    }

    private var list: some View {
        List {
            if let pickError {
                Section {
                    Text(pickError).font(.subheadline).foregroundStyle(.red)
                }
            }
            Section {
                ForEach(events) { event in
                    Button {
                        Task { await pick(event) }
                    } label: {
                        row(event)
                    }
                    .disabled(busyID != nil)
                    .accessibilityIdentifier("calendarEventRow")
                }
            } footer: {
                Text("The event's start becomes your arrive-by time.")
            }
        }
    }

    private func row(_ event: CalendarCandidate) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(event.title).font(.body).foregroundStyle(.primary)
                Text(event.start.formatted(date: .abbreviated, time: .shortened))
                    .font(.subheadline).foregroundStyle(.secondary)
                Label(event.placeName, systemImage: "mappin.and.ellipse")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if busyID == event.id { ProgressView() }
        }
    }

    private func load() async {
        do {
            events = try await CalendarSource.upcomingEvents()
            phase = .ready
        } catch CalendarSource.Failure.denied {
            phase = .denied
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    private func pick(_ event: CalendarCandidate) async {
        busyID = event.id
        pickError = nil
        defer { busyID = nil }
        do {
            let center = model.start?.coordinate ?? location.current?.coordinate
            let place = try await CalendarSource.place(for: event, near: center)
            model.destination = place
            model.mode = .arriveBy
            model.time = event.start
            if model.start == nil {
                await model.useCurrentLocationAsStart(using: location)
            }
            dismiss()
        } catch {
            pickError = error.localizedDescription
        }
    }
}
