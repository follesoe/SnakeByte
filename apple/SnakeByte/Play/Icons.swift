#if DEBUG && os(macOS)
import AppKit
import CoreImage
import RealityKit
import SnakeByteArt
import SnakeByteKit
import SwiftUI
import simd

/// A line through a few points in the air, for a snake that poses
struct Curve: Way {
    private var points: [Vector] = [], lengths: [Float] = [0]
    var length: Float { lengths.last! }

    init(_ knots: [Vector]) {
        for i in 0..<knots.count - 1 {
            let a = knots[max(0, i - 1)], b = knots[i], c = knots[i + 1], d = knots[min(knots.count - 1, i + 2)]
            for step in 0..<40 {
                let t = Float(step) / 40, t2 = t * t, t3 = t2 * t
                let straight = b * 2 + (c - a) * t, bend = (a * 2 - b * 5 + c * 4 - d) * t2 + (b * 3 - a - c * 3 + d) * t3
                points.append((straight + bend) * 0.5)
            }
        }
        points.append(knots.last!)
        for (a, b) in zip(points, points.dropFirst()) { lengths.append(length + simd_distance(a, b)) }
    }

    func place(_ along: Float) -> Place {
        let along = min(max(along, 0), length - 0.001), i = max(0, lengths.lastIndex { $0 <= along }!), next = min(i + 1, points.count - 1)
        let t = (along - lengths[i]) / max(0.0001, lengths[next] - lengths[i])
        return Place(at: mix(points[i], points[next], t), forward: simd_normalize(points[next] - points[i]))
    }
}

/// The world with the shadow of the snake but without the snake. Where the snake hides its own shadow, the shadow goes on from
/// what one sees around it: the layers of an icon move against each other, and one looks behind the snake.
private struct Shade {
    var world: [UInt8], width: Int, height: Int
    /// How much light is left at each place, and how sure that is
    var levels: [(light: [Float], sure: [Float], width: Int, height: Int)] = []

    init(all: [UInt8], world: [UInt8], snake: [UInt8], _ width: Int, _ height: Int) {
        (self.world, self.width, self.height) = (world, width, height)
        var light = [Float](repeating: 0, count: width * height), sure = light
        for y in 0..<height {
            for x in 0..<width {
                let i = y * width + x
                guard ![i, x > 0 ? i - 1 : i, x < width - 1 ? i + 1 : i, y > 0 ? i - width : i, y < height - 1 ? i + width : i].contains(where: { snake[$0 * 4 + 3] > 0 }) else { continue }
                let before = Float(world[i * 4]) + Float(world[i * 4 + 1]) + Float(world[i * 4 + 2]), after = Float(all[i * 4]) + Float(all[i * 4 + 1]) + Float(all[i * 4 + 2])
                light[i] = before > 0 ? min(1, after / before) : 1
                sure[i] = 1
            }
        }
        levels.append((light, sure, width, height))
        // smaller and smaller pictures, until there is something to see everywhere
        while levels.last!.width > 2 && levels.last!.height > 2 {
            let from = levels.last!, w = (from.width + 1) / 2, h = (from.height + 1) / 2
            var light = [Float](repeating: 0, count: w * h), sure = light
            for y in 0..<from.height {
                for x in 0..<from.width where from.sure[y * from.width + x] > 0 {
                    let i = y / 2 * w + x / 2, weight = from.sure[y * from.width + x]
                    light[i] += from.light[y * from.width + x] * weight
                    sure[i] += weight
                }
            }
            for i in light.indices where sure[i] > 0 { light[i] /= sure[i]; sure[i] = min(1, sure[i]) }
            levels.append((light, sure, w, h))
        }
        // and back up, where only the holes take what the smaller picture has
        for level in stride(from: levels.count - 2, through: 0, by: -1) {
            let small = levels[level + 1], w = levels[level].width
            for y in 0..<levels[level].height {
                for x in 0..<w where levels[level].sure[y * w + x] < 1 {
                    let u = max(0, (Float(x) - 0.5) / 2), v = max(0, (Float(y) - 0.5) / 2), a = min(Int(u), small.width - 1), b = min(Int(v), small.height - 1)
                    let c = min(a + 1, small.width - 1), d = min(b + 1, small.height - 1), s = u - Float(a), t = v - Float(b)
                    let top = small.light[b * small.width + a] * (1 - s) + small.light[b * small.width + c] * s
                    let bottom = small.light[d * small.width + a] * (1 - s) + small.light[d * small.width + c] * s
                    let i = y * w + x, sure = levels[level].sure[i]
                    levels[level].light[i] = levels[level].light[i] * sure + (top * (1 - t) + bottom * t) * (1 - sure)
                }
            }
        }
    }

    func picture(_ colours: CGColorSpace) -> CIImage {
        var bytes = world
        for i in 0..<width * height { for k in 0..<3 { bytes[i * 4 + k] = UInt8(min(255, Float(world[i * 4 + k]) * levels[0].light[i])) } }
        return CIImage(bitmapData: Data(bytes), bytesPerRow: width * 4, size: CGSize(width: width, height: height), format: .RGBA8, colorSpace: colours)
    }
}

