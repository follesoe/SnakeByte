import Foundation
import Metal
import RealityKit
import SnakeByteArt
import SnakeByteKit
import simd

/// A world of blocks in the sun: a mountain with a maze on each terrace, from the meadow at its foot to the castle at the top.
@MainActor final class BlockWorld {
    let root = Entity()
    let bloom = BloomOptionsComponent(strength: 0.35, threshold: 1.2, blurRadius: 6)
    let tones = ToneMappingComponent(exposure: 0)
    let bits: Bits = {
        let colours = [0xf0303a, 0x35c23f, 0xffd23c, 0xffffff, 0x3478ff].map { Colour($0) }
        return Bits(
            .generateBox(size: 1), falling: colours.map { PhysicallyBasedMaterial.plain($0, roughness: 1) },
            burning: colours.map { PhysicallyBasedMaterial.plain(.black, light: $0, brightness: 3.5) })
    }()

    private static let sunlight: Float = 1700

    /// A terrace, and what goes up and down on it
    private struct Built {
        let entity = Entity()
        /// All that stands on its ground
        let grown = Entity()
        var waves: [Entity] = [], floats: Entity?, drift: Float = 0

        init() { entity.addChild(grown) }

        /// From 0, where there is only the ground, to 1
        @MainActor func grow(_ size: Float) {
            grown.isEnabled = size > 0.01
            grown.scale = Vector(1, max(0.01, size), 1)
        }
    }

    /// The meshes of a terrace, for any number of them
    private struct Parts {
        var ground: [MeshResource] = [], grown: [MeshResource] = [], lamps: MeshResource?, waves: [MeshResource] = [], floats: MeshResource?
        var drift: Float = 0, isLava = false

        @MainActor init(_ floor: BlockFloor) {
            func mesh(_ boxes: Boxes) -> MeshResource? { boxes.shape.isEmpty ? nil : .make(boxes.shape) }
            ground = [mesh(floor.ground)].compactMap(\.self)
            grown = [mesh(floor.walls), mesh(floor.scenery)].compactMap(\.self)
            lamps = mesh(floor.lamps)
            waves = floor.waves.compactMap(mesh)
            floats = mesh(floor.floats)
            (drift, isLava) = (floor.drift, floor.isLava)
        }
    }

    /// A terrace becomes another one: what stands on the first one sinks into the ground, and then the second one grows.
    private struct Turn {
        let from: Built, to: Built
        /// What was below the maze that the snake has left. It is seen until the camera is further up.
        var last: Built?
        var age: Float = 0
        static let half: Float = 0.26
    }

    private var paint = PhysicallyBasedMaterial(), lamp = PhysicallyBasedMaterial(), wet = PhysicallyBasedMaterial()
    /// The apples shine more where it is dark.
    private var ripe = PhysicallyBasedMaterial(), bright = PhysicallyBasedMaterial()
    private var built: [Int: Built] = [:]
    private var here: Built?, below: Built?
    private var above = Built(), under = Built()
    private var turns: [Turn] = []
    /// Where there is height to spare one sees much of the terraces above and below the maze, so there are gardens. One of them
    /// becomes the next maze when the snake gets there, and the maze that it has left becomes one.
    var hasGardens = false {
        didSet {
            guard hasGardens != oldValue, !isEmpty else { return }
            turn(for: .infinity)
            fill()
        }
    }
    /// The empty terraces that were made, by their names
    private var empty: [String: Parts] = [:]
    private var maze = 1
    private let coat: Coat
    private var snake: BlockSnake!
    /// The one of the second player, when both are in this maze
    private var rival: BlockSnake?
    private var apples: [Entity] = []
    var applesShown: Int { apples.count { $0.isEnabled } }
    private let bars = (entrance: Entity(), exit: Entity())
    private let arrow = Entity()
    /// What shows that the way out is open or shut
    private let carpet = Entity(), signals = (shut: Entity(), open: Entity())
    private var chevrons: [Entity] = [], carpetRows = 0
    private let sun = Entity(), daylight = Entity()
    /// How bright the snakes make it around them
    private var lantern: Float = 0
    private var skies: [EnvironmentResource] = []
    private var domes: [Entity] = []
    private var clouds: [Entity] = []
    private let mountain = Entity(), night = Entity(), cave = Entity()
    private var stars: Crowd?

