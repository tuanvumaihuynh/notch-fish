import AppKit
import SpriteKit

// Contract used by the main window (Aquarium / Fish-dex) and the notch peek card. Keep these signatures.
extension FishArt {
    /// Pixel-art image of a species. Draw it with `.interpolation(.none)` in SwiftUI to keep it crisp.
    static func image(for s: Species) -> NSImage {
        let cg = texture(for: s).cgImage()
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }
    /// Dark silhouette for species not yet caught.
    static func silhouetteImage(for s: Species) -> NSImage {
        let cg = silhouette(s.shape, color: 0x2A2F3A).cgImage()
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }
}
