#if os(macOS)
import AppKit
import ImageIO
import TailfinCore

/// Preview only. Local imagery is never interpreted as admitted flight terrain.
@MainActor final class AtlasPreviewView: NSView {
    private var pictures: [(CGImage, AtlasPreviewTiles.Tile)] = []
    private let directory: URL?

    init(directory: String?) {
        self.directory = directory.flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: $0, isDirectory: true).standardizedFileURL : nil }
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityLabel("Local Atlas imagery preview")
    }
    required init?(coder: NSCoder) { return nil }

    func select(_ place: LocalAtlas.Destination?) {
        defer { isHidden = directory == nil; needsDisplay = true }
        pictures = []
        guard let directory, let place else { return }
        let plan = AtlasPreviewTiles.plan(lat: place.lat, lon: place.lon, altitude: place.recommendedAltM,
                                          heritage: place.category == "heritage")
        guard plan.count == 4 else { return }
        var next: [(CGImage, AtlasPreviewTiles.Tile)] = []
        for tile in plan {
            let file = directory.appendingPathComponent(tile.relativePath)
            guard file.resolvingSymlinksInPath().path == file.path,
                  let v = try? file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  v.isRegularFile == true, (1...1_048_576).contains(v.fileSize ?? 0),
                  let data = try? Data(contentsOf: file), data.count <= 1_048_576,
                  let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let kind = CGImageSourceGetType(source), kind as String == "public.png",
                  CGImageSourceGetCount(source) == 1,
                  let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any],
                  info[kCGImagePropertyPixelWidth as String] as? Int == 256,
                  info[kCGImagePropertyPixelHeight as String] as? Int == 256,
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return }
            next.append((image, tile))
        }
        pictures = next
    }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill(); bounds.fill()
        guard pictures.count == 4, let ctx = NSGraphicsContext.current?.cgContext else {
            ("Local imagery unavailable" as NSString).draw(at: NSPoint(x:12,y:12), withAttributes: [
                .font:NSFont.systemFont(ofSize:12), .foregroundColor:NSColor.secondaryLabelColor])
            return
        }
        ctx.saveGState(); defer { ctx.restoreGState() }; ctx.clip(to: bounds)
        let size = bounds.width / 2
        for (image, tile) in pictures {
            ctx.draw(image, in: CGRect(x: bounds.midX + tile.left * size,
                                      y: bounds.midY - (tile.top + 1) * size, width: size, height: size))
        }
    }
}
#endif
