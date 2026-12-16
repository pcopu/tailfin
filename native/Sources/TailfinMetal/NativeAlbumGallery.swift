#if os(macOS)
import AppKit
import TailfinCore

/// Local contact sheet. Only visible thumbnails are decoded as AppKit creates or reuses cells.
@MainActor final class NativeAlbumGallery: NSObject, NSCollectionViewDataSource {
    enum Action { case photo(UUID), collage, capture, close }
    private static let cellID = NSUserInterfaceItemIdentifier("TailfinAlbumTile")
    private let album: FlightAlbum
    private let photos: [FlightAlbum.Photo]
    private let locale: String
    private var chosen: Action = .close

    init(album: FlightAlbum, photos: [FlightAlbum.Photo], locale: String) {
        self.album = album
        self.photos = photos
        self.locale = locale
        super.init()
    }

    private func t(_ key: String) -> String { FlightLanguage.text(key, locale: locale) }

    func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int {
        photos.count
    }

    func collectionView(_ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath) -> NSCollectionViewItem {
        let item = collectionView.makeItem(withIdentifier: Self.cellID, for: indexPath)
        guard let tile = item as? NativeAlbumTile, photos.indices.contains(indexPath.item) else { return item }
        let photo = photos[indexPath.item]
        let image = (try? album.image(photo.id, thumbnail: true)).flatMap { NSImage(data: $0) }
        tile.display(image: image, title: Self.location(photo) ?? t("album.title"), date: Self.date(photo, locale: locale)) { [weak self] in
            self?.choose(photo.id)
        }
        return tile
    }

    static func date(_ photo: FlightAlbum.Photo, locale: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: locale)
        formatter.setLocalizedDateFormatFromTemplate("MMMdjm")
        return formatter.string(from: Date(timeIntervalSince1970: photo.captured / 1000))
    }

    static func location(_ photo: FlightAlbum.Photo) -> String? {
        guard let lat = photo.frame.lat, let lon = photo.frame.lon,
              let coordinate = AtlasCoordinate.from(latitude: lat, longitude: lon),
              !coordinate.polarClamped else { return nil }
        return coordinate.formatted
    }

    private func choose(_ id: UUID) {
        chosen = .photo(id)
        NSApp.stopModal()
    }

    func run(canCompose: Bool) -> Action {
        let alert = NSAlert()
        alert.messageText = t(photos.isEmpty ? "album.empty" : "album.title")
        alert.informativeText = t(photos.isEmpty ? "album.help" : "album.local")
        let cancel = alert.addButton(withTitle: t("album.cancel"))
        cancel.keyEquivalent = "\u{1b}"
        if photos.isEmpty {
            alert.addButton(withTitle: t("album.take")).keyEquivalent = "\r"
            return alert.runModal() == .alertSecondButtonReturn ? .capture : .close
        }
        alert.addButton(withTitle: t("album.take"))
        if canCompose { alert.addButton(withTitle: t("collage.make")) }

        let layout = NSCollectionViewFlowLayout()
        layout.itemSize = NSSize(width: 168, height: 142)
        layout.minimumInteritemSpacing = 8
        layout.minimumLineSpacing = 8
        layout.sectionInset = NSEdgeInsets(top: 6, left: 8, bottom: 6, right: 8)

        let grid = NativeAlbumGrid(frame: NSRect(x: 0, y: 0, width: 550, height: 315))
        grid.collectionViewLayout = layout
        grid.autoresizingMask = [.width]
        grid.dataSource = self
        grid.isSelectable = true
        grid.allowsMultipleSelection = false
        grid.backgroundColors = [.clear]
        grid.setAccessibilityLabel(t("album.title"))
        grid.register(NativeAlbumTile.self, forItemWithIdentifier: Self.cellID)
        grid.openItem = { [weak self] index in
            guard let self, self.photos.indices.contains(index) else { return }
            self.choose(self.photos[index].id)
        }

        let scroll = NSScrollView(frame: grid.frame)
        scroll.documentView = grid
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .bezelBorder
        alert.accessoryView = scroll
        grid.reloadData()
        grid.selectionIndexPaths = [IndexPath(item: 0, section: 0)]
        alert.window.initialFirstResponder = grid

        let result = alert.runModal()
        if result == .alertSecondButtonReturn { return .capture }
        if result == .alertThirdButtonReturn && canCompose { return .collage }
        return chosen
    }
}

@MainActor private final class NativeAlbumGrid: NSCollectionView {
    var openItem: ((Int) -> Void)?

    override func keyDown(with event: NSEvent) {
        if [36, 49, 76].contains(event.keyCode), let index = selectionIndexPaths.first {
            openItem?(index.item)
            return
        }
        super.keyDown(with: event)
    }
}

@MainActor private final class NativeAlbumTile: NSCollectionViewItem {
    private let preview = NSImageView()
    private let button = NSButton(title: "", target: nil, action: nil)
    private let location = NSTextField(labelWithString: "")
    private let stamp = NSTextField(labelWithString: "")
    private var openPhoto: (() -> Void)?

    override func loadView() {
        let container = NSView()
        let stack = NSStackView(views: [preview, location, stamp])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 2
        stack.edgeInsets = NSEdgeInsets(top: 3, left: 4, bottom: 3, right: 4)
        preview.imageScaling = .scaleProportionallyUpOrDown
        preview.setAccessibilityElement(false)
        location.setAccessibilityElement(false)
        stamp.setAccessibilityElement(false)
        location.font = .boldSystemFont(ofSize: NSFont.smallSystemFontSize)
        stamp.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        stamp.textColor = .secondaryLabelColor
        button.isTransparent = true
        button.target = self
        button.action = #selector(activate)
        for child: NSView in [stack, button] {
            child.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(child)
            NSLayoutConstraint.activate([
                child.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                child.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                child.topAnchor.constraint(equalTo: container.topAnchor),
                child.bottomAnchor.constraint(equalTo: container.bottomAnchor)
            ])
        }
        NSLayoutConstraint.activate([
            preview.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -8),
            preview.heightAnchor.constraint(greaterThanOrEqualToConstant: 78),
            location.widthAnchor.constraint(lessThanOrEqualTo: stack.widthAnchor, constant: -8),
            stamp.widthAnchor.constraint(lessThanOrEqualTo: stack.widthAnchor, constant: -8)
        ])
        container.wantsLayer = true
        container.layer?.cornerRadius = 6
        view = container
    }

    override var isSelected: Bool {
        didSet {
            guard isViewLoaded else { return }
            view.layer?.borderWidth = isSelected ? 2 : 0
            view.layer?.borderColor = NSColor.keyboardFocusIndicatorColor.cgColor
        }
    }

    func display(image: NSImage?, title: String, date: String, open: @escaping () -> Void) {
        _ = view
        preview.image = image
        stamp.stringValue = date
        location.stringValue = title
        button.setAccessibilityLabel(title + ", " + date)
        openPhoto = open
    }

    @objc private func activate() { openPhoto?() }
}
#endif