    init(_ coat: Coat = .green) { self.coat = coat }

    // MARK: Making

    /// Whatever has to be there before the first picture
    func prepare(like other: BlockWorld? = nil) async {
        if let other {
            (paint, lamp, wet, skies) = (other.paint, other.lamp, other.wet, other.skies)
        } else {
            await makePaint()
        }
        await makeLights()
        snake = BlockSnake(coat, paint, lamp)
        root.addChild(snake.root)
        makeApples()
        makeDoors()
        if !Model.isOnTable { await makeSky() }
    }

    private func makePaint() async {
        let colours = await Task.detached { Boxes.colours }.value
        let picture = try! await TextureResource(image: colours.image(), options: .init(semantic: .color, mipmapsMode: .none))
        let sampler = MTLSamplerDescriptor()
        sampler.minFilter = .nearest
        sampler.magFilter = .nearest
        let texture = MaterialParameters.Texture(picture, sampler: .init(sampler))
        paint.baseColor = .init(tint: .white, texture: texture)
        paint.roughness = 1.0
        paint.specular = 0.1
        paint.metallic = 0.0
        wet = paint
        wet.roughness = 0.45
        wet.specular = 0.3
        lamp = paint
        lamp.emissiveColor = .init(texture: texture)
        lamp.emissiveIntensity = 1.4
    }

    private func makeLights() async {
        sun.components.set(DirectionalLightComponent(color: .white, intensity: BlockWorld.sunlight))
        throwShadows()
        sun.look(at: .zero, from: Vector(-22, 42, 13), relativeTo: nil)
        root.addChild(sun)
        for zone in BlockZone.all where skies.count < BlockZone.all.count {
            let image = Sky.light { to in
                let up = to.y, light = mix(zone.sky.low, zone.sky.high, clamp(up)) * 0.55 + Vector(repeating: 0.45) * simd_reduce_max(zone.sky.low)
                return (up > 0 ? light : mix(zone.sky.low, Vector(0.75, 0.68, 0.55), 0.5) * 0.62) * zone.daylight
            }
            skies.append(try! await EnvironmentResource(equirectangular: image))
        }
        root.addChild(daylight)
        root.components.set(ImageBasedLightReceiverComponent(imageBasedLight: daylight))
    }

    /// Whether the sun throws shadows
    var hasShadows = true { didSet { if hasShadows != oldValue { throwShadows() } } }

    private func throwShadows() {
        if hasShadows {
            sun.components.set(DirectionalLightComponent.Shadow.over(46))
        } else {
            sun.components.remove(DirectionalLightComponent.Shadow.self)
        }
    }

    private func makeApples() {
        let mesh = MeshResource.make(BlockThings.apple)
        ripe = paint
        ripe.emissiveColor = lamp.emissiveColor
        bright = ripe
        ripe.emissiveIntensity = 0.12
        bright.emissiveIntensity = 0.55
        for _ in 0..<12 {
            let apple = Entity(mesh, ripe)
            apple.isEnabled = false
            root.addChild(apple)
            apples.append(apple)
        }
    }

    private func makeDoors() {
        let door = World.x(Float(Maze.door)), mesh = MeshResource.make(BlockThings.gate)
        for (bars, row) in [(bars.entrance, Maze.height), (bars.exit, 1)] {
            bars.components.set(ModelComponent(mesh: mesh, materials: [paint]))
            bars.position = Vector(door, 0, World.z(Float(row)))
            root.addChild(bars)
        }
        arrow.components.set(ModelComponent(mesh: .make(BlockThings.arrow), materials: [lamp]))
        root.addChild(arrow)
        for (signal, isOpen) in [(signals.shut, false), (signals.open, true)] {
            signal.components.set(ModelComponent(mesh: .make(BlockThings.signals(isOpen: isOpen)), materials: [lamp]))
            signal.position = Vector(door, 0, World.z(1))
            root.addChild(signal)
        }
        carpet.position = Vector(door, 0, World.z(1))
        root.addChild(carpet)
        let chevron = MeshResource.make(BlockThings.chevron)
        for _ in 0..<5 {
            chevrons.append(Entity(chevron, lamp, castsShadow: false))
            root.addChild(chevrons.last!)
        }
        root.addChild(above.entity)
        root.addChild(under.entity)
    }

