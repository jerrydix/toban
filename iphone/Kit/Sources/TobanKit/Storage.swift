import Foundation
import Security

/// Keeps something on the device until the next time the app is opened.
@MainActor
public protocol Storage {
    func read() -> Data?
    func write(_ data: Data?)
}

/// For secrets: iOS encrypts it, and leaves it out of backups.
public struct KeychainStorage: Storage {
    private let place: [CFString: Any]

    public init(service: String, name: String) {
        place = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: name,
        ]
    }

    public func read() -> Data? {
        var found: CFTypeRef?
        let query = place.merging([kSecReturnData: true]) { $1 }
        return SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess ? found as? Data : nil
    }

    public func write(_ data: Data?) {
        SecItemDelete(place as CFDictionary)
        guard let data else { return }
        let item = place.merging([
            kSecValueData: data,
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]) { $1 }
        SecItemAdd(item as CFDictionary, nil)
    }
}

/// For copies of what the server has.
public struct DefaultsStorage: Storage {
    private let key: String

    public init(key: String) {
        self.key = key
    }

    public func read() -> Data? { UserDefaults.standard.data(forKey: key) }
    public func write(_ data: Data?) { UserDefaults.standard.set(data, forKey: key) }
}

public final class MemoryStorage: Storage {
    private var data: Data?
    public init() {}
    public func read() -> Data? { data }
    public func write(_ data: Data?) { self.data = data }
}