/// Paints the icons of the app with the game itself: `-icons folder`, where the folder is that of the app's own files. Every
/// icon has the snake around its apple in front, and the ground with their shadows behind them. See tools/icons.sh.
@MainActor final class Icons {
    static let folder = UserDefaults.standard.string(forKey: "icons")

    private let blocks = BlockWorld(), root = Entity(), camera = Entity()
    private let renderer: RealityRenderer
    private let artist = CIContext(), colours = CGColorSpace(name: CGColorSpace.sRGB)!

    private enum Part { case all, snake, world }

    /// How the snake poses, and from where one sees it
    private struct Pose {
        var maze: Int
        var way: Curve
        /// How much of the snake there is, and how much larger than in the game its head and the apple are
        var long = Float.infinity, head: Float = 1, apple: Float = 1
        var bait: Vector
        var from: Vector, to: Vector
        var mountain: Float = 5

        /// Curled around a large apple, on the light ground of the desert: that is clear also where the icon is very small.
        static let icon = Pose(
            maze: 10,
            way: Curve([
                Vector(2.0, 0, 6.1), Vector(1.2, 0, 7.0), Vector(-0.4, 0, 7.25), Vector(-1.7, 0, 6.5), Vector(-2.15, 0, 4.95), Vector(-1.7, 0, 3.25), Vector(-0.5, 0, 2.4),
                Vector(0.8, 0.3, 2.6), Vector(1.35, 0.95, 3.6), Vector(1.2, 1.15, 5.1),
            ]),
            long: 12.2, head: 1.42, apple: 2.1, bait: Vector(-0.35, 0, 5.15), from: Vector(-0.8, 7.4, 15.4), to: Vector(-0.10, 0.60, 4.78))

        /// Over its apple in the meadow, with the mountain behind it
        static let shelf = Pose(
            maze: 1,
            way: Curve([
                Vector(-30, 0, -5), Vector(-16, 0, -4.6), Vector(-7, 0, -3.4), Vector(-2.6, 0, -2.2), Vector(1.0, 0, -1.8), Vector(2.0, 0.1, -0.2), Vector(1.7, 0.9, 1.1), Vector(1.2, 1.65, 1.8),
                Vector(0.55, 1.95, 2.8), Vector(-0.3, 1.8, 4.3),
            ]),
            bait: Vector(-0.95, 0, 3.6), from: Vector(-2.0, 2.5, 13), to: Vector(-0.03, 1.37, 2), mountain: -22)
    }

    private init() async throws {
        renderer = try RealityRenderer()
        await blocks.prepare()
        root.addChild(blocks.root)
        root.addChild(camera)
        root.components.set(blocks.tones)
        renderer.entities.append(root)
        renderer.activeCamera = camera
        renderer.cameraSettings.colorBackground = .color(CGColor(gray: 0, alpha: 0))
    }

    static func paint(into folder: String) async throws {
        let icons = try await Icons(), folder = URL(filePath: folder), assets = folder.appending(path: "Assets.xcassets")
        // iPhone, iPad and Mac put their own corners on it
        let square = try await icons.layers(1024, 1024, opening: 0.43)
        try icons.save(square.front, folder.appending(path: "AppIcon.icon/Assets/snake.png"))
        try icons.save(square.back, folder.appending(path: "AppIcon.icon/Assets/ground.png"))
        // on Vision Pro it is round
        let round = try await icons.layers(1024, 1024, opening: 0.52)
        for (picture, name) in [(round.front, "Front"), (round.back, "Back")] {
            try icons.save(picture, assets.appending(path: "AppIcon Vision.solidimagestack/\(name).solidimagestacklayer/Content.imageset/\(name.lowercased())@2x.png"))
        }
        let television = assets.appending(path: "AppIcon TV.brandassets")
        for (stack, sizes) in [("App Icon", [("", 400), ("@2x", 800)]), ("App Icon - App Store", [("", 1280)])] {
            for (scale, width) in sizes {
                let wide = try await icons.layers(width, width * 3 / 5, opening: 0.43)
                for (picture, name) in [(wide.front, "Front"), (wide.back, "Back")] {
                    try icons.save(picture, television.appending(path: "\(stack).imagestack/\(name).imagestacklayer/Content.imageset/\(name.lowercased())\(scale).png"))
                }
            }
        }
        // above the icons of the television, with the name
        for (name, width) in [("Top Shelf Image", 1920), ("Top Shelf Image Wide", 2320)] {
            for (scale, size) in [("", 1), ("@2x", 2)] {
                let shelf = try await icons.shelf(width * size, 720 * size)
                try icons.save(shelf, television.appending(path: "\(name).imageset/shelf\(scale).jpg"))
            }
        }
    }

