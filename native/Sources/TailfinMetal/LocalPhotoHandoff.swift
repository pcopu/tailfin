#if os(macOS)
import AppKit
import ImageIO
import TailfinCore
import UniformTypeIdentifiers

/// A local preview and explicit Save panel. It never contacts a share recipient.
@MainActor final class LocalPhotoHandoff:NSObject {
    enum Outcome {case exported(URL),revisit(FlightAlbum.Photo),capture}
    private var revisitButton:NSButton?,exportButton:NSButton?
    private let previous=NSButton(title:"Previous",target:nil,action:nil)
    private let next=NSButton(title:"Next",target:nil,action:nil)
    private let share=NSButton(title:"Share saved view…",target:nil,action:nil)
    private let deployment:String?,locale:String
    private let delete=NSButton(title:"Delete photo…",target:nil,action:nil)
    private let detail=NSTextField(wrappingLabelWithString:"")
    private var takeNew=false
    private var previewID:UUID?, previewImage:NSImage?
    private let album:FlightAlbum
    private var photos:[FlightAlbum.Photo]
    private let picker=NSPopUpButton(frame:.zero,pullsDown:false),mode=NSPopUpButton(frame:.zero,pullsDown:false)
    private let resolution=NSPopUpButton(frame:.zero,pullsDown:false)
    private let tiles=(0..<4).map { _ in NSImageView() }
    private let slots=(0..<4).map { _ in NSPopUpButton(frame:.zero,pullsDown:false) }
    private let note=NSTextField(labelWithString:"")
    private var selected:[UUID]
    private var imageCache:[UUID:NSImage]=[:]

