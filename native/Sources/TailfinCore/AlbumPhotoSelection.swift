/// The original detail viewer wraps Previous/Next across the album.
public enum AlbumPhotoSelection {
    public static func step(index: Int, count: Int, direction: Int) -> Int? {
        guard count > 1, (0..<count).contains(index), direction == -1 || direction == 1 else { return nil }
        if direction < 0 { return index == 0 ? count-1 : index-1 }
        return index == count-1 ? 0 : index+1
    }
}
