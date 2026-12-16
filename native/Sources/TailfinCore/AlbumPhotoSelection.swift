import Foundation

/// The original detail viewer wraps Previous/Next across the album.
public enum AlbumPhotoSelection {
    public static func step(index: Int, count: Int, direction: Int) -> Int? {
        guard count > 1, (0..<count).contains(index), direction == -1 || direction == 1 else { return nil }
        if direction < 0 { return index == 0 ? count-1 : index-1 }
        return index == count-1 ? 0 : index+1
    }
}


/// Stable saved-photo identity across the gallery, single-photo viewer and composer.
/// File actions remain owned by FlightAlbum, not by this navigation state.
public struct AlbumGallerySelection: Sendable {
    public enum Route: Equatable, Sendable { case grid, photo(UUID), collage }
    public private(set) var route: Route = .grid
    public private(set) var ids: [UUID]

    public init(_ ids: [UUID]) { self.ids = ids }

    /// Album listings are newest-first; the original's initial four are laid out oldest-first.
    public var initialCollage: [UUID] { ids.count >= 4 ? Array(ids.prefix(4).reversed()) : [] }

    public mutating func openPhoto(_ id: UUID) {
        guard ids.contains(id) else { return }
        route = .photo(id)
    }

    public mutating func openCollage() {
        guard !initialCollage.isEmpty else { return }
        route = .collage
    }

    public mutating func back() { route = .grid }

    public mutating func step(_ direction: Int) {
        guard case .photo(let id) = route, let current = ids.firstIndex(of: id),
              let next = AlbumPhotoSelection.step(index: current, count: ids.count, direction: direction)
        else { return }
        openPhoto(ids[next])
    }

    /// Call only after the storage operation succeeds.
    public mutating func didRemove(_ id: UUID) {
        guard ids.contains(id) else { return }
        ids.removeAll { $0 == id }
        if route == .photo(id) || (route == .collage && initialCollage.isEmpty) { back() }
    }

    public static func collageAllows8K(_ sizes: [SIMD2<Int>]) -> Bool {
        sizes.count == 4 && sizes.allSatisfy { $0.x >= 3840 && $0.y >= 2160 }
    }
}
