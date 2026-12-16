#if os(macOS)
import AppKit
import ImageIO
import TailfinCore
import UniformTypeIdentifiers

/// Local photo browsing and explicit Save panels. Never contacts a share recipient.
@MainActor final class LocalPhotoHandoff: NSObject {
    enum Outcome { case exported(URL), restored, capture }
    private let previous = NSButton(title: "", target: nil, action: nil)
    private let next = NSButton(title: "", target: nil, action: nil)
    private let share = NSButton(title: "", target: nil, action: nil)
    private let delete = NSButton(title: "", target: nil, action: nil)
    private let heading = NSTextField(labelWithString: "")
    private let detail = NSTextField(wrappingLabelWithString: "")
    private let detailView = NSImageView()
    private let note = NSTextField(wrappingLabelWithString: "")
    private let collNote = NSTextField(wrappingLabelWithString: "")
    private let resolution = NSPopUpButton(frame: .zero, pullsDown: false)
    private let tiles = (0..<4).map { _ in NSImageView() }
    private let slots = (0..<4).map { _ in NSPopUpButton(frame: .zero, pullsDown: false) }
    private let deployment: String?, locale: String
    private let album: FlightAlbum
    private var photos: [FlightAlbum.Photo]
    private var journey: AlbumGallerySelection
    private var selected: [UUID] = []
    private var imageCache: [UUID: NSImage] = [:]
    private var lastExport: URL?
    private var notice = ""

