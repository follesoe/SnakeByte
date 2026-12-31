import AVFoundation
import Testing
@testable import SnakeByte

/// Whether everything is there that the game wants to play
@Suite struct SoundTests {
    @Test("Every tune is there, and long enough", arguments: Sound.Tune.allCases) func tunes(_ tune: Sound.Tune) throws {
        let url = try #require(Bundle.main.url(forResource: tune.rawValue, withExtension: "m4a")), file = try AVAudioFile(forReading: url)
        #expect(file.processingFormat.channelCount == 2 && file.processingFormat.sampleRate == 48000)
        #expect(Double(file.length) / 48000 > 45)
    }

    @Test("Every effect is there, and all have the same format", arguments: Sound.Effect.allCases) func effects(_ effect: Sound.Effect) throws {
        let url = try #require(Bundle.main.url(forResource: effect.rawValue, withExtension: "wav")), file = try AVAudioFile(forReading: url)
        #expect(file.processingFormat.channelCount == 1 && file.processingFormat.sampleRate == 48000 && file.length > 2000)
    }

    @Test("Every world has a tune of its own, and the title that of the first one") func mazes() {
        let tunes = (1...30).map(Sound.Tune.of)
        #expect(Set(tunes) == Set(Sound.Tune.allCases) && tunes[0] == .title)
        #expect((0..<10).allSatisfy { Set(tunes[$0 * 3..<$0 * 3 + 3]).count == 1 })
        #expect(tunes[3] == .island && tunes[18] == .volcano && tunes[29] == .castle)
    }

    @Test("Nothing is packed with the game that it does not play") func nothingElse() {
        let packed = ["m4a", "wav"].flatMap { Bundle.main.urls(forResourcesWithExtension: $0, subdirectory: nil) ?? [] }.map { $0.deletingPathExtension().lastPathComponent }
        #expect(Set(packed) == Set(Sound.Tune.allCases.map(\.rawValue) + Sound.Effect.allCases.map(\.rawValue)))
    }
}
