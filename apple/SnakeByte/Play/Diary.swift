#if DEBUG
import Foundation
import QuartzCore

/// What the remote and the controllers say, and what becomes of it: to see what thumbs really do. For `-diary YES` it is there for
/// whoever started the app, and on Apple TV always in `Library/Caches/diary.txt`.
@MainActor enum Diary {
    private static let isOpen = UserDefaults.standard.bool(forKey: "diary")
    private static let start = CACurrentMediaTime()

    private static let file: FileHandle? = {
        #if os(tvOS)
        let place = URL.cachesDirectory.appending(path: "diary.txt")
        let size = (try? place.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        if size == 0 || size > 4_000_000 { FileManager.default.createFile(atPath: place.path, contents: nil) }
        let file = try? FileHandle(forWritingTo: place)
        _ = try? file?.seekToEnd()
        try? file?.write(contentsOf: Data("started \(Date.now)\n".utf8))
        return file
        #else
        return nil
        #endif
    }()

    static func write(_ text: @autoclosure () -> String) {
        guard isOpen || file != nil else { return }
        let line = "diary: \(Int((CACurrentMediaTime() - start) * 1000)) \(text())\n"
        if isOpen { fputs(line, stderr) }
        try? file?.write(contentsOf: Data(line.utf8))
    }
}
#endif
