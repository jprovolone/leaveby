import SwiftUI
import MapKit

/// Searches for places through `PlaceSearch` and hands the chosen one back via `onPick`.
///
/// The search field is bound straight to `PlaceSearch.query`, so results update as
/// the user types. People from Contacts are listed first, under their own header.
struct PlaceSearchSheet: View {

    @ObservedObject var search: PlaceSearch

    /// The area results should favour, normally the area of the current trip.
    let region: MKCoordinateRegion

    /// Called with the resolved place once the user picks a suggestion.
    let onPick: (Place) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var isResolving = false
    @State private var errorMessage: String? = nil

    /// People from Contacts, shown above the map completions.
    private var contactSuggestions: [Suggestion] {
        search.suggestions.filter { $0.kind == .contacts }
    }

    /// Map completions, for places and addresses.
    private var placeSuggestions: [Suggestion] {
        search.suggestions.filter { $0.kind == .places }
    }

    var body: some View {
        NavigationStack {
            List {
                if let message = errorMessage {
                    Section {
                        Label(message, systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                if !contactSuggestions.isEmpty {
                    Section("Contacts") {
                        ForEach(contactSuggestions) { suggestion in
                            suggestionRow(suggestion)
                        }
                    }
                }

                if !placeSuggestions.isEmpty {
                    Section {
                        ForEach(placeSuggestions) { suggestion in
                            suggestionRow(suggestion)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .overlay {
                if search.suggestions.isEmpty && !isResolving {
                    Text(emptyMessage)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }
            }
            .overlay {
                if isResolving {
                    ProgressView()
                }
            }
            .navigationTitle("Add a place")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: $search.query,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Address, place or person"
            )
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
        }
        .onAppear {
            search.setRegion(region)
        }
        .task { [search = self.search] in
            // Ask for Contacts access once, on first use. A "no" simply means no
            // contact rows: the field keeps working as a plain map search.
            await search.requestContactAccessIfNeeded()
        }
    }

    private var emptyMessage: String {
        search.query.isEmpty ? "Search for a place to use it in this trip." : "No matches."
    }

    /// One row of the suggestion list. Contact rows carry a person icon.
    private func suggestionRow(_ suggestion: Suggestion) -> some View {
        Button {
            resolve(suggestion)
        } label: {
            HStack(spacing: 12) {
                if suggestion.kind == .contacts {
                    Image(systemName: "person.crop.circle")
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(suggestion.title)
                        .foregroundStyle(.primary)

                    if !suggestion.subtitle.isEmpty {
                        Text(suggestion.subtitle)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func resolve(_ suggestion: Suggestion) {
        guard !isResolving else { return }
        isResolving = true
        errorMessage = nil

        Task {
            do {
                let place = try await search.resolve(suggestion)
                isResolving = false
                onPick(place)
                dismiss()
            } catch {
                isResolving = false
                errorMessage = error.localizedDescription
            }
        }
    }
}
