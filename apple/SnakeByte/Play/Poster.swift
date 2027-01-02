#if DEBUG && os(macOS)
import AppKit
import ImageIO
import RealityKit
import SnakeByteArt
import SnakeByteKit
import SwiftUI
import UniformTypeIdentifiers
import simd

/// Paints the pictures for the App Store with the game itself: `-posters jobs.json`. Each job is a moment of a climb as another
/// device would show it, with a few words above it. With scenes, it is a film, see `film`. See tools/store.
@MainActor final class Poster {
    static let jobs = UserDefaults.standard.string(forKey: "posters")

    /// What the picture is for. The signs are not the same on all of them.
    enum Device: String, Decodable { case phone, pad, mac, tv }

    static var device = Device.mac
    static var hasPause: Bool { jobs != nil && (device == .phone || device == .pad) }

    struct Scene: Decodable {
        /// A maze of the climb, so many seconds after this many apples were eaten. When all of them are, the gate is open.
        var maze: Int?, eaten: Int?, after: Double?
        /// The title without its menu, or the roof after so many seconds
        var title: Bool?, roof: Double?
        /// How much of the opening of its camera is left there, and how much higher it looks
        var lens: Double?, up: Double?
        /// So much higher is the camera, and the snake should be in this part of the picture: left, top, right, bottom
        var eye: Double?, within: [Float]?
        /// Two who play in this way in that maze, and the one of the blue one
        var duel: String?, other: Int?, seed: Int?
    }

    struct Job: Decodable {
        var file: String
        var device: Device
        /// In points, and how many pixels make one
        var size: [Double], scale: Double
        /// What the system keeps free at the top, the left, the bottom and the right
        var free: [Double]?
        /// Above the game, one below the other, and how high the place for them is. A small line goes to the bottom.
        var words: [String]?, high: Double?, note: String?
        var language: String?
        /// Without one, the words are on a photo or on nothing.
        var scene: Scene?
        var photo: Photo?
        /// A film instead of a picture, with this music from this second of it on
        var takes: [Take]?, tune: Sound.Tune?, from: Double?
    }

    /// A part of a film
    struct Take: Decodable {
        var seconds: Double, scene: Scene, words: [String]?, note: String?
        /// Where the photos of a simulator are, one for each picture of the film. What one hears is still from here.
        var photos: String?, part: [Double]?
    }

    /// Of a simulator, and which part of it is wanted, from 0 to 1: the left, the top and how much of its width and height
    struct Photo: Decodable { var file: String, part: [Double] }

    let play = Play()
    private let journey = Journey()
    private let letters: BlockWorld
    private let pen: RealityRenderer, eye = Entity(), paper = Entity()
    /// Who paints the game
    private var painters: [ObjectIdentifier: RealityRenderer] = [:]

