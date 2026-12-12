import SwiftUI
import MapKit

/// Searches for places through `PlaceSearch` and hands the chosen one back via `onPick`.
///
/// The search field is bound straight to `PlaceSearch.query`, so results update as
/// the user types.
struct PlaceSearchSheet: View {

    @ObservedObject var search: PlaceSearch

    /// The area results should favour, normally the area of the current trip.
    let region: MKCoordinateRegion

    /// Called with the resolved place once the user picks a suggestion.
    let onPick: (Place) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var isResolving = false
    @State private var errorMessage: String? = nil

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

                Section {
                    ForEach(search.suggestions) { suggestion in
                        Button {
                            resolve(suggestion)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(suggestion.title)
                                    .foregroundStyle(.primary)

                                if !suggestion.subtitle.isEmpty {
                                    Text(suggestion.subtitle)
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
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
                prompt: "Address or place"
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
    }

    private var emptyMessage: String {
        search.query.isEmpty ? "Search for a place to use it in this trip." : "No matches."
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
