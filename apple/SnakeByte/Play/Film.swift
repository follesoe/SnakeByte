#if DEBUG && os(macOS)
import AVFoundation
import SnakeByteKit
import SwiftUI

/// A film for the App Store: every picture of it is the game a thirtieth of a second later, with the sounds that the game makes there.
/// It is in the colours of a film, so that the game looks the same there.
extension Poster {
    private static let pictures = 30

    func film(_ job: Job) async throws {
        Poster.device = job.device
        try play.sound.record(job.tune ?? .title, from: job.from ?? 0)
        let roll = try Roll(URL(filePath: job.file), job.width, job.height, pictures: Poster.pictures)
        var count = 0, end = 0.0, said: [String]?
        for take in job.takes ?? [] {
            var job = job
            (job.words, job.note) = (take.words, take.note)
            // what happens on the way to the first picture is not in the film
            play.sound.isOff = true
            try await show(take.scene, job, seconds: take.seconds)
            play.sound.isOff = false
            // words that stay do not come again
            let words = try await write(job), first = count, isNew = first > 0 && take.words != said
            said = take.words
            end += take.seconds
            while count < Int((end * Double(Poster.pictures)).rounded()) {
                if count > first { for _ in 0..<2 { play.frame(0.5 / Double(Poster.pictures)) } }
                let sheet = Poster.sheet(job.width, job.height, CGColorSpace.itur_709)
                if let photos = take.photos {
                    try paint(Photo(file: "\(photos)/\(count - first + 1).jpg", part: take.part ?? [0, 0, 1, 1]), on: sheet)
                } else {
                    try await paint(take.scene, job, isNew: count == first, on: sheet)
                }
                if let note = take.note { paint(note, job, on: sheet) }
                if let words {
                    let share = !isNew ? 1 : min(1, Double(count - first + 1) / 7)
                    paint(words: words, 1 - pow(1 - share, 3), on: sheet)
                }
                try roll.add(sheet, try play.sound.take(1 / Double(Poster.pictures)))
                count += 1
            }
        }
        try roll.finish()
    }
}

/// The file of a film, as the App Store wants it: H.264 with at most 30 pictures in a second, and sound in stereo. ffmpeg makes it.
private final class Roll {
    private let file: URL, silent: URL, heard: URL
    private let encoder: Process, pipe = Pipe()
    private var sounds: AVAudioFile?

    init(_ file: URL, _ width: Int, _ height: Int, pictures: Int) throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        for folder in [folder, file.deletingLastPathComponent()] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        (self.file, silent, heard) = (file, folder.appending(path: "silent.mp4"), folder.appending(path: "heard.wav"))
        // up to 1920 x 1080 the store wants level 4.0, and about 11 megabits in a second
        let isLarge = width * height > 1920 * 1088
        encoder = Roll.ffmpeg([
            "-f", "rawvideo", "-pixel_format", "bgra", "-video_size", "\(width)x\(height)", "-framerate", "\(pictures)", "-i", "-",
            "-vf", "scale=out_color_matrix=bt709:out_range=tv", "-pix_fmt", "yuv420p", "-color_primaries", "bt709", "-color_trc", "bt709", "-colorspace", "bt709",
            "-c:v", "libx264", "-profile:v", "high", "-level", isLarge ? "5.1" : "4.0", "-preset", "medium", "-g", "\(pictures)",
            "-b:v", isLarge ? "40M" : "11M", "-maxrate", isLarge ? "50M" : "12M", "-bufsize", isLarge ? "60M" : "20M", silent.path,
        ])
        encoder.standardInput = pipe
        try encoder.run()
    }

    private static func ffmpeg(_ arguments: [String]) -> Process {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = ["ffmpeg", "-y", "-v", "error"] + arguments
        return process
    }

    func add(_ sheet: CGContext, _ sound: AVAudioPCMBuffer) throws {
        sheet.flush()
        try pipe.fileHandleForWriting.write(contentsOf: Data(bytesNoCopy: sheet.data!, count: sheet.bytesPerRow * sheet.height, deallocator: .none))
        if sounds == nil { sounds = try AVAudioFile(forWriting: heard, settings: sound.format.settings) }
        try sounds!.write(from: sound)
    }

    func finish() throws {
        try pipe.fileHandleForWriting.close()
        encoder.waitUntilExit()
        sounds = nil
        let both = Roll.ffmpeg(["-i", silent.path, "-i", heard.path, "-c:v", "copy", "-c:a", "aac", "-b:a", "256k", "-movflags", "+faststart", file.path])
        try both.run()
        both.waitUntilExit()
        try FileManager.default.removeItem(at: silent.deletingLastPathComponent())
        guard encoder.terminationStatus == 0, both.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
    }
}
#endif
