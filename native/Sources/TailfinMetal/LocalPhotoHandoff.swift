#if os(macOS)
import AppKit
import TailfinCore
import UniformTypeIdentifiers

/// A local preview and explicit Save panel. It never contacts a share recipient.
@MainActor final class LocalPhotoHandoff:NSObject {
    enum Outcome {case exported(URL),revisit(FlightAlbum.Photo)}
    private var revisitButton:NSButton?
    private let album:FlightAlbum,photos:[FlightAlbum.Photo]
    private let picker=NSPopUpButton(frame:.zero,pullsDown:false),mode=NSPopUpButton(frame:.zero,pullsDown:false)
    private let resolution=NSPopUpButton(frame:.zero,pullsDown:false)
    private let tiles=(0..<4).map { _ in NSImageView() }
    private let slots=(0..<4).map { _ in NSPopUpButton(frame:.zero,pullsDown:false) }
    private let note=NSTextField(labelWithString:"")
    private var selected:[UUID]
    private var imageCache:[UUID:NSImage]=[:]

    init(album:FlightAlbum)throws {
        self.album=album;photos=try album.list()
        guard !photos.isEmpty else {throw PhotoCollage.Issue.input}
        selected=Array(photos.prefix(4).map(\.id))
        super.init()
        mode.addItems(withTitles:photos.count>=4 ? ["Original photo","Four-photo collage"] : ["Original photo"])
        mode.target=self;mode.action=#selector(refresh)
        resolution.addItems(withTitles:["4K · 3840 × 2160","8K · 7680 × 4320"])
        picker.addItems(withTitles:photos.map(Self.caption))
        picker.target=self;picker.action=#selector(refresh)
        for (i,slot) in slots.enumerated() {
            slot.tag=i
            slot.addItems(withTitles:photos.map(Self.caption))
            slot.target=self;slot.action=#selector(changeSlot(_:))
        }
        for view in tiles {
            view.imageScaling = .scaleProportionallyUpOrDown
            view.imageAlignment = .alignCenter
            view.translatesAutoresizingMaskIntoConstraints=false
            NSLayoutConstraint.activate([view.widthAnchor.constraint(equalToConstant:235),view.heightAnchor.constraint(equalToConstant:132)])
        }
    }

    private static func caption(_ photo:FlightAlbum.Photo)->String {
        let date=Date(timeIntervalSince1970:photo.captured/1000)
        return date.formatted(date:.abbreviated,time:.standard)+" · \(photo.width) × \(photo.height) · "+String(photo.id.uuidString.prefix(8))
    }

    @objc private func changeSlot(_ sender:NSPopUpButton) {
        let i=sender.indexOfSelectedItem
        guard photos.indices.contains(i),let moved=try? PhotoCollage.place(selected,index:sender.tag,choice:photos[i].id) else {return}
        selected=moved;refresh()
    }

    private func image(_ id:UUID)->NSImage? {
        if let found=imageCache[id] {return found}
        guard let bytes=try? album.image(id,thumbnail:true),let thumbnail=NSImage(data:bytes) else {return nil}
        if imageCache.count>=12 {imageCache.removeAll(keepingCapacity:true)}
        imageCache[id]=thumbnail
        return thumbnail
    }

    private func collageThumbnail(_ id:UUID)->NSImage? {
        guard let source=image(id),source.size.width>0,source.size.height>0 else {return nil}
        let width=min(source.size.width,source.size.height*16/9)
        let height=min(source.size.height,source.size.width*9/16)
        let crop=NSRect(x:(source.size.width-width)/2,y:(source.size.height-height)/2,width:width,height:height)
        return NSImage(size:NSSize(width:240,height:135),flipped:false) { rect in
            source.draw(in:rect,from:crop,operation:.copy,fraction:1)
            return true
        }
    }

    @objc private func refresh() {
        let collage=mode.indexOfSelectedItem==1 && selected.count==4
        picker.isHidden=collage;resolution.isHidden = !collage
        revisitButton?.isEnabled = !collage
        for (i,slot) in slots.enumerated(){
            slot.isHidden = !collage
            tiles[i].isHidden = !collage && i>0
            if collage,let n=photos.firstIndex(where:{$0.id==selected[i]}) {
                slot.selectItem(at:n);tiles[i].image=collageThumbnail(selected[i])
            }
        }
        if !collage,photos.indices.contains(picker.indexOfSelectedItem) {
            tiles[0].image=image(photos[picker.indexOfSelectedItem].id)
        }
        note.stringValue=collage ? "Pick a photo in each slot. Selecting an existing photo swaps the two slots." :
            "Preview uses the album thumbnail. Export saves the original PNG unchanged."
    }

    /// Cancellation has no output; only the selected photo may be revisited.
    func run()throws -> Outcome? {
        let alert=NSAlert()
        alert.messageText="Flight album"
        alert.informativeText="Preview, export or revisit a saved local flight view."
        alert.addButton(withTitle:"Choose Save Location…")
        alert.addButton(withTitle:"Cancel")
        revisitButton=alert.addButton(withTitle:"Revisit selected photo")
        let layout=NSStackView();layout.orientation = .vertical;layout.alignment = .leading;layout.spacing=10
        let header=NSStackView(views:[mode,picker,resolution])
        header.orientation = .horizontal;header.spacing=8
        layout.addArrangedSubview(header)
        for row in 0..<2 {
            let across=NSStackView()
            across.orientation = .horizontal;across.spacing=10
            for column in 0..<2 {
                let i=row*2+column
                let cell=NSStackView(views:[tiles[i],slots[i]])
                cell.orientation = .vertical;cell.alignment = .leading
                across.addArrangedSubview(cell)
            }
            layout.addArrangedSubview(across)
        }
        layout.addArrangedSubview(note);refresh()
        layout.frame.size=layout.fittingSize
        alert.accessoryView=layout
        let action=alert.runModal()
        let collage=mode.indexOfSelectedItem==1
        guard photos.indices.contains(picker.indexOfSelectedItem) else {return nil}
        let photo=photos[picker.indexOfSelectedItem]
        if action == .alertThirdButtonReturn && !collage {return .revisit(photo)}
        guard action == .alertFirstButtonReturn else {return nil}
        let panel=NSSavePanel()
        panel.allowedContentTypes=collage ? [.jpeg] : [.png]
        panel.nameFieldStringValue=try PhotoCollage.suggestedName(milliseconds:collage ? Date().timeIntervalSince1970*1000 : photo.captured,collage:collage)
        guard panel.runModal() == .OK,let url=panel.url else {return nil}
        if collage {
            let sizes=try selected.map { id in
                let p=try album.photo(id);return SIMD2(p.width,p.height)
            }
            let plan=try PhotoCollage(ids:selected,sizes:sizes,resolution:resolution.indexOfSelectedItem==1 ? 8 : 4)
            try PhotoCollageMetal.export(plan,album:album,to:url)
        } else {
            let bytes=try album.image(photo.id)
            try PhotoCollage.atomicExport(bytes,to:url,extensions:["png"])
        }
        return .exported(url)
    }
}
#endif