    init(album:FlightAlbum,deployment:String?=nil,locale:String="en")throws {
        self.album=album;self.deployment=deployment;self.locale=locale;photos=try album.list()
        selected=Array(photos.prefix(4).map(\.id))
        super.init()
        previous.target=self;previous.action=#selector(previousPhoto)
        next.target=self;next.action=#selector(nextPhoto)
        share.target=self;share.action=#selector(sharePhoto)
        delete.target=self;delete.action=#selector(confirmDelete)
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

    private func detailImage(_ id:UUID)->NSImage? {
        if previewID==id {return previewImage}
        previewID=id;previewImage=nil
        guard let bytes=try? album.image(id),
              let source=CGImageSourceCreateWithData(bytes as CFData,nil),
              let fit=CGImageSourceCreateThumbnailAtIndex(source,0,[
                kCGImageSourceCreateThumbnailFromImageAlways:true,
                kCGImageSourceThumbnailMaxPixelSize:940
              ] as CFDictionary) else {return nil}
        let image=NSImage(cgImage:fit,size:NSSize(width:CGFloat(fit.width),height:CGFloat(fit.height)))
        previewImage=image
        return image
    }

    @objc private func captureNew(){takeNew=true;NSApp.stopModal()}
    @objc private func previousPhoto(){stepPhoto(-1)}
    @objc private func nextPhoto(){stepPhoto(1)}
    private func stepPhoto(_ direction:Int) {
        guard let index=AlbumPhotoSelection.step(index:picker.indexOfSelectedItem,count:photos.count,direction:direction) else {return}
        picker.selectItem(at:index);refresh()
    }

    @objc private func sharePhoto() {
        guard mode.indexOfSelectedItem==0,photos.indices.contains(picker.indexOfSelectedItem) else {return}
        let photo=photos[picker.indexOfSelectedItem]
        do {
            let payload=try AlbumFlybyShare.make(photo,deployment:deployment)
            NativeFlybyShare(payload,locale:locale).present()
        } catch {note.stringValue="This photo lacks a shareable saved view."}
    }

    @objc private func confirmDelete() {
        guard mode.indexOfSelectedItem==0,photos.indices.contains(picker.indexOfSelectedItem) else {return}
        let photo=photos[picker.indexOfSelectedItem]
        let alert=NSAlert()
        alert.messageText="Permanently delete this photo?"
        alert.informativeText=Self.caption(photo)
        alert.addButton(withTitle:"Cancel")
        alert.addButton(withTitle:"Delete permanently").hasDestructiveAction=true
        guard alert.runModal() == .alertSecondButtonReturn else {return}
        do {
            try album.remove(photo.id)
            photos.removeAll {$0.id==photo.id};selected=Array(photos.prefix(4).map(\.id))
            imageCache[photo.id]=nil;previewID=nil;previewImage=nil
            let titles=photos.map(Self.caption)
            for box in [picker]+slots {box.removeAllItems();box.addItems(withTitles:titles)}
            if photos.count<4,mode.numberOfItems>1 {mode.removeItem(at:1)}
            refresh()
        } catch {note.stringValue="Could not delete the selected photo."}
    }

    @objc private func refresh() {
        let collage=mode.indexOfSelectedItem==1 && selected.count==4
        picker.isHidden=collage;resolution.isHidden = !collage
        let hasPhoto=photos.indices.contains(picker.indexOfSelectedItem)
        revisitButton?.isEnabled = !collage && hasPhoto
        exportButton?.isEnabled=hasPhoto
        previous.isEnabled = !collage && photos.count>1
        next.isEnabled = previous.isEnabled
        delete.isEnabled = !collage && hasPhoto
        share.isEnabled = !collage && hasPhoto && (try? AlbumFlybyShare.make(photos[picker.indexOfSelectedItem],deployment:deployment)) != nil
        detail.stringValue=""
        if !collage {tiles[0].image=nil}
        for (i,slot) in slots.enumerated(){
            slot.isHidden = !collage
            tiles[i].isHidden = !collage && i>0
            if collage,let n=photos.firstIndex(where:{$0.id==selected[i]}) {
                slot.selectItem(at:n);tiles[i].image=collageThumbnail(selected[i])
            }
        }
        if !collage,hasPhoto {
            let photo=photos[picker.indexOfSelectedItem],frame=photo.frame
            tiles[0].image=detailImage(photo.id)
            let coords=frame.lat.flatMap { lat in frame.lon.flatMap { lon in AtlasCoordinate.from(latitude:lat,longitude:lon) } }
            let type=frame.aircraft == "heavy" ? "Airbus A350-1000" : "Cirrus SR22T G7"
            let fix=coords?.polarClamped == false ? coords?.formatted : nil
            detail.stringValue=[fix,frame.altM.formatted(.number.precision(.fractionLength(0)))+" m",type,
                                frame.weather,"\(photo.width) × \(photo.height) PNG"].compactMap {$0}.joined(separator:" · ")
        }
        note.stringValue=collage ? "Pick a photo in each slot. Selecting an existing photo swaps the two slots." :
            hasPhoto ? "Export saves the original PNG unchanged." : "No saved flight photos."
    }

    /// Cancellation has no output; only the selected photo may be revisited.
    func run()throws -> Outcome? {
        let alert=NSAlert()
        if photos.isEmpty {
            alert.messageText="No saved flight photos"
            alert.informativeText="Take a photo of the current flight to start this local album."
            alert.addButton(withTitle:"Take photo")
            alert.addButton(withTitle:"Cancel")
            return alert.runModal() == .alertFirstButtonReturn ? .capture : nil
        }
        alert.messageText="Flight album"
        alert.informativeText="Preview, export or revisit a saved local flight view."
        exportButton=alert.addButton(withTitle:"Choose Save Location…")
        alert.addButton(withTitle:"Cancel")
        revisitButton=alert.addButton(withTitle:"Revisit selected photo")
        let take=NSButton(title:"Take photo",target:self,action:#selector(captureNew))
        take.bezelStyle = .rounded
        takeNew=false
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
        let actions=NSStackView(views:[previous,next,share,delete,take]);actions.orientation = .horizontal
        detail.widthAnchor.constraint(equalToConstant:455).isActive=true
        layout.addArrangedSubview(actions);layout.addArrangedSubview(detail);layout.addArrangedSubview(note);refresh()
        layout.frame.size=layout.fittingSize
        alert.accessoryView=layout
        let action=alert.runModal()
        if takeNew {return .capture}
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
