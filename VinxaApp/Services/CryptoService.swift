// CryptoService.swift
// Zero-Knowledge End-to-End Encryption (E2EE) using CryptoKit, CommonCrypto (PBKDF2-SHA256), and Keychain.
// Produces standard 12-byte nonce + ciphertext + 16-byte tag payloads compatible with Web Crypto AES-GCM.

import CommonCrypto
import CryptoKit
import Foundation
import Security

nonisolated struct WrappedKeyBundle: Codable, Sendable {
    let salt: String       // Base64 (16 bytes)
    let wrappedKey: String // Base64 (ciphertext)
    let nonce: String      // Base64 (12 bytes)
    let tag: String        // Base64 (16 bytes)
}

nonisolated struct EncryptedPayload: Codable, Sendable {
    let nonce: String      // Base64 (12 bytes)
    let ciphertext: String // Base64
    let tag: String        // Base64 (16 bytes)
}

enum CryptoServiceError: LocalizedError {
    case invalidPIN
    case pbkdf2Failed
    case missingMasterKey
    case invalidBase64
    case keychainError(OSStatus)

    var errorDescription: String? {
        switch self {
        case .invalidPIN:             return "Sync PIN cannot be empty."
        case .pbkdf2Failed:           return "Failed to derive wrapping key."
        case .missingMasterKey:       return "E2EE Master Key is not unlocked yet."
        case .invalidBase64:          return "Corrupted encrypted payload."
        case .keychainError(let s):   return "Keychain error (\(s))."
        }
    }
}

nonisolated enum CryptoService {

    private static let keychainService = "com.Ansh.VinxaApp.e2ee"
    private static let keychainAccount = "masterKey"
    private static let pbkdf2Iterations: UInt32 = 100_000

    // MARK: - Keychain Master Key Management

    static func hasMasterKey() -> Bool {
        (try? loadMasterKey()) != nil
    }

    static func getOrCreateMasterKey() throws -> SymmetricKey {
        if let existing = try? loadMasterKey() {
            return existing
        }
        let key = SymmetricKey(size: .bits256)
        try saveMasterKey(key)
        return key
    }

    static func saveMasterKey(_ key: SymmetricKey) throws {
        let data = key.withUnsafeBytes { Data($0) }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
        ]
        SecItemDelete(query as CFDictionary)

        var insert = query
        insert[kSecValueData as String] = data
        insert[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly

        let status = SecItemAdd(insert as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw CryptoServiceError.keychainError(status)
        }
    }

    static func loadMasterKey() throws -> SymmetricKey {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data, data.count == 32 else {
            throw CryptoServiceError.missingMasterKey
        }
        return SymmetricKey(data: data)
    }

    static func deleteMasterKey() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
        ]
        SecItemDelete(query as CFDictionary)
    }

    // MARK: - PBKDF2 Key Wrapping (Compatible with Web Crypto PBKDF2 + AES-GCM)

    static func deriveWrappingKey(pin: String, salt: Data) throws -> SymmetricKey {
        guard !pin.isEmpty, let pinData = pin.data(using: .utf8) else {
            throw CryptoServiceError.invalidPIN
        }

        var derivedBytes = [UInt8](repeating: 0, count: 32)
        let status = pinData.withUnsafeBytes { pinPtr in
            salt.withUnsafeBytes { saltPtr in
                CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    pinPtr.baseAddress?.assumingMemoryBound(to: Int8.self),
                    pinData.count,
                    saltPtr.baseAddress?.assumingMemoryBound(to: UInt8.self),
                    salt.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                    pbkdf2Iterations,
                    &derivedBytes,
                    32
                )
            }
        }
        guard status == kCCSuccess else {
            throw CryptoServiceError.pbkdf2Failed
        }
        return SymmetricKey(data: derivedBytes)
    }

    static func wrapMasterKey(pin: String) throws -> WrappedKeyBundle {
        let masterKey = try getOrCreateMasterKey()
        let salt = randomBytes(count: 16)
        let wrappingKey = try deriveWrappingKey(pin: pin, salt: salt)

        let masterKeyData = masterKey.withUnsafeBytes { Data($0) }
        let nonce = AES.GCM.Nonce()
        let sealed = try AES.GCM.seal(masterKeyData, using: wrappingKey, nonce: nonce)

        return WrappedKeyBundle(
            salt: salt.base64EncodedString(),
            wrappedKey: sealed.ciphertext.base64EncodedString(),
            nonce: Data(nonce).base64EncodedString(),
            tag: sealed.tag.base64EncodedString()
        )
    }

    static func unwrapMasterKey(
        pin: String,
        salt: String,
        wrappedKey: String,
        nonce: String,
        tag: String
    ) throws -> SymmetricKey {
        guard let saltData = Data(base64Encoded: salt),
              let cipherData = Data(base64Encoded: wrappedKey),
              let nonceData = Data(base64Encoded: nonce),
              let tagData = Data(base64Encoded: tag) else {
            throw CryptoServiceError.invalidBase64
        }

        let wrappingKey = try deriveWrappingKey(pin: pin, salt: saltData)
        let gcmNonce = try AES.GCM.Nonce(data: nonceData)
        let sealedBox = try AES.GCM.SealedBox(nonce: gcmNonce, ciphertext: cipherData, tag: tagData)
        let masterKeyData = try AES.GCM.open(sealedBox, using: wrappingKey)
        let masterKey = SymmetricKey(data: masterKeyData)
        try saveMasterKey(masterKey)
        return masterKey
    }

    // MARK: - Session & Blob AES-GCM Encryption

    static func encryptData(_ data: Data) throws -> EncryptedPayload {
        let masterKey = try loadMasterKey()
        let nonce = AES.GCM.Nonce()
        let sealed = try AES.GCM.seal(data, using: masterKey, nonce: nonce)
        return EncryptedPayload(
            nonce: Data(nonce).base64EncodedString(),
            ciphertext: sealed.ciphertext.base64EncodedString(),
            tag: sealed.tag.base64EncodedString()
        )
    }

    static func decryptData(nonce: String, ciphertext: String, tag: String) throws -> Data {
        guard let nonceData = Data(base64Encoded: nonce),
              let cipherData = Data(base64Encoded: ciphertext),
              let tagData = Data(base64Encoded: tag) else {
            throw CryptoServiceError.invalidBase64
        }
        let masterKey = try loadMasterKey()
        let gcmNonce = try AES.GCM.Nonce(data: nonceData)
        let sealed = try AES.GCM.SealedBox(nonce: gcmNonce, ciphertext: cipherData, tag: tagData)
        return try AES.GCM.open(sealed, using: masterKey)
    }

    /// Encrypts raw audio bytes into `[12-byte nonce][ciphertext][16-byte tag]` for Blob Storage.
    static func encryptBlob(_ data: Data) throws -> Data {
        let masterKey = try loadMasterKey()
        let nonce = AES.GCM.Nonce()
        let sealed = try AES.GCM.seal(data, using: masterKey, nonce: nonce)
        guard let combined = sealed.combined else {
            throw CryptoServiceError.invalidBase64
        }
        return combined
    }

    private static func randomBytes(count: Int) -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        _ = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        return Data(bytes)
    }
}
