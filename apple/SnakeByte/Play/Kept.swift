import Foundation
import SnakeByteKit

/// What stays when the app is closed: on this device, and in iCloud if the app may use it. Both hold the same, and wherever
/// they differ, `merged` knows what to do.
@MainActor final class Kept {
    /// Something came from another device.
    var hasNews: () -> Void = {}

    private let local = UserDefaults.standard
    private let cloud: NSUbiquitousKeyValueStore?
    private var observer: (any NSObjectProtocol)?

    init() {
        cloud = Online.isOn ? .default : nil
        guard let cloud else { return }
        observer = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: cloud, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.hasNews() }
        }
        cloud.synchronize()
    }

    /// What this device and the others know together
    func load<Value: Shared>(_ name: String) -> Value? {
        let here: Value? = decode(local.data(forKey: Kept.key(name))), there: Value? = decode(cloud?.data(forKey: name))
        guard let here, let there else { return here ?? there }
        return here.merged(with: there)
    }

    /// Keeps it, together with what the others have written since then. Returns all of it.
    @discardableResult func save<Value: Shared>(_ value: Value, _ name: String) -> Value {
        let there: Value? = decode(cloud?.data(forKey: name)), all = there.map(value.merged) ?? value
        guard let data = try? Kept.encoder.encode(all) else { return all }
        local.set(data, forKey: Kept.key(name))
        if let cloud, all != there { cloud.set(data, forKey: name) }
        return all
    }

    /// What is only for this device
    static func here<Value: Decodable>(_ name: String) -> Value? {
        UserDefaults.standard.data(forKey: key(name)).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    static func keepHere<Value: Encodable>(_ value: Value, _ name: String) {
        if let data = try? encoder.encode(value) { UserDefaults.standard.set(data, forKey: key(name)) }
    }

    /// The app may be gone in a moment.
    func hurry() { cloud?.synchronize() }

    private func decode<Value: Decodable>(_ data: Data?) -> Value? {
        data.flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    /// The same words for the same thing, on all devices
    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return encoder
    }()

    /// Tests can have a drawer of their own.
    private static func key(_ name: String) -> String {
        #if DEBUG
        (UserDefaults.standard.string(forKey: "drawer") ?? "") + name
        #else
        name
        #endif
    }
}

/// iCloud and Game Center need a team at Apple, and the app has to be told that it has one. See the readme.
enum Online {
    static let isOn = Bundle.main.object(forInfoDictionaryKey: "SnakeByteOnline") as? String == "YES"
}