    static func paint(_ file: String) async throws {
        // without a window the system would let it sleep, or end it
        let busy = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .latencyCritical], reason: "It paints")
        defer { ProcessInfo.processInfo.endActivity(busy) }
        let jobs = try JSONDecoder().decode([Job].self, from: Data(contentsOf: URL(filePath: file))), poster = try await Poster()
        for job in jobs {
            let begin = Date.now
            if job.takes == nil { try await poster.paint(job) } else { try await poster.film(job) }
            print(URL(filePath: job.file).lastPathComponent, String(format: "%.1f s", -begin.timeIntervalSinceNow))
        }
    }

    private init() async throws {
        await play.load()
        letters = play.stage.blocks!
        pen = try RealityRenderer()
        pen.entities.append(paper)
        paper.addChild(eye)
        paper.components.set(letters.tones)
        pen.activeCamera = eye
        pen.cameraSettings.colorBackground = .color(CGColor(gray: 0, alpha: 0))
    }

    private func paint(_ job: Job) async throws {
        Poster.device = job.device
        let sheet = Poster.sheet(job.width, job.height), words = try await write(job)
        if let scene = job.scene {
            try await show(scene, job)
            if scene.roof != nil { showStars(scene, job, around: words) }
            try await paint(scene, job, on: sheet)
        }
        if let photo = job.photo { try paint(photo, on: sheet) }
        if let note = job.note { paint(note, job, on: sheet) }
        if let words { paint(words: words, on: sheet) }
        try Poster.save(sheet.makeImage()!, URL(filePath: job.file))
    }

    static func sheet(_ width: Int, _ height: Int, _ colours: CFString = CGColorSpace.sRGB) -> CGContext {
        let layout = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let sheet = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpace(name: colours)!, bitmapInfo: layout)!
        sheet.interpolationQuality = .high
        return sheet
    }

    // MARK: The game

    private func plan(_ job: Job) -> Plan {
        Plan(job.screen, job.insets, unit: job.unit, lines: play.titleLines, duel: play.match?.mode, isTelevision: job.device == .tv)
    }

    /// The game is on a smaller screen below the words, and its world goes on behind them.
    private func fit(_ scene: Scene, _ job: Job) {
        let size = job.all, plan = plan(job)
        /// The same place for the maze, when the picture goes up behind the words
        func raised(_ on: Cover) -> Cover {
            let share = Float(job.screen.height / size.height), above = Float(job.above / size.height)
            var cover = Cover(top: above + on.top * share, bottom: on.bottom * share, left: on.left, right: on.right)
            cover.signs = on.signs.y > 0 ? SIMD2(on.signs.x, above + on.signs.y * share) : .zero
            return cover
        }
        if scene.title != nil {
            // all of the picture, and no menu in it
            play.stage.fit(Plan(size, job.insets, unit: GameView.unit(size), lines: 5))
        } else if plan.hasHalves {
            for (i, stage) in [play.stage, play.second].enumerated() { stage?.fit(aspect: plan.halves[i].width / size.height, raised(plan.covered(half: i))) }
        } else {
            play.stage.fit(aspect: size.width / size.height, raised(plan.covered))
        }
    }

    /// `isNew`: the painters have not seen this scene yet, and get everything ready first.
    func paint(_ scene: Scene, _ job: Job, isNew: Bool = true, on sheet: CGContext) async throws {
        let plan = plan(job)
        if plan.hasHalves {
            for (stage, place) in zip([play.stage, play.second!], plan.halves) {
                let at = CGRect(x: (place.minX * job.scale).rounded(), y: 0, width: (place.width * job.scale).rounded(), height: Double(sheet.height))
                sheet.draw(try await picture(of: stage, Int(at.width), Int(at.height), isNew: isNew), in: at)
            }
        } else {
            if scene.lens != nil { play.stage.see(lens(scene, play.stage.shot)) }
            // there are words where the name of the game would be
            if scene.title != nil { play.stage.showTitle(false, seconds: 0) }
            sheet.draw(try await picture(of: play.stage, sheet.width, sheet.height, isNew: isNew), in: CGRect(x: 0, y: 0, width: sheet.width, height: sheet.height))
        }
        // what the game says on the title and on the roof would be in the way of the words
        guard scene.title == nil, scene.roof == nil || job.words == nil else { return }
        let signs = ZStack {
            if plan.hasHalves { HalvesView(plan: plan) } else { Signs(plan: plan).padding(plan.insets) }
        }
        let renderer = ImageRenderer(content: signs.environment(play).environment(\.isStill, true).environment(\.language, job.language.map(Locale.init(identifier:))).frame(width: job.screen.width, height: job.screen.height))
        renderer.scale = job.scale
        if let image = renderer.cgImage { sheet.draw(image, in: CGRect(x: 0, y: 0, width: Double(sheet.width), height: job.screen.height * job.scale)) }
    }

    /// A line at the bottom that is not in the way. Where there is a button in the corner, it stays beside that.
    func paint(_ note: String, _ job: Job, on sheet: CGContext) {
        let unit = job.device == .tv ? 1.5 : GameView.unit(job.all), isNarrow = job.all.width < 500
        let renderer = ImageRenderer(content: Sign(verbatim: note, size: isNarrow ? 11 : 12)
            .padding(.horizontal, 10 * unit).padding(.vertical, 7 * unit)
            .background(.black.opacity(0.5), in: .rect(cornerRadius: 4 * unit))
            .environment(\.unit, unit).environment(\.isOnPlate, true))
        renderer.scale = job.scale
        guard let image = renderer.cgImage else { return }
        let button = Poster.hasPause ? Int(64 * job.scale) : 0, isBeside = (sheet.width + image.width) / 2 > sheet.width - button
        let x = ((isBeside ? sheet.width - button : sheet.width) - image.width) / 2
        sheet.draw(image, in: CGRect(x: x, y: Int(max(job.free?[2] ?? 0, 8 * unit) * job.scale), width: image.width, height: image.height))
    }

    func paint(_ photo: Photo, on sheet: CGContext) throws {
        guard let source = CGImageSourceCreateWithURL(URL(filePath: photo.file) as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw CocoaError(.fileReadCorruptFile) }
        let wide = Double(image.width), high = Double(image.height), part = photo.part
        let cut = image.cropping(to: CGRect(x: part[0] * wide, y: part[1] * high, width: part[2] * wide, height: part[3] * high))!
        sheet.draw(cut, in: CGRect(x: 0, y: 0, width: sheet.width, height: sheet.height))
    }

    /// Goes to this moment, and lets the last seconds before it pass as in the game. A film shows so many seconds from there on.
    func show(_ scene: Scene, _ job: Job, seconds: Double = 0) async throws {
        let before = 3.0
        func fit() { self.fit(scene, job) }
        if scene.title == true {
            fit()
            await play.pose(bestOnTitle(scene, seconds: seconds))
            await play.pass(0, fit)
        } else if let age = scene.roof {
            await play.poseOnRoof()
            await play.pass(age, fit)
        } else if let mode = scene.duel.flatMap(Match.Mode.init) {
            UserDefaults.standard.register(defaults: ["duel": mode.rawValue, "other": scene.other ?? 0, "seed": String(scene.seed ?? 1)])
            play.pose(duel: mode, maze: scene.maze ?? 1)
            while play.match?.isReady != true || play.isDark {
                play.frame(1 / 60)
                try await Task.sleep(for: .milliseconds(4))
            }
            await play.pass(scene.after ?? 8, fit)
        } else if let maze = scene.maze, let mark = journey.mark(maze: maze, eaten: scene.eaten ?? 0, after: scene.after ?? 0, before: before) {
            await play.pose(mark.climb, mark.pilot, at: mark.now)
            await play.pass(mark.left, fit)
        }
    }

    /// The snake goes its own ways on the title. Of many of them, this is a moment when it comes near and one sees its face, and all of
    /// it, and an apple before it. In a film it has to stay there for a while.
    private func bestOnTitle(_ scene: Scene, seconds: Double) -> Wanderer {
        let aspect = play.stage.rig.aspect, part = scene.within ?? [0.06, -9, 0.94, 0.93]
        func value(_ wanderer: Wanderer) -> Float {
            let trail = wanderer.trail, shot = lens(scene, Camera.title(seconds: wanderer.seconds, aspect: aspect, menu: play.stage.menuTop))
            let nose = trail.place(trail.nose), way = shot.eye - nose.at, far = simd_length(way)
            let body = (0...8).map { shot.place(of: trail.place(trail.nose - Float($0)).at, aspect: aspect) }
            let seen = body.count { part[0]...part[2] ~= $0.x && part[1]...part[3] ~= $0.y }, wide = body.map(\.x).max()! - body.map(\.x).min()!
            let apple = wanderer.apples.map { simd_distance(World.middle($0.cell), nose.at + nose.forward * 2.5) }.min() ?? 9
            // nothing hides it, and the mountain is not at the edge
            let hides = wanderer.apples.contains { apple in
                let at = World.middle(apple.cell), seen = shot.place(of: at, aspect: aspect)
                return simd_distance(at, shot.eye) < far + 3 && body.contains { abs($0.x - seen.x) * aspect < 0.07 && abs($0.y - seen.y) < 0.07 }
            }
            let castle = shot.place(of: Vector(14, 20, -150), aspect: aspect).x, aside = max(0, abs(castle - 0.5) - 0.12)
            return (hides ? -1 : 0) - 6 * aside + 2 * simd_dot(nose.forward, way / far) + (scene.within == nil && seconds == 0 ? 1.5 : 8) * Float(seen) / 9 + min(3.5 * wide, 0.9) - 0.12 * far - 0.15 * min(apple, 4)
        }
        var best: (value: Float, wanderer: Wanderer)?
        for seed in 1...80 {
            var wanderer = Wanderer(seed: UInt64(seed)), moments: [(value: Float, wanderer: Wanderer)] = []
            while wanderer.seconds < 45 {
                // as the game does it
                for _ in 0..<15 { wanderer.stay(in: play.stage.meadow); wanderer.frame(1 / 60) }
                if wanderer.seconds > 4 { moments.append((value(wanderer), wanderer)) }
            }
            let length = Int(seconds * 4) + 1
            for i in moments.indices.dropLast(length - 1) {
                let value = moments[i..<i + length].map(\.value).min()!
                if value > best?.value ?? -.infinity { best = (value, moments[i].wanderer) }
            }
        }
        return best!.wanderer
    }

    /// The camera a little nearer, or looking somewhat higher
    /// A star between two letters would look like a dot that belongs to them.
    private func showStars(_ scene: Scene, _ job: Job, around words: CGImage?) {
        let wide = job.width / 16, high = job.height / 16, small = Poster.sheet(wide, high), row = small.bytesPerRow
        if let words { small.draw(words, in: CGRect(x: 0, y: 0, width: wide, height: high)) }
        guard let data = small.data?.assumingMemoryBound(to: UInt8.self) else { return }
        // from the first letter to the last one, and a little more, at every height
        let filled = (0..<high).map { y in (0..<wide).filter { data[y * row + $0 * 4 + 3] > 0 } }
        let taken = filled.indices.compactMap { y in filled[y].first.map { (y: y - 2...y + 2, x: $0 - 2...filled[y].last! + 2) } }
        let shot = lens(scene, play.stage.shot), aspect = Float(wide) / Float(high)
        play.stage.blocks?.showStars { star in
            let at = shot.place(of: star, aspect: aspect)
            guard 0...1 ~= at.x, 0...1 ~= at.y else { return true }
            return !taken.contains { $0.x ~= Int(at.x * Float(wide)) && $0.y ~= Int(at.y * Float(high)) }
        }
    }

    private func lens(_ scene: Scene, _ shot: Shot) -> Shot {
        let eye = Vector(0, Float(scene.eye ?? 0), 0)
        return Shot(eye: shot.eye + eye, target: shot.target + eye + Vector(0, Float(scene.up ?? 0), 0), opening: shot.opening * Float(scene.lens ?? 1))
    }

    // MARK: Words

    private static let colours: [(UInt32, UInt32)] = [(0xffffff, 0xb9c4dc), (0xffd84a, 0xe09a1c)]
    /// Between two words in the same row
    private static let space: Float = 4.2

    /// The words of this picture, on nothing
    func write(_ job: Job) async throws -> CGImage? {
        guard let words = job.words, !words.isEmpty else { return nil }
        let size = job.all, side = max(0.045 * size.width, job.insets.leading, job.insets.trailing)
        // the edges of the letters need a little room
        let place = CGRect(x: side, y: job.insets.top, width: size.width - 2 * side, height: job.above).insetBy(dx: 0, dy: 0.07 * job.above)
        return try await write(words, in: place, of: size, job.width, job.height)
    }

    /// `share`: how much of them there is already, when they have only just come
    func paint(words: CGImage, _ share: Double = 1, on sheet: CGContext) {
        let wide = Double(sheet.width), high = Double(sheet.height), grown = 0.94 + 0.06 * share
        sheet.saveGState()
        sheet.setAlpha(share)
        sheet.setShadow(offset: CGSize(width: 0, height: -0.006 * high), blur: 0.012 * high, color: CGColor(gray: 0, alpha: 0.35))
        // they are at the top, and grow there
        sheet.draw(words, in: CGRect(x: (1 - grown) * wide / 2, y: 0.9 * (1 - grown) * high, width: grown * wide, height: grown * high))
        sheet.restoreGState()
    }

    /// As large as they can be in this part of a picture, and the last of them in another colour. In a wide place they are beside each
    /// other, and otherwise below each other.
    private func write(_ words: [String], in place: CGRect, of size: CGSize, _ width: Int, _ height: Int) async throws -> CGImage {
        let isWide = place.width > 6 * place.height, parts = words.enumerated().map { (text: $1, wide: BlockThings.width($1), colour: Poster.colours[$0 == words.count - 1 ? 1 : 0]) }
        let areHigh = isWide ? [words.contains(where: Poster.isHigh)] : words.map(Poster.isHigh)
        // an accent needs room above its letter
        let steps = areHigh.enumerated().map { $0 == 0 ? 0 : 7.5 + ($1 ? 1.5 : 0) } as [Float], middles = steps.indices.map { i in -steps[0...i].reduce(0, +) }
        let top: Float = 3.5 + (areHigh[0] ? 2.4 : 0), bottom = middles.last! - 4.1, middle = (top + bottom) / 2
        let all = parts.map(\.wide).reduce(0, +) + Poster.space * Float(parts.count - 1), widest = isWide ? all : parts.map(\.wide).max()!
        var left = -all / 2
        let sign = letters.sign(parts.enumerated().map { i, part in
            defer { left += part.wide + Poster.space }
            return .init(text: part.text, colour: part.colour.0, side: part.colour.1, aside: isWide ? left + part.wide / 2 : 0, high: middles[isWide ? 0 : i] - middle)
        }, size: 1)
        let opening: Float = 0.5, far: Float = 24, high = 2 * tan(opening / 2) * far, unit = Float(size.height) / high
        // rows of a usual length are all of the same size
        let scale = min(Float(place.width) / unit / max(isWide ? 118 : 61, widest + 1), Float(place.height) / unit / (top - bottom))
        eye.components.set(PerspectiveCameraComponent(near: 0.3, far: 100, fieldOfViewInDegrees: opening * 180 / .pi))
        sign.place(at: Vector(Float(place.midX - size.width / 2) / unit, Float(size.height / 2 - place.midY) / unit, -far), scale: scale, orientation: simd_quatf(angle: 0, axis: Vector(0, 1, 0)))
        sign.hang(on: eye)
        defer { sign.takeDown() }
        return try await Poster.picture(pen, width, height, isSolid: false)
    }

    private static func isHigh(_ text: String) -> Bool { text.decomposedStringWithCanonicalMapping.unicodeScalars.contains { (0x300...0x30c).contains($0.value) } }

    // MARK: Pictures

    private func picture(of stage: Stage, _ width: Int, _ height: Int, isNew: Bool) async throws -> CGImage {
        let painter: RealityRenderer
        if !isNew, let known = painters[ObjectIdentifier(stage)] { painter = known } else {
            painter = try RealityRenderer()
            painter.entities.append(stage.root)
            painter.activeCamera = stage.camera
            painter.cameraSettings.colorBackground = .color(.black)
            painters[ObjectIdentifier(stage)] = painter
        }
        return try await Poster.picture(painter, width, height, isSolid: true, times: isNew ? 8 : 1)
    }

    /// Painted twice as large, for smooth edges. The first ones only get everything ready.
    private static func picture(_ renderer: RealityRenderer, _ width: Int, _ height: Int, isSolid: Bool, times: Int = 8) async throws -> CGImage {
        let wide = width * 2, tall = height * 2
        let kind = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm_srgb, width: wide, height: tall, mipmapped: false)
        kind.usage = [.renderTarget, .shaderRead]
        kind.storageMode = .shared
        let texture = MTLCreateSystemDefaultDevice()!.makeTexture(descriptor: kind)!
        let output = try RealityRenderer.CameraOutput(.singleProjection(colorTexture: texture))
        for _ in 0..<times {
            await withCheckedContinuation { next in
                do { try renderer.updateAndRender(deltaTime: 0, cameraOutput: output, onComplete: { _ in next.resume() }) } catch { next.resume() }
            }
        }
        var bytes = [UInt8](repeating: 0, count: wide * tall * 4)
        texture.getBytes(&bytes, bytesPerRow: wide * 4, from: MTLRegionMake2D(0, 0, wide, tall), mipmapLevel: 0)
        let layout = (isSolid ? CGImageAlphaInfo.noneSkipFirst : .premultipliedFirst).rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        return CGContext(data: &bytes, width: wide, height: tall, bitsPerComponent: 8, bytesPerRow: wide * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: layout)!.makeImage()!
    }

    static func save(_ picture: CGImage, _ file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let isPhoto = file.pathExtension == "jpg", target = CGImageDestinationCreateWithURL(file as CFURL, (isPhoto ? UTType.jpeg : .png).identifier as CFString, 1, nil)!
        // the store does not want a picture that could be seen through
        let solid = CGContext(data: nil, width: picture.width, height: picture.height, bitsPerComponent: 8, bytesPerRow: 0, space: picture.colorSpace!, bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        solid.draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
        CGImageDestinationAddImage(target, solid.makeImage()!, isPhoto ? [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary : nil)
        CGImageDestinationFinalize(target)
    }
}

extension Poster.Job {
    var all: CGSize { CGSize(width: size[0], height: size[1]) }
    var width: Int { Int((size[0] * scale).rounded()) }
    var height: Int { Int((size[1] * scale).rounded()) }
    var insets: EdgeInsets { free.map { EdgeInsets(top: $0[0], leading: $0[1], bottom: $0[2], trailing: $0[3]) } ?? EdgeInsets() }
    /// The place for the words
    var above: Double { words == nil ? 0 : high ?? 0 }
    /// The place for the game
    var screen: CGSize { CGSize(width: size[0], height: size[1] - above) }
    /// See `GameView.unit`
    var unit: CGFloat {
        device == .tv ? 1.5 : GameView.unit(CGSize(width: screen.width - insets.leading - insets.trailing, height: screen.height - insets.top - insets.bottom))
    }
}
#endif