    private func makeSky() async {
        for zone in BlockZone.all {
            let picture = Picture(width: 4, height: 128) { _, y in
                // the horizon is a fifth of the way up
                let up = 1 - Float(y) / 127, colour = mix(zone.sky.low, zone.sky.high, smooth(up, from: 0.18, to: 0.72))
                return SIMD4(colour, 1)
            }
            let dome = Entity(.dome(radius: 300), await Glow.plain(.make(picture)), castsShadow: false)
            dome.position.y = -30
            // the haze far below
            let haze = Entity(.sheet(size: 700), UnlitMaterial(color: Colour(red: CGFloat(zone.sky.low.x), green: CGFloat(zone.sky.low.y), blue: CGFloat(zone.sky.low.z), alpha: 1)), castsShadow: false)
            haze.position.y = 12
            dome.addChild(haze)
            dome.isEnabled = false
            domes.append(dome)
            root.addChild(dome)
        }
        let shapes = await Task.detached { (0..<4).map(BlockThings.cloud) }.value.map(MeshResource.make)
        var white = paint
        white.emissiveColor = lamp.emissiveColor
        white.emissiveIntensity = 0.25
        for i in 0..<34 {
            let cloud = Entity(shapes[i % shapes.count], white, castsShadow: false)
            cloud.scale = Vector(repeating: 1.1 + 1.6 * dice(i, 2, 40))
            clouds.append(cloud)
            root.addChild(cloud)
        }
        let far = await Task.detached { BlockThings.mountain }.value
        mountain.addChild(Entity(.make(far.still), paint, castsShadow: false))
        mountain.addChild(Entity(.make(far.lamps), lamp, castsShadow: false))
        root.addChild(mountain)
        // what one sees from the top: the castle, the moon and the stars
        let castle = await Task.detached { BlockThings.castle }.value
        let near = Entity()
        near.addChild(Entity(.make(castle.still), paint, castsShadow: false))
        near.addChild(Entity(.make(castle.lamps), lamp, castsShadow: false))
        near.position = Vector(21, -4, -130)
        near.scale = Vector(repeating: 3.4)
        night.addChild(near)
        let moon = Entity(.make(BlockThings.moon), UnlitMaterial(color: Colour(light: Vector(1.5, 1.35, 1.0))), castsShadow: false)
        moon.position = Vector(36, 58, -215)
        moon.scale = Vector(repeating: 8.5)
        night.addChild(moon)
        let stars = Crowd(.generateBox(size: 1), UnlitMaterial(color: Colour(light: Vector(1.3, 1.3, 1.5))), capacity: 160, reach: 400, castsShadow: false)
        self.stars = stars
        showStars()
        night.addChild(stars.entity)
        root.addChild(night)
        // and in the cave: crystals as large as towers, far away in the dark
        let giants = await Task.detached { BlockThings.giants }.value
        cave.addChild(Entity(.make(giants), lamp, castsShadow: false))
        root.addChild(cave)
    }

    /// On a picture with words there are none between the letters.
    func showStars(where isSeen: (Vector) -> Bool = { _ in true }) {
        stars?.show((0..<160).compactMap { i in
            let around = (dice(i, 1, 50) - 0.5) * 3.4, up = 0.06 + 0.9 * dice(i, 2, 50)
            let at = Vector(sin(around) * cos(up), sin(up), -cos(around) * cos(up)) * 260
            return isSeen(at) ? simd_float4x4(at: at, scale: Vector(repeating: 0.5 + 0.9 * pow(dice(i, 3, 50), 3))) : nil
        })
    }

