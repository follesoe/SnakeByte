#if DEBUG && os(macOS)
import AppKit
import RealityKit
import SwiftUI

/// Pictures of the game for the readme, without a window: `-picture file -after seconds -size 1280x720`, and what else is
/// wanted. The game plays until then as fast as it can.
@MainActor enum Snapshot {
    static let file = UserDefaults.standard.string(forKey: "picture")

    static func take(_ play: Play) async throws {
        let wanted = (UserDefaults.standard.string(forKey: "size") ?? "1280x720").split(separator: "x").compactMap { Double($0) }
        let size = CGSize(width: wanted[0], height: wanted[1])
        // the menu may become longer in the meantime
        // what a phone keeps free at the top, the left, the bottom and the right: 62,0,34,0
        let free = (UserDefaults.standard.string(forKey: "free") ?? "0,0,0,0").split(separator: ",").compactMap { Double($0) }
        let insets = EdgeInsets(top: free[0], leading: free[1], bottom: free[2], trailing: free[3])
        let inner = CGSize(width: size.width - free[1] - free[3], height: size.height - free[0] - free[2])
        var plan: Plan { Plan(size, insets, unit: GameView.unit(inner), lines: play.titleLines, duel: play.match?.mode) }
        let scale = 2.0, width = Int(size.width * scale), height = Int(size.height * scale)
        await play.load()

        // the mazes are built in the meantime, and that takes real time
        while play.isDark {
            play.frame(1 / 60)
            try await Task.sleep(for: .milliseconds(4))
        }
        func fit() {
            play.stage.fit(plan)
            if plan.hasHalves { play.second?.fit(aspect: plan.halves[1].width / plan.halves[1].height, plan.covered(half: 1)) }
        }
        fit()
        for i in 0..<Int(UserDefaults.standard.double(forKey: "after") * 60) {
            play.frame(1 / 60)
            if i % 10 == 0 { try await Task.sleep(for: .milliseconds(4)) }
            // between two mazes of two players
            while play.match != nil && play.isDark {
                play.frame(1 / 60)
                try await Task.sleep(for: .milliseconds(4))
            }
        }
        fit()
        play.frame(1 / 60)

        let room = CGColorSpace(name: CGColorSpace.sRGB)!, whole = CGRect(x: 0, y: 0, width: width, height: height)
        let layout = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let paper = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: room, bitmapInfo: layout)!
        for (stage, place) in plan.hasHalves ? Array(zip([play.stage, play.second!], plan.halves)) : [(play.stage, CGRect(origin: .zero, size: size))] {
            let at = CGRect(x: (place.minX * scale).rounded(), y: ((size.height - place.maxY) * scale).rounded(), width: (place.width * scale).rounded(), height: (place.height * scale).rounded())
            paper.draw(try await picture(of: stage, width: Int(at.width), height: Int(at.height)), in: at)
        }

        let signs = ImageRenderer(content: content(plan).environment(play).environment(\.isStill, true).frame(width: size.width, height: size.height))
        signs.scale = scale
        // for icons: only what is in the world, without the signs
        if !UserDefaults.standard.bool(forKey: "bare"), let image = signs.cgImage { paper.draw(image, in: whole) }
        try NSBitmapImageRep(cgImage: paper.makeImage()!).representation(using: .png, properties: [:])?.write(to: URL(filePath: file!))
    }

    @ViewBuilder private static func content(_ plan: Plan) -> some View {
        if plan.hasHalves { HalvesView(plan: plan) } else { Signs(plan: plan).padding(plan.insets) }
    }

    private static func picture(of stage: Stage, width: Int, height: Int) async throws -> CGImage {
        let renderer = try RealityRenderer()
        renderer.entities.append(stage.root)
        renderer.activeCamera = stage.camera
        renderer.cameraSettings.colorBackground = .color(.black)
        let kind = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm_srgb, width: width, height: height, mipmapped: false)
        kind.usage = [.renderTarget, .shaderRead]
        kind.storageMode = .shared
        let texture = MTLCreateSystemDefaultDevice()!.makeTexture(descriptor: kind)!
        let output = try RealityRenderer.CameraOutput(.singleProjection(colorTexture: texture))
        // the first ones only get everything ready
        for _ in 0..<12 {
            await withCheckedContinuation { next in
                do {
                    try renderer.updateAndRender(deltaTime: 0, cameraOutput: output, onComplete: { _ in next.resume() })
                } catch {
                    next.resume()
                }
            }
        }
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        texture.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        for i in stride(from: 3, to: bytes.count, by: 4) { bytes[i] = 255 }
        let layout = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        return CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: layout)!.makeImage()!
    }
}
#endif
