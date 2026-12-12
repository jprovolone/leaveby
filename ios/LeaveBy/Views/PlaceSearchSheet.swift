import CoreLocation
import EventKit
import MapKit
import SwiftUI

/// Searches for places through `PlaceSearch` and hands the chosen one back via `onPick`.
///
/// With nothing typed it shows suggestions, Places and Recents, like Apple Maps. Once the user
/// types, results update as they go, with people from Contacts listed first.
struct PlaceSearchSheet: View {

    @ObservedObject var search: PlaceSearch

    /// The area results should favour, normally the area of the current trip.
    let region: MKCoordinateRegion

    /// Where the user is, for the distance under each saved place. Optional.
    var origin: CLLocationCoordinate2D? = nil

    /// Called with the resolved place once the user picks a suggestion.
    let onPick: (Place) -> Void

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var library = PlaceLibrary.shared
    @State private var isResolving = false
    @State private var errorMessage: String? = nil
    @State private var events: [CalendarCandidate] = []
    /// When set, the next pick is saved as Home or Work instead of being used for the trip.
    @State private var settingKind: PlaceKind? = nil

    private var contactSuggestions: [Suggestion] {
        search.suggestions.filter { $0.kind == .contacts }
    }

    private var placeSuggestions: [Suggestion] {
        search.suggestions.filter { $0.kind == .places }
    }

    private var title: String {
        switch settingKind {
        case .home: return "Set Home"
        case .work: return "Set Work"
        default: return "Add a place"
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if search.query.isEmpty {
                    VStack(spacing: 0) {
                        if let kind = settingKind {
                            Text("Search for your \(kind == .home ? "home" : "work") address.")
                                .font(.subheadline).foregroundStyle(.secondary)
                                .padding(.horizontal, 20).padding(.top, 8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        if let message = errorMessage {
                            Label(message, systemImage: "exclamationmark.triangle")
                                .font(.footnote).foregroundStyle(.secondary)
                                .padding(.horizontal, 20).padding(.top, 8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        PlacesHome(
                            library: library,
                            events: events,
                            origin: origin,
                            onPick: { choose($0) },
                            onSet: { settingKind = $0 },
                            onPickEvent: { pickEvent($0) }
                        )
                    }
                } else {
                    results
                }
            }
            .overlay {
                if isResolving { ProgressView() }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: $search.query,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Address, place or person"
            )
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .onAppear {
            search.setRegion(region)
        }
        .task { [search = self.search] in
            // Ask for Contacts access once, on first use. A "no" simply means no contact rows.
            await search.requestContactAccessIfNeeded()
        }
        .task {
            // Only suggest events when Calendar access was already given. Opening this sheet never asks.
            guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return }
            if let upcoming = try? await CalendarSource.upcomingEvents() {
                events = Array(upcoming.prefix(2))
            }
        }
    }

    // MARK: Results

    private var results: some View {
        List {
            if let message = errorMessage {
                Section {
                    Label(message, systemImage: "exclamationmark.triangle")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            if !contactSuggestions.isEmpty {
                Section("Contacts") {
                    ForEach(contactSuggestions) { suggestionRow($0) }
                }
            }
            if !placeSuggestions.isEmpty {
                Section {
                    ForEach(placeSuggestions) { suggestionRow($0) }
                }
            }
        }
        .listStyle(.insetGrouped)
        .overlay {
            if search.suggestions.isEmpty && !isResolving {
                Text("No matches.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private func suggestionRow(_ suggestion: Suggestion) -> some View {
        Button {
            resolve(suggestion, thenSave: false)
        } label: {
            HStack(spacing: 12) {
                RoundIcon(
                    symbol: suggestion.kind == .contacts ? "person.fill" : "mappin",
                    tint: suggestion.kind == .contacts ? Color(.systemGray) : PlaceKind.pin.tint,
                    size: 36
                )
                VStack(alignment: .leading, spacing: 2) {
                    Text(suggestion.title).foregroundStyle(.primary)
                    if !suggestion.subtitle.isEmpty {
                        Text(suggestion.subtitle).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            if settingKind == nil {
                Button("Add to Places", systemImage: "star") {
                    resolve(suggestion, thenSave: true)
                }
            }
        }
    }

    // MARK: Choosing

    private func choose(_ place: Place) {
        if let kind = settingKind {
            library.set(kind, to: place)
            settingKind = nil
            search.query = ""
            return
        }
        library.recordRecent(place)
        onPick(place)
        dismiss()
    }

    private func pickEvent(_ event: CalendarCandidate) {
        guard !isResolving else { return }
        isResolving = true
        errorMessage = nil
        Task {
            do {
                let place = try await CalendarSource.place(for: event, near: origin)
                isResolving = false
                choose(place)
            } catch {
                isResolving = false
                errorMessage = error.localizedDescription
            }
        }
    }

    /// Resolves a suggestion. With `thenSave` it only adds the place to Places and stays on screen.
    private func resolve(_ suggestion: Suggestion, thenSave: Bool) {
        guard !isResolving else { return }
        isResolving = true
        errorMessage = nil

        Task {
            do {
                let place = try await search.resolve(suggestion)
                isResolving = false
                if thenSave {
                    library.addFavorite(place)
                } else {
                    choose(place)
                }
            } catch {
                isResolving = false
                errorMessage = error.localizedDescription
            }
        }
    }
}