    private func add(_ parts: Parts, to terrace: inout Built) {
        for mesh in parts.ground { terrace.entity.addChild(Entity(mesh, paint)) }
        for mesh in parts.grown { terrace.grown.addChild(Entity(mesh, paint)) }
        if let lamps = parts.lamps { terrace.grown.addChild(Entity(lamps, lamp, castsShadow: false)) }
        for mesh in parts.waves {
            let wave = Entity(mesh, parts.isLava ? lamp : wet, castsShadow: false)
            terrace.waves.append(wave)
            terrace.entity.addChild(wave)
        }
        if let mesh = parts.floats {
            let floats = Entity(mesh, paint, castsShadow: false)
            terrace.entity.addChild(floats)
            (terrace.floats, terrace.drift) = (floats, parts.drift)
        }
    }

    private func name(zone: Int, isAbove: Bool) -> String { hasGardens ? "\(zone) \(isAbove ? "above" : "below")" : "\(zone)" }

    nonisolated private static func floor(zone: Int, isAbove: Bool, isGarden: Bool) -> BlockFloor {
        isGarden ? .garden(zone: zone, isAbove: isAbove) : .empty(zone: zone)
    }

    /// The terraces above and below this maze, before they are needed
    private func prepareEmpty(maze: Int) async {
        for (zone, isAbove) in [(BlockZone.number(of: maze + 1), true), (BlockZone.number(of: maze - 1), false)] {
            let name = name(zone: zone, isAbove: isAbove), isGarden = hasGardens
            guard empty[name] == nil else { continue }
            let floor = await Task.detached { BlockWorld.floor(zone: zone, isAbove: isAbove, isGarden: isGarden) }.value
            if empty[name] == nil { empty[name] = Parts(floor) }
        }
    }

    /// Makes this maze ready, so that it can be shown at once.
    func build(maze: Int) async {
        guard 1...Maze.count + 1 ~= maze else { return }
        if !Model.isOnTable { await prepareEmpty(maze: maze) }
        guard built[maze] == nil else { return }
        let isRoof = maze > Maze.count, zone = BlockZone.number(of: maze), before = BlockZone.number(of: maze - 1)
        async let floor = Task.detached { BlockFloor(maze: maze, zone: zone, isRoof: isRoof) }.value
        async let landing = Task.detached { BlockFloor.landing(zone: before) }.value
        async let corners = Task.detached { BlockFloor.corners(maze: maze, isRoof: isRoof) }.value
        let shade = await TextureResource.make(corners), here = await floor
        var new = Built()
        add(Parts(here), to: &new)
        add(Parts(await landing), to: &new)
        let soft = Entity(.generatePlane(width: Float(Maze.width), depth: Float(Maze.height)), Glow.cover(Colour(red: 1, green: 1, blue: 1, alpha: 0.55), shade), castsShadow: false)
        soft.position.y = 0.006
        new.entity.addChild(soft)
        if BlockZone.all[zone].isDark {
            for light in here.lights {
                let shine = Entity()
                shine.position = light * Vector(0.97, 1, 0.97) + Vector(0, 0.5, 0)
                shine.components.set(PointLightComponent(Colour(red: 1, green: 0.66, blue: 0.24, alpha: 1), 16000, reach: 7))
                new.entity.addChild(shine)
            }
        }
        built[maze] = new
    }

    // MARK: Showing

    var isEmpty: Bool { here == nil }
    /// A garden becomes a maze, or a maze a garden.
    var isTurning: Bool { !turns.isEmpty }

    func show(maze: Int, climbing: Bool) {
        turn(for: .infinity)
        below?.entity.removeFromParent()
        below = nil
        here?.entity.removeFromParent()
        if climbing, let here {
            here.entity.position = Vector(0, -World.rise, World.next)
            root.addChild(here.entity)
            below = here
        }
        here = built[maze]
        if let here {
            here.entity.position = .zero
            root.addChild(here.entity)
            here.grow(1)
        }
        self.maze = maze
        built = built.filter { maze - 1...maze + 1 ~= $0.key }
        carpetRows = BlockThings.carpetRows(maze: maze)
        carpet.components.set(ModelComponent(mesh: .make(BlockThings.carpet(rows: carpetRows)), materials: [paint]))
        light(BlockZone.number(of: maze))
        guard !Model.isOnTable else { return }
        // until the snake gets there, the terraces above and below are empty. Above the roof there is none.
        if climbing && hasGardens && above.entity.isEnabled, let here {
            // the garden above was where this maze is
            above.entity.position = .zero
            here.entity.isEnabled = false
            under.entity.position *= 2
            turns.append(Turn(from: above, to: here, last: under))
            (above, under) = (Built(), Built())
            root.addChild(above.entity)
            root.addChild(under.entity)
        }
        fill()
        above.entity.isEnabled = maze <= Maze.count
        under.entity.isEnabled = below == nil
    }

