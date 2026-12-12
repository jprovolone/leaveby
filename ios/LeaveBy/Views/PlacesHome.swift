import CoreLocation
import MapKit
import SwiftUI

extension PlaceKind {
    /// Solid colours in the style of Apple Maps.
    var tint: Color {
        switch self {
        case .home: return Color(red: 0.20, green: 0.68, blue: 0.86)
        case .work: return Color(red: 0.60, green: 0.45, blue: 0.34)
        case .pin: return Color(red: 0.90, green: 0.30, blue: 0.43)
        }
    }
}

/// A round coloured icon, like the ones in Apple Maps.
struct RoundIcon: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            Circle().fill(tint)
            Image(systemName: symbol)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
    }
}

/// What the place picker shows before anything is typed: suggestions, saved Places and Recents,
/// laid out like Apple Maps.
struct PlacesHome: View {

    @ObservedObject var library: PlaceLibrary
    let events: [CalendarCandidate]
    let origin: CLLocationCoordinate2D?
    let onPick: (Place) -> Void
    /// Asks the sheet to search for a place to save as Home or Work.
    let onSet: (PlaceKind) -> Void
    let onPickEvent: (CalendarCandidate) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if !events.isEmpty { suggestions }
                placesSection
                if !library.recents.isEmpty { recentsSection }
            }
            .padding(.vertical, 12)
        }
        .background(Color(.systemGroupedBackground))
    }

    // MARK: Suggestions

    private var suggestions: some View {
        VStack(alignment: .leading, spacing: 10) {
            header("Suggestions")
            card {
                ForEach(Array(events.enumerated()), id: \.element.id) { index, event in
                    if index > 0 { Divider().padding(.leading, 72) }
                    Button { onPickEvent(event) } label: {
                        HStack(spacing: 14) {
                            RoundIcon(symbol: "calendar", tint: .red)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(event.title).font(.headline).foregroundStyle(.primary).lineLimit(1)
                                Text("\(event.start.formatted(date: .abbreviated, time: .shortened)) · \(event.placeName)")
                                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: Places

    private var placesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            header("Places")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 16) {
                    if let home = library.home {
                        tile(SavedPlace(kind: .home, place: home))
                    } else {
                        emptyTile(.home)
                    }
                    if let work = library.work {
                        tile(SavedPlace(kind: .work, place: work))
                    } else {
                        emptyTile(.work)
                    }
                    ForEach(library.favorites) { saved in tile(saved) }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    /// Home or Work that is not set yet: a dashed circle that opens the search.
    private func emptyTile(_ kind: PlaceKind) -> some View {
        Button { onSet(kind) } label: {
            VStack(spacing: 4) {
                ZStack {
                    Circle().strokeBorder(kind.tint, style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                    Image(systemName: kind.symbol)
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(kind.tint)
                }
                .frame(width: 72, height: 72)
                Text(kind == .home ? "Set Home" : "Set Work")
                    .font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                    .lineLimit(1).frame(width: 80)
                Text(" ").font(.subheadline)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(kind == .home ? "setHomeTile" : "setWorkTile")
    }

    private func tile(_ saved: SavedPlace) -> some View {
        Button { onPick(saved.place) } label: {
            VStack(spacing: 4) {
                RoundIcon(symbol: saved.kind.symbol, tint: saved.kind.tint, size: 72)
                Text(saved.title)
                    .font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                    .lineLimit(1).frame(width: 80)
                Text(distance(to: saved.place) ?? " ")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            if saved.kind == .pin {
                Button("Remove from Places", systemImage: "trash", role: .destructive) {
                    library.removeFavorite(saved.id)
                }
            } else {
                Button("Change \(saved.title)", systemImage: "pencil") { onSet(saved.kind) }
                Button("Remove \(saved.title)", systemImage: "trash", role: .destructive) {
                    library.set(saved.kind, to: nil)
                }
            }
        }
        .accessibilityIdentifier("placeTile")
    }

    // MARK: Recents

    private var recentsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            header("Recents")
            card {
                ForEach(Array(library.recents.prefix(6).enumerated()), id: \.element.id) { index, place in
                    if index > 0 { Divider().padding(.leading, 72) }
                    HStack(spacing: 0) {
                        Button { onPick(place) } label: {
                            HStack(spacing: 14) {
                                RoundIcon(symbol: "arrow.turn.up.right", tint: Color(.systemGray))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(place.name).font(.headline).foregroundStyle(.primary).lineLimit(1)
                                    if !place.address.isEmpty {
                                        Text(place.address).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.leading, 16).padding(.vertical, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Menu {
                            if !library.isSaved(place) {
                                Button("Add to Places", systemImage: "star") { library.addFavorite(place) }
                            }
                            Button("Remove from Recents", systemImage: "trash", role: .destructive) {
                                library.removeRecent(place)
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.body.weight(.semibold)).foregroundStyle(.secondary)
                                .frame(width: 48, height: 48)
                        }
                    }
                    .accessibilityIdentifier("recentRow")
                }
            }
        }
    }

    // MARK: Pieces

    private func header(_ title: String) -> some View {
        Text(title).font(.title2.bold()).padding(.horizontal, 20)
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color(.secondarySystemGroupedBackground)))
            .padding(.horizontal, 16)
    }

    private func distance(to place: Place) -> String? {
        guard let origin else { return nil }
        let meters = CLLocation(latitude: origin.latitude, longitude: origin.longitude)
            .distance(from: CLLocation(latitude: place.latitude, longitude: place.longitude))
        let formatter = MKDistanceFormatter()
        formatter.unitStyle = .abbreviated
        return formatter.string(fromDistance: meters)
    }
}
