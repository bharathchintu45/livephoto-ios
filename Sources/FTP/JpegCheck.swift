import Foundation

enum FileKind: Equatable { case jpeg, skipped(String), notJpeg, incomplete }

enum JpegCheck {
    /// Android's SKIPPED_EXTENSIONS: accepted from the camera, then thrown away.
    static let skippedExtensions: Set<String> = [
        "cr2", "cr3", "crw", "nef", "nrw", "arw", "sr2", "srf", "raf", "orf", "rw2", "pef", "dng", "3fr", "iip", "iiq",
        "heic", "heif", "hif", "mp4", "mov", "avi", "mts", "m4v", "wav", "xml", "thm", "xmp",
    ]

    /// shortcut: SOI + EOI-in-tail only; the Android MPF-aware verifier comes in Phase 1.
    static func classify(head: Data, tail: Data, size: Int64, originalName: String) -> FileKind {
        let ext = (originalName as NSString).pathExtension.lowercased()
        if skippedExtensions.contains(ext) { return .skipped(ext) }
        guard head.starts(with: [0xFF, 0xD8, 0xFF]) else { return .notJpeg }
        if size < 1024 || tail.range(of: Data([0xFF, 0xD9])) == nil { return .incomplete }
        return .jpeg
    }
}