    private func fill() {
        guard !Model.isOnTable else { return }
        // The mountain gets lower while the snake climbs it. On a high title it is smaller, or its castle would be behind the name of
        // the game.
        let number = BlockZone.number(of: maze)
        mountain.position = Vector(14, -20 - Float(number) * 56 / Float(BlockZone.all.count - 1), -150)
        mountain.scale = Vector(repeating: hasGardens && number == 0 ? 0.74 : 1)
        fill(&above, zone: BlockZone.number(of: maze + 1), at: Vector(0, World.rise, -World.next), isAbove: true)
        fill(&under, zone: BlockZone.number(of: maze - 1), at: Vector(0, -World.rise, World.next), isAbove: false)
        let names = [above.entity.name, under.entity.name]
        empty = empty.filter { names.contains($0.key) }
    }

    private func fill(_ terrace: inout Built, zone: Int, at place: Vector, isAbove: Bool) {
        let name = name(zone: zone, isAbove: isAbove)
        guard terrace.entity.name != name else { return }
        let parts = empty[name] ?? Parts(BlockWorld.floor(zone: zone, isAbove: isAbove, isGarden: hasGardens)), isShown = terrace.entity.isEnabled
        empty[name] = parts
        terrace.entity.removeFromParent()
        terrace = Built()
        add(parts, to: &terrace)
        terrace.entity.name = name
        terrace.entity.position = place
        terrace.entity.isEnabled = isShown
        root.addChild(terrace.entity)
    }

    /// Goes on with the terraces that become others.
    private func turn(for time: Float) {
        for i in turns.indices {
            turns[i].age += time
            let turn = turns[i], t = turn.age / Turn.half
            turn.from.entity.isEnabled = t < 1
            turn.from.grow(1 - smooth(t))
            turn.to.entity.isEnabled = t >= 1
            turn.to.grow(smooth(t - 1))
            guard t >= 2 else { continue }
            turn.last?.entity.removeFromParent()
            turn.from.entity.removeFromParent()
            turn.from.entity.isEnabled = true
            turn.from.grow(1)
        }
        turns.removeAll { $0.age >= 2 * Turn.half }
    }

    func showRoof() {
        show(maze: Maze.count + 1, climbing: true)
    }

    private func light(_ number: Int) {
        let zone = BlockZone.all[number]
        sun.components[DirectionalLightComponent.self]?.color = Colour(light: zone.sun)
        sun.components[DirectionalLightComponent.self]?.intensity = BlockWorld.sunlight * zone.sunlight
        daylight.components.set(ImageBasedLightComponent(source: .single(skies[number]), intensityExponent: -1))
        for (i, dome) in domes.enumerated() { dome.isEnabled = i == number }
        night.isEnabled = zone.isNight
        mountain.isEnabled = !zone.isDark
        cave.isEnabled = zone.isDark && !zone.isNight
        for apple in apples { apple.paint(zone.isDark ? bright : ripe) }
        lantern = zone.isDark ? Model.light(12000) : 0
        snake.shine(lantern)
        rival?.shine(lantern)
        for cloud in clouds {
            cloud.isEnabled = !cave.isEnabled
            cloud.components.set(OpacityComponent(opacity: zone.isNight ? 0.35 : 1))
        }
    }

    // MARK: Signs

    /// A few letters that stand in the world, 6 high and around their middle
    func sign(_ text: String) -> Entity {
        Entity(.make(BlockThings.letters(text, colour: 0xffffff, side: 0xd8dcf0, under: 0x20243c, isHeavy: false)), lamp, castsShadow: false)
    }