    init(album: FlightAlbum, deployment: String? = nil, locale: String = "en") throws {
        self.album = album
        self.deployment = deployment
        self.locale = locale
        photos = try album.list()
        journey = AlbumGallerySelection(photos.map(\.id))
        super.init()
        for (button, key, action) in [
            (previous, "album.previous", #selector(previousPhoto)),
            (next, "album.next", #selector(nextPhoto)),
            (share, "flyby.view", #selector(sharePhoto)),
            (delete, "album.delete", #selector(confirmDelete))
        ] {
            button.title = t(key)
            button.target = self
            button.action = action
        }
        resolution.addItems(withTitles: ["4K · 3840 × 2160", "8K · 7680 × 4320"])
        resolution.setAccessibilityLabel(t("collage.resolution"))
        for (i, slot) in slots.enumerated() {
            slot.tag = i
            slot.target = self
            slot.action = #selector(changeSlot(_:))
            slot.setAccessibilityLabel(t("collage.frame").replacingOccurrences(of: "{{slot}}", with: String(i + 1)))
            slot.widthAnchor.constraint(equalToConstant: 232).isActive = true
        }
        for tile in tiles { Self.prepare(tile, width: 232, height: 130) }
        Self.prepare(detailView, width: 510, height: 280)
        heading.font = .boldSystemFont(ofSize: 15)
        for label in [detail, note, collNote] {
            label.widthAnchor.constraint(lessThanOrEqualToConstant: 510).isActive = true
        }
    }

    private static func prepare(_ view: NSImageView, width: CGFloat, height: CGFloat) {
        view.imageScaling = .scaleProportionallyUpOrDown
        NSLayoutConstraint.activate([view.widthAnchor.constraint(equalToConstant: width),
                                     view.heightAnchor.constraint(equalToConstant: height)])
    }

    private func t(_ key: String) -> String { FlightLanguage.text(key, locale: locale) }

    private var current: FlightAlbum.Photo? {
        guard case .photo(let id) = journey.route else { return nil }
        return photos.first { $0.id == id }
    }

    private func caption(_ photo: FlightAlbum.Photo) -> String {
        let date = NativeAlbumGallery.date(photo, locale: locale)
        return [date, NativeAlbumGallery.location(photo), String(photo.id.uuidString.prefix(8))]
            .compactMap { $0 }.joined(separator: " · ")
    }

    @objc private func changeSlot(_ sender: NSPopUpButton) {
        let i = sender.indexOfSelectedItem
        guard photos.indices.contains(i), let moved = try? PhotoCollage.place(selected, index: sender.tag, choice: photos[i].id)
        else { return }
        selected = moved
        notice = ""
        refreshCollage()
    }

    private func image(_ id: UUID) -> NSImage? {
        if let found = imageCache[id] { return found }
        guard let bytes = try? album.image(id, thumbnail: true), let thumbnail = NSImage(data: bytes) else { return nil }
        if imageCache.count >= 12 { imageCache.removeAll(keepingCapacity: true) }
        imageCache[id] = thumbnail
        return thumbnail
    }

    private func collageThumbnail(_ id: UUID) -> NSImage? {
        guard let source = image(id), source.size.width > 0, source.size.height > 0 else { return nil }
        let width = min(source.size.width, source.size.height * 16 / 9)
        let height = min(source.size.height, source.size.width * 9 / 16)
        let crop = NSRect(x: (source.size.width - width) / 2, y: (source.size.height - height) / 2, width: width, height: height)
        return NSImage(size: NSSize(width: 240, height: 135), flipped: false) { rect in
            source.draw(in: rect, from: crop, operation: .copy, fraction: 1)
            return true
        }
    }

    private func detailImage(_ id: UUID) -> NSImage? {
        guard let bytes = try? album.image(id),
              let source = CGImageSourceCreateWithData(bytes as CFData, nil),
              let fit = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceThumbnailMaxPixelSize: 1020
              ] as CFDictionary) else { return nil }
        return NSImage(cgImage: fit, size: NSSize(width: CGFloat(fit.width), height: CGFloat(fit.height)))
    }

    @objc private func previousPhoto() { stepPhoto(-1) }
    @objc private func nextPhoto() { stepPhoto(1) }
    private func stepPhoto(_ direction: Int) {
        journey.step(direction)
        notice = ""
        refreshDetail()
    }

    @objc private func sharePhoto() {
        guard let photo = current else { return }
        do {
            let payload = try AlbumFlybyShare.make(photo, deployment: deployment)
            NativeFlybyShare(payload, locale: locale).present()
        } catch { note.stringValue = t("album.error") }
    }

    @objc private func confirmDelete() {
        guard let photo = current else { return }
        let alert = NSAlert()
        alert.messageText = t("album.delete")
        alert.informativeText = caption(photo)
        alert.addButton(withTitle: t("album.cancel")).keyEquivalent = "\u{1b}"
        alert.addButton(withTitle: t("album.permanent")).hasDestructiveAction = true
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        do {
            try album.remove(photo.id)
            photos.removeAll { $0.id == photo.id }
            imageCache[photo.id] = nil
            journey.didRemove(photo.id)
            notice = ""
            NSApp.stopModal()
        } catch { note.stringValue = t("album.error") }
    }

    private func refreshDetail() {
        guard let photo = current else { return }
        let frame = photo.frame
        let coords = NativeAlbumGallery.location(photo)
        let aircraft = frame.aircraft == "heavy" ? "Airbus A350-1000" : "Cirrus SR22T G7"
        let number = NumberFormatter()
        number.locale = Locale(identifier: locale)
        number.maximumFractionDigits = 0
        let height = number.string(from: NSNumber(value: frame.altM.rounded())) ?? String(frame.altM)
        heading.stringValue = coords ?? t("album.title")
        detail.stringValue = [NativeAlbumGallery.date(photo, locale: locale), height + " m",
                              aircraft, t("weather." + frame.weather), "\(photo.width) × \(photo.height) PNG"]
            .joined(separator: " · ")
        let original = detailImage(photo.id)
        detailView.image = original ?? image(photo.id)
        detailView.setAccessibilityLabel(heading.stringValue)
        note.stringValue = !notice.isEmpty ? notice : original == nil ? t("album.originalMissing") : ""
        previous.isEnabled = photos.count > 1
        next.isEnabled = previous.isEnabled
        share.isEnabled = (try? AlbumFlybyShare.make(photo, deployment: deployment)) != nil
    }

    private var collageSizes: [SIMD2<Int>] {
        selected.compactMap { id in photos.first(where: { $0.id == id }).map { SIMD2($0.width, $0.height) } }
    }

    private func refreshCollage() {
        let ultra = AlbumGallerySelection.collageAllows8K(collageSizes)
        resolution.isHidden = !ultra
        if !ultra { resolution.selectItem(at: 0) }
        for (i, id) in selected.enumerated() {
            if let n = photos.firstIndex(where: { $0.id == id }) {
                slots[i].selectItem(at: n)
                tiles[i].image = collageThumbnail(id)
            }
        }
        collNote.stringValue = notice.isEmpty ? t("collage.swap") : notice
    }

    /// Leave the stored original untouched; these call the existing photo/collage exporters.
    private func save(photo: FlightAlbum.Photo?, collage: Bool) throws -> URL? {
        guard collage || photo != nil else { return nil }
        let panel = NSSavePanel()
        panel.allowedContentTypes = collage ? [.jpeg] : [.png]
        panel.nameFieldStringValue = try PhotoCollage.suggestedName(
            milliseconds: photo?.captured ?? Date().timeIntervalSince1970 * 1000, collage: collage)
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        if collage {
            let sizes = try selected.map { id in
                let p = try album.photo(id)
                return SIMD2(p.width, p.height)
            }
            let ultra = AlbumGallerySelection.collageAllows8K(sizes)
            let plan = try PhotoCollage(ids: selected, sizes: sizes, resolution: ultra && resolution.indexOfSelectedItem == 1 ? 8 : 4)
            try PhotoCollageMetal.export(plan, album: album, to: url)
        } else if let photo {
            try PhotoCollage.atomicExport(album.image(photo.id), to: url, extensions: ["png"])
        }
        return url
    }

    private static func vertical(_ views: [NSView]) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        return stack
    }

    private static func horizontal(_ views: [NSView]) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .horizontal
        stack.spacing = 8
        return stack
    }