    /// The snake alone, and what is behind it together with its shadow
    private func layers(_ width: Int, _ height: Int, opening: Float) async throws -> (front: CIImage, back: CIImage) {
        see(.icon, opening: opening)
        let size = (width, height)
        let all = try await picture(.all, .icon, size), snake = try await picture(.snake, .icon, size), world = try await picture(.world, .icon, size)
        return (snake, Shade(all: bytes(all), world: bytes(world), snake: bytes(snake), width, height).picture(colours).composited(over: sky(size)))
    }

    private func bytes(_ picture: CIImage) -> [UInt8] {
        let width = Int(picture.extent.width), height = Int(picture.extent.height)
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        artist.render(picture, toBitmap: &bytes, rowBytes: width * 4, bounds: picture.extent, format: .RGBA8, colorSpace: colours)
        return bytes
    }

    private func shelf(_ width: Int, _ height: Int) async throws -> CIImage {
        let opening: Float = 0.40
        see(.shelf, opening: opening, aside: -2.45)
        // the name stands close to the camera, before anything else. The television cuts the wide picture off 1.22 times its height
        // from the middle, and has its clock in the corner above the name.
        let name = blocks.titleSign(), far: Float = 6, high = 2 * tan(opening / 2) * far
        name.place(at: Vector(high * 0.465, high * 0.02, -far), scale: high * 0.64 / 15, orientation: simd_quatf(angle: -0.10, axis: Vector(0, 1, 0)))
        name.hang(on: camera)
        defer { name.takeDown() }
        return try await picture(.all, .shelf, (width, height)).composited(over: sky((width, height)))
    }

    private func sky(_ size: (Int, Int)) -> CIImage {
        let high = CGFloat(size.1)
        return CIImage(color: .clear).applyingFilter("CILinearGradient", parameters: [
            "inputPoint0": CIVector(x: 0, y: high), "inputPoint1": CIVector(x: 0, y: high * 0.55), "inputColor0": CIColor(red: 0.18, green: 0.58, blue: 0.95), "inputColor1": CIColor(red: 0.62, green: 0.87, blue: 1),
        ]).cropped(to: CGRect(x: 0, y: 0, width: size.0, height: size.1))
    }

    private func see(_ pose: Pose, opening: Float, aside: Float = 0) {
        blocks.show(maze: pose.maze, climbing: false)
        camera.components.set(PerspectiveCameraComponent(near: 0.3, far: 500, fieldOfViewInDegrees: opening * 180 / .pi))
        // to the side without turning, so that a wide picture has room for the name
        camera.look(at: pose.to, from: pose.from, relativeTo: nil)
        camera.position += camera.orientation.act(Vector(-aside, 0, 0))
    }

    private func take(_ pose: Pose, _ part: Part) {
        var sight = Sight()
        sight.way = pose.way
        sight.nose = pose.way.length
        sight.end = max(0, pose.way.length - pose.long)
        sight.seconds = 0.2
        // its eyes are large
        sight.flash = 0.8
        sight.baits = [.init(id: 3, at: pose.bait, age: 5)]
        blocks.draw(sight, for: 0)
        blocks.pose(world: part != .snake, snake: part != .world, mountain: pose.mountain, head: pose.head, apple: pose.apple)
    }

    /// Larger than it has to be, for smooth edges
    private func picture(_ part: Part, _ pose: Pose, _ size: (Int, Int)) async throws -> CIImage {
        take(pose, part)
        let times = size.0 > 2400 ? 2 : 3, width = size.0 * times, height = size.1 * times
        let kind = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm_srgb, width: width, height: height, mipmapped: false)
        kind.usage = [.renderTarget, .shaderRead]
        kind.storageMode = .shared
        let texture = MTLCreateSystemDefaultDevice()!.makeTexture(descriptor: kind)!
        let output = try RealityRenderer.CameraOutput(.singleProjection(colorTexture: texture))
        // the first ones only get everything ready
        for _ in 0..<12 {
            await withCheckedContinuation { next in
                do { try renderer.updateAndRender(deltaTime: 0, cameraOutput: output, onComplete: { _ in next.resume() }) } catch { next.resume() }
            }
        }
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        texture.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        let layout = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let whole = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: colours, bitmapInfo: layout)!.makeImage()!
        let small = CGContext(data: nil, width: size.0, height: size.1, bitsPerComponent: 8, bytesPerRow: 0, space: colours, bitmapInfo: layout)!
        small.interpolationQuality = .high
        small.draw(whole, in: CGRect(x: 0, y: 0, width: size.0, height: size.1))
        return CIImage(cgImage: small.makeImage()!)
    }

    private func save(_ picture: CIImage, _ file: URL) throws {
        if file.pathExtension == "jpg" {
            try artist.writeJPEGRepresentation(of: picture, to: file, colorSpace: colours, options: [CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.9])
        } else {
            try artist.writePNGRepresentation(of: picture, to: file, format: .RGBA8, colorSpace: colours)
        }
        print(file.lastPathComponent, Int(picture.extent.width), Int(picture.extent.height))
    }
}
#endif