    /// The name of the game in two rows, 26 wide and at most 15 high
    func titleSign() -> Title {
        let rows = ["SNAKE", "SUMMIT"]
        // SNAKE is as wide as it should be
        let size = 1.05 * min(1, BlockThings.width("SNAKE") / (rows.map(BlockThings.width).max() ?? 1))
        return sign([.init(text: rows[0], colour: 0x6fe04e, side: 0x2a9a3c, high: 3.81), .init(text: rows[1], colour: 0xff6a50, side: 0xc2352e, high: -3.81)], size: size)
    }

    /// One row of a sign in heavy letters, or a part of it
    struct Row {
        var text: String, colour: UInt32, side: UInt32
        /// Where its middle is
        var aside: Float = 0, high: Float
    }

    /// Heavy letters with a dark edge, which look the same in every light
    func sign(_ rows: [Row], size: Float) -> Title {
        let title = Title()
        var material = paint
        material.emissiveColor = lamp.emissiveColor
        // it shines by itself
        material.emissiveIntensity = 1.5
        material.baseColor.tint = Colour(white: 0.2, alpha: 1)
        for row in rows {
            let letters = BlockThings.letters(row.text, colour: row.colour, side: row.side, under: 0x20243c, isHeavy: true)
            for (shape, parent) in [(letters, title.letters), (BlockThings.edge(row.text, colour: 0x20243c), title.edge)] {
                let line = Entity(.make(shape), material, castsShadow: false)
                line.position = Vector(row.aside, row.high, 0) * size
                line.scale = Vector(repeating: size)
                parent.addChild(line)
            }
        }
        return title
    }

    // MARK: Every picture

    /// With a second snake in the maze, if there is one. Everything else is in the first sight.
    func draw(_ sight: Sight, with other: Sight? = nil, for time: Float) {
        // on the table there is no room for the maze below once the snake has left it
        if Model.isOnTable, let below {
            below.entity.isEnabled = sight.lightBelow > 0.02
            below.entity.components.set(OpacityComponent(opacity: sight.lightBelow))
        }
        if hasGardens, let below, sight.entrance >= 1, sight.place == .maze {
            // the gate behind the snake is shut
            turns.append(Turn(from: below, to: under))
            self.below = nil
        }
        turn(for: time)
        let grown = here?.grown.scale.y ?? 1, isThere = here?.entity.isEnabled ?? true
        for door in [bars.entrance, bars.exit, signals.shut, signals.open] { door.scale.y = isThere ? grown : 0.01 }
        for terrace in [here, below, above, under].compactMap(\.self) + turns.map(\.from) {
            for (i, wave) in terrace.waves.enumerated() { wave.position.y = 0.055 * sin(sight.seconds * 1.7 + Float(i) * 2.1) }
            terrace.floats?.position = Vector(0.5 * sin(sight.seconds * 0.9), 0.05 * sin(sight.seconds * 1.4), sin(sight.seconds * 0.6)) * Vector(terrace.drift, 1, terrace.drift)
        }
        snake.draw(sight)
        if let other {
            if rival == nil {
                rival = BlockSnake(.blue, paint, lamp)
                rival!.shine(lantern)
                root.addChild(rival!.root)
            }
            rival!.draw(other)
        }
        rival?.root.isEnabled = other != nil
        // whoever is late again and again has more and more of them in the maze
        while apples.count < sight.baits.count {
            let apple = apples[0].clone(recursive: true)
            root.addChild(apple)
            apples.append(apple)
        }
        for (i, apple) in apples.enumerated() {
            guard i < sight.baits.count else {
                apple.isEnabled = false
                continue
            }
            let bait = sight.baits[i], number = Float(bait.id % 17)
            // it falls down, and is flat for a moment
            let fall = clamp(bait.age / 0.22), high = (1 - fall * fall) * 5, flat = bait.age < 0.22 ? 0 : 0.42 * exp(-(bait.age - 0.22) * 9) * cos((bait.age - 0.22) * 24)
            let hop = bait.age < 0.8 ? 0 : max(0, sin(sight.seconds * 4.2 + number)) * 0.12
            // none before their maze is there
            apple.isEnabled = isThere
            apple.scale = Vector(1 + 0.5 * flat, 1 - flat, 1 + 0.5 * flat)
            apple.position = bait.at + Vector(0, 0.36 * (1 - flat) + high + hop, 0)
            apple.orientation = simd_quatf(angle: sight.seconds * 0.9 + number, axis: Vector(0, 1, 0))
        }
        bars.entrance.position.y = -0.8 * (1 - sight.entrance)
        bars.exit.position.y = -0.8 * (1 - sight.exit)
        drawWayOut(sight)
        for (i, cloud) in clouds.enumerated() {
            // most of them drift below, and some far behind
            let isLow = i < 20, wide: Float = isLow ? 150 : 420
            var x = dice(i, 3, 40) * wide + sight.seconds * (0.35 + 0.5 * dice(i, 4, 40))
            x = x.truncatingRemainder(dividingBy: wide) - wide / 2
            cloud.position = isLow ? Vector(x, -9 - 4 * dice(i, 5, 40), 34 - 64 * dice(i, 6, 40)) : Vector(x, 14 + 52 * dice(i, 5, 40), -130 - 90 * dice(i, 6, 40))
        }
    }

