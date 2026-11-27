import Foundation
import Security
import CryptoKit
import LocalAuthentication

/// Stores a hash of the app passcode in the Keychain and handles Face ID / Touch ID.
enum PasscodeManager {
    static let length = 4

    private static let service = "BackgroundRecorder.passcode"
    private static let account = "app-passcode"
    private static let salt = "bvr.passcode.v1:"

    static var hasPasscode: Bool { storedHash() != nil }

    static func set(_ code: String) {
        removePasscode()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            kSecValueData as String: hash(code),
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    static func verify(_ code: String) -> Bool {
        storedHash() == hash(code)
    }

    static func removePasscode() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }

    private static func storedHash() -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    private static func hash(_ code: String) -> Data {
        Data(SHA256.hash(data: Data((salt + code).utf8)))
    }

    // MARK: - Biometrics

    /// SF Symbol for the device's biometric sensor, or nil if none is set up.
    static var biometricSymbol: String? {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return nil }
        switch context.biometryType {
        case .faceID: return "faceid"
        case .touchID: return "touchid"
        case .none: return nil
        default: return "lock.shield"
        }
    }

    static var biometricName: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .touchID: return "Touch ID"
        case .faceID: return "Face ID"
        default: return "Face ID / Touch ID"
        }
    }

    static func authenticateWithBiometrics() async -> Bool {
        let context = LAContext()
        context.localizedFallbackTitle = "Enter Passcode"
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return false }
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                                                    localizedReason: "Unlock your recordings")
        } catch {
            return false
        }
    }
}
