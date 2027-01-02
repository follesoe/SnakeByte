import SwiftUI

@main struct SnakeByteApp: App {
    @State private var play = Play()

    init() {
        #if DEBUG && os(macOS)
        guard Self.paints else { return }
        let play = Play()
        Task {
            do {
                if let folder = Icons.folder { try await Icons.paint(into: folder) } else if let jobs = Poster.jobs { try await Poster.paint(jobs) } else { try await Snapshot.take(play) }
            } catch { NSLog("\(error)") }
            exit(0)
        }
        #endif
    }

    #if DEBUG && os(macOS)
    /// It only paints pictures, and has no window.
    private static let paints = Snapshot.file != nil || Icons.folder != nil || Poster.jobs != nil
    #endif

    var body: some Scene {
        #if os(macOS)
        // there is only one game, so there is only one window, and the app ends with it
        Window("Snake Summit", id: "game") {
            #if DEBUG
            if !Self.paints { GameView().environment(play) }
            #else
            GameView().environment(play)
            #endif
        }
        .defaultSize(width: 1280, height: 720)
        .windowStyle(.hiddenTitleBar)
        #else
        WindowGroup {
            #if os(visionOS)
            VolumeView().environment(play)
            #else
            GameView().environment(play)
            #endif
        }
        #if os(visionOS)
        .windowStyle(.volumetric)
        .defaultSize(VolumeView.size, in: .meters)
        #endif
        #endif
    }
}