    private func drawWayOut(_ sight: Sight) {
        let open = sight.lightAbove, gate = Vector(World.x(Float(Maze.door)), 0, World.z(1))
        signals.shut.isEnabled = sight.place == .maze && open < 0.5
        signals.open.isEnabled = sight.place == .maze && open >= 0.5
        // it rolls out of the gate
        carpet.isEnabled = open > 0.02
        carpet.scale = Vector(1, 1, max(0.02, smooth(open)))
        let long = Float(carpetRows) + 0.3, run = (sight.seconds * 1.8).truncatingRemainder(dividingBy: 1)
        for (i, chevron) in chevrons.enumerated() {
            let south = Float(i) + 1 - run
            let size = smooth(min(south + 0.25, long - south) * 3) * smooth(open * 2 - 1)
            chevron.isEnabled = size > 0.05
            chevron.scale = Vector(size, 1, size)
            chevron.position = gate + Vector(0, 0.045, south)
        }
        // over the gate, and away before the snake gets there
        let nose = sight.way.place(sight.nose).at, near = simd_length(Vector(nose.x - gate.x, 0, max(0, nose.z - gate.z)))
        let size = smooth(open) * smooth((near - 2) / 2), jump = abs(sin(sight.seconds * 4.4))
        arrow.isEnabled = size > 0.02
        arrow.scale = Vector(repeating: max(0.02, size) * 1.15)
        arrow.position = gate + Vector(0, 1.5 + 0.25 * jump, 1.5 - 0.6 * jump)
        arrow.orientation = simd_quatf(angle: 0.6, axis: Vector(1, 0, 0))
    }

    #if DEBUG
    /// For the icons, after `draw`: the snake, the ground and the mountain, or only a part of them. The sun shines into its
    /// face, and its head and the apple can be larger than in the game.
    func pose(world: Bool, snake isThere: Bool, mountain aside: Float, head larger: Float, apple big: Float) {
        snake.pose(head: larger, paint)
        apples[0].scale *= big
        apples[0].position.y *= big
        if big != 1 { apples[0].orientation = simd_quatf(angle: 0.5, axis: Vector(0, 1, 0)) }
        above.entity.position = .zero
        mountain.position = Vector(aside, -9, -120)
        mountain.scale = Vector(repeating: 0.215)
        sun.look(at: .zero, from: Vector(-8, 16, 24), relativeTo: nil)
        sun.components[DirectionalLightComponent.self]?.intensity = BlockWorld.sunlight * 1.5
        snake.root.isEnabled = isThere
        for apple in apples { apple.isEnabled = apple.isEnabled && isThere }
        for thing in [above.entity, mountain] { thing.isEnabled = world }
        for other in [under.entity, bars.entrance, bars.exit, signals.shut, signals.open] + domes + clouds { other.isEnabled = false }
    }
    #endif
}
