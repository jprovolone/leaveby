import SwiftUI

/// The list of saved routes. Tap one to use it, swipe to delete.
struct SavedRoutesSheet: View {

    @ObservedObject var store: SavedRouteStore
    let onPick: (SavedRoute) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.routes) { route in
                    Button {
                        onPick(route)
                        dismiss()
                    } label: {
                        HStack(spacing: 14) {
                            RoundIcon(symbol: "point.topleft.down.to.point.bottomright.curvepath.fill",
                                      tint: Brand.blue, size: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(route.name).font(.headline).foregroundStyle(.primary)
                                Text(route.summary).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("savedRouteRow")
                }
                .onDelete { store.delete(at: $0) }
            }
            .listStyle(.insetGrouped)
            .overlay {
                if store.routes.isEmpty {
                    Text("No saved routes yet.\nSet up a trip and tap Save this route.")
                        .font(.callout).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }
            }
            .navigationTitle("Saved routes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}
