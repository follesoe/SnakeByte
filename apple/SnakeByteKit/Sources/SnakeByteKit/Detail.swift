/// How finely the world is drawn, so that every picture is ready in time.
///
/// A television with 4K has more than eight million points, and an older Apple TV cannot light so many in a fiftieth of a
/// second. When a picture comes too late, the television waits for its next beat, the graphics chip has nothing to do
/// meanwhile and slows down, and then every picture comes too late. So there have to be some reserves. The world is drawn
/// with fewer points and made larger; signs and menus are not a part of it, and always as sharp as the screen.
///
/// The same goes for an iPhone or an iPad of some years ago. Their screens have other shapes, so there the lines only stand for as
/// many points as a picture with so many lines has on a television.
public struct Detail: Equatable, Sendable {
    /// How many lines the picture can have. All of a 4K picture are only drawn for a moment, to wake the graphics chip up: who
    /// draws them all the time has nothing left to wake it with. Even an A19 fell to half of the pictures within a minute and a half.
    public static let steps = [2160, 1800, 1440, 1260, 1080, 900, 720, 630, 540]
    /// The part of the time between two pictures that may be planned for
    static let planned = 0.82

    /// The step from which this picture is drawn
    public let step: Int
    /// Whether the sun throws shadows. They take nearly half of the time for a point.
    public let hasShadows: Bool
    public var lines: Int { Detail.steps[step] }

    /// - Parameters:
    ///   - speed: of the graphics chip, where 1 is an A12
    ///   - beat: seconds between two pictures
    ///   - isDark: in the cave and at night many lamps shine, and the shadows of the sun can hardly be seen
    ///   - hasHalves: two mazes beside each other are two pictures, each with everything that belongs to one
    ///   - screen: how many points the screen has. There is no use in more, and going down begins there.
    ///   - slower: how many steps to go down, as it was too slow all the same
    public init(speed: Double, beat: Double, isDark: Bool = false, hasHalves: Bool = false, screen: Double = .infinity, slower: Int = 0) {
        // milliseconds of an A12 at its highest clock, measured on an Apple TV 4K of 2021: for all that does not depend on the
        // lines, and for a million points
        let always = hasHalves ? 8.9 : 7.7, million = isDark || hasHalves ? 9.0 : 5.7, withoutShadows = 4.8
        let last = Detail.steps.count - 1, whole = Detail.steps.lastIndex { Detail.share(lines: $0, of: screen) == 1 } ?? 0
        func step(_ million: Double) -> Int {
            let first = Detail.steps.indices.dropFirst().first { step in
                (always + million * Detail.points(lines: Detail.steps[step]) / 1_000_000) / speed <= beat * 1000 * Detail.planned
            }
            return min(max(first ?? last, whole) + slower, last)
        }
        let fine = step(million)
        // in the sun a maze needs its shadows, and elsewhere a clear picture is worth more
        hasShadows = !(isDark || hasHalves) || Detail.steps[fine] >= 1440 || fine <= whole
        self.step = hasShadows ? fine : step(withoutShadows)
    }

    private init(step: Int, hasShadows: Bool) {
        self.step = step
        self.hasShadows = hasShadows
    }

    /// The same with more lines
    public func finer(by steps: Int) -> Detail { Detail(step: max(0, step - steps), hasShadows: hasShadows) }

    /// The part of the screen's own points in each direction, for a screen with so many of them
    public func share(of screen: Double) -> Double { Detail.share(lines: lines, of: screen) }

    private static func points(lines: Int) -> Double { Double(lines * lines) * 16 / 9 }

    private static func share(lines: Int, of screen: Double) -> Double {
        guard screen > 0 else { return 1 }
        // a little less than all of them would only make the picture soft
        let share = (points(lines: lines) / screen).squareRoot()
        return share >= 0.9 ? 1 : share
    }
}

/// Notices when most pictures come too late, and says what helps.
///
/// Once pictures are late, a graphics chip waits half of the time, and the system lets it run slower because of that. Then it
/// stays too slow, even with fewer points. More work for a moment makes the system wake it up, and after that there is
/// enough time again. Only when this does not help for long, the picture really has too many points.
public struct Pulse: Sendable {
    public enum Advice: Sendable { case wake, less }

    /// Seconds between two pictures of the screen
    public let beat: Double
    private var seconds = 0.0, all = 0, late = 0
    /// How often it was woken up, and how long it was in time since then
    private var wakes = 0, calm = 0

    public init(beat: Double) { self.beat = beat }

    /// The next picture has come after so many seconds.
    public mutating func picture(after gap: Double) -> Advice? {
        // that was no slow picture: the app was away, or the whole device had something else to do
        guard gap < 0.5 else {
            rest()
            return nil
        }
        seconds += gap
        all += 1
        if gap > 1.5 * beat { late += 1 }
        guard seconds >= 1 else { return nil }
        let isSlow = Double(late) > 0.3 * Double(all)
        (seconds, all, late) = (0, 0, 0)
        guard isSlow else {
            calm += 1
            if calm >= 10 { wakes = 0 }
            return nil
        }
        calm = 0
        wakes += 1
        guard wakes > 3 else { return .wake }
        wakes = 0
        return .less
    }

    /// Something else is to be seen, and the last pictures do not count.
    public mutating func rest() { (seconds, all, late) = (0, 0, 0) }
}