    private static func modal(_ alert: NSAlert, layout: NSStackView) -> NSApplication.ModalResponse {
        layout.frame.size = layout.fittingSize
        alert.accessoryView = layout
        return alert.runModal()
    }

    private func photoDialog() -> NSApplication.ModalResponse {
        refreshDetail()
        let alert = NSAlert()
        alert.messageText = t("album.title")
        alert.addButton(withTitle: t("album.download") + "…")
        alert.addButton(withTitle: t("album.back")).keyEquivalent = "\u{1b}"
        alert.addButton(withTitle: t("album.revisit"))
        let navigation = Self.horizontal([previous, next, share, delete])
        return Self.modal(alert, layout: Self.vertical([detailView, heading, detail, navigation, note]))
    }

    private func collageDialog() -> NSApplication.ModalResponse {
        let alert = NSAlert()
        alert.messageText = t("collage.title")
        alert.addButton(withTitle: t("album.download") + "…")
        alert.addButton(withTitle: t("album.back")).keyEquivalent = "\u{1b}"
        let left = Self.vertical([tiles[0], slots[0], tiles[2], slots[2]])
        let right = Self.vertical([tiles[1], slots[1], tiles[3], slots[3]])
        let preview = Self.horizontal([left, right])
        preview.setAccessibilityLabel(t("collage.layout"))
        refreshCollage()
        return Self.modal(alert, layout: Self.vertical([preview, resolution, collNote]))
    }

    private func exportAndReturn(photo: FlightAlbum.Photo?, collage: Bool) {
        notice = ""
        do {
            if let url = try save(photo: photo, collage: collage) {
                lastExport = url
                notice = url.lastPathComponent
            }
        } catch { notice = t(collage ? "collage.error" : "album.error") }
    }

    private func restore(_ photo: FlightAlbum.Photo, parent: NSWindow,
                         action: @escaping @MainActor (FlightAlbum.Photo) async throws -> Void) async throws {
        let progress = NSAlert()
        progress.messageText = t("hud.loading").replacingOccurrences(of: "{{place}}", with: caption(photo))
        progress.addButton(withTitle: t("album.cancel")).keyEquivalent = "\u{1b}"
        let pending = Task { @MainActor in
            defer {
                if progress.window.sheetParent === parent { parent.endSheet(progress.window) }
            }
            try await action(photo)
        }
        progress.beginSheetModal(for: parent) { response in
            if response == .alertFirstButtonReturn { pending.cancel() }
        }
        try await withTaskCancellationHandler(operation: { try await pending.value },
                                              onCancel: { pending.cancel() })
    }

    func run(parent: NSWindow,
             restore action: @escaping @MainActor (FlightAlbum.Photo) async throws -> Void) async -> Outcome? {
        while !Task.isCancelled {
            switch journey.route {
            case .grid:
                notice = ""
                switch NativeAlbumGallery(album: album, photos: photos, locale: locale).run(canCompose: !journey.initialCollage.isEmpty) {
                case .close: return lastExport.map { .exported($0) }
                case .capture: return .capture
                case .photo(let id): journey.openPhoto(id)
                case .collage:
                    journey.openCollage()
                    selected = journey.initialCollage
                    resolution.selectItem(at: 0)
                    let titles = photos.map(caption)
                    for slot in slots { slot.removeAllItems(); slot.addItems(withTitles: titles) }
                }
            case .photo:
                let response = photoDialog()
                guard let photo = current else { continue } // A successful delete returned to the grid.
                if response == .alertThirdButtonReturn {
                    do {
                        try await restore(photo, parent: parent, action: action)
                        return .restored
                    } catch is CancellationError {
                        notice = ""
                    } catch {
                        notice = t("album.error")
                    }
                    continue
                }
                if response == .alertFirstButtonReturn { exportAndReturn(photo: photo, collage: false) }
                else { journey.back() }
            case .collage:
                if collageDialog() == .alertFirstButtonReturn { exportAndReturn(photo: nil, collage: true) }
                else { journey.back() }
            }
        }
        return nil
    }
}
#endif
