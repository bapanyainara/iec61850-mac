// ProfileStore.swift — connection profile persistence (FR-001, FR-002,
// FR-003): non-secret fields as atomic JSON in Application Support, secrets
// in the macOS Keychain.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation
import Security
import IEC61850Kit

/// On-disk profile document (versioned, never contains secrets).
struct ProfilesFile: Codable {
    var version = 1
    var profiles: [ConnectionProfile]
}

@MainActor
@Observable
public final class ProfileStore {
    public private(set) var profiles: [ConnectionProfile] = []

    private let fileURL: URL
    private let keychainService = "org.kujang.iec61850"
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init() {
        let base = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask
        ).first ?? FileManager.default.homeDirectoryForCurrentUser
        let directory = base.appendingPathComponent("org.kujang.iec61850", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        self.fileURL = directory.appendingPathComponent("profiles.json")
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        load()
    }

    /// Test-only initializer with a custom storage location.
    public init(directory: URL) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        self.fileURL = directory.appendingPathComponent("profiles.json")
        load()
    }

    // MARK: - Persistence (atomic; NFR-REL-04)

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else {
            profiles = []
            return
        }
        if let file = try? decoder.decode(ProfilesFile.self, from: data) {
            profiles = file.profiles.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }

    public func save() {
        let file = ProfilesFile(profiles: profiles)
        guard let data = try? encoder.encode(file) else { return }
        do {
            try data.write(to: fileURL, options: .atomic)
        } catch {
            AppLog.app.error("failed to save profiles: \(error, privacy: .public)")
        }
    }

    // MARK: - CRUD (FR-001)

    @discardableResult
    public func add(_ profile: ConnectionProfile) -> ConnectionProfile {
        let stored = withoutSecrets(profile)
        profiles.append(stored)
        sortAndSave()
        return stored
    }

    public func update(_ profile: ConnectionProfile) {
        guard let index = profiles.firstIndex(where: { $0.id == profile.id }) else { return }
        profiles[index] = withoutSecrets(profile)
        sortAndSave()
    }

    /// The stored profile list holds paths and flags only. Passwords, TLS
    /// passphrases and key bytes stay in the Keychain (NFR-SEC-04).
    private func withoutSecrets(_ profile: ConnectionProfile) -> ConnectionProfile {
        var stored = profile
        stored.password = nil
        stored.tlsPrivateKeyPassphrase = nil
        stored.tlsPrivateKeyData = nil
        return stored
    }

    public func delete(_ profile: ConnectionProfile) {
        profiles.removeAll { $0.id == profile.id }
        deleteAllSecrets(for: profile.id)
        save()
    }

    public func duplicate(_ profile: ConnectionProfile) -> ConnectionProfile {
        var copy = profile
        copy.id = UUID()
        copy.name = profile.name + " copy"
        copy.password = nil
        copy.tlsPrivateKeyPassphrase = nil
        copy.tlsPrivateKeyData = nil
        // A Keychain key belongs to the original id. A file path is only a
        // reference to a file the user already chose, so it can be kept.
        if copy.tls.privateKeyInKeychain {
            copy.tls.privateKeyInKeychain = false
            copy.tls.privateKeyPath = nil
        }
        profiles.append(copy)
        sortAndSave()
        return copy
    }

    public func profile(with id: UUID) -> ConnectionProfile? {
        profiles.first { $0.id == id }
    }

    private func sortAndSave() {
        profiles.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        save()
    }

    // MARK: - Keychain secrets (FR-002, NFR-SEC-04)

    public func password(for profileID: UUID) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: profileID.uuidString,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func setPassword(_ password: String?, for profileID: UUID) {
        deleteSecret(for: profileID)
        guard let password, !password.isEmpty else { return }
        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: profileID.uuidString,
            kSecValueData as String: Data(password.utf8),
        ]
        SecItemAdd(attributes as CFDictionary, nil)
    }

    private func deleteSecret(for profileID: UUID) {
        deleteKeychainItem(account: profileID.uuidString)
    }

    /// Removes the password, the TLS passphrase and the TLS private key (FR-112).
    public func deleteAllSecrets(for profileID: UUID) {
        deleteKeychainItem(account: profileID.uuidString)
        deleteKeychainItem(account: tlsPassphraseAccount(profileID))
        deleteKeychainItem(account: tlsKeyAccount(profileID))
    }

    private func deleteKeychainItem(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }

    private func tlsPassphraseAccount(_ profileID: UUID) -> String {
        profileID.uuidString + ".tls.passphrase"
    }

    private func tlsKeyAccount(_ profileID: UUID) -> String {
        profileID.uuidString + ".tls.key"
    }

    public func tlsPassphrase(for profileID: UUID) -> String? {
        guard let data = copyKeychainData(account: tlsPassphraseAccount(profileID)) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func setTLSPassphrase(_ passphrase: String?, for profileID: UUID) {
        deleteKeychainItem(account: tlsPassphraseAccount(profileID))
        guard let passphrase, !passphrase.isEmpty else { return }
        addKeychainItem(account: tlsPassphraseAccount(profileID), data: Data(passphrase.utf8))
    }

    public func tlsPrivateKey(for profileID: UUID) -> Data? {
        copyKeychainData(account: tlsKeyAccount(profileID))
    }

    public func setTLSPrivateKey(_ key: Data?, for profileID: UUID) {
        deleteKeychainItem(account: tlsKeyAccount(profileID))
        guard let key, !key.isEmpty else { return }
        addKeychainItem(account: tlsKeyAccount(profileID), data: key)
    }

    private func copyKeychainData(account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return data
    }

    private func addKeychainItem(account: String, data: Data) {
        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
        ]
        SecItemAdd(attributes as CFDictionary, nil)
    }

    /// Profile with its Keychain secrets attached (for connecting).
    public func profileWithSecret(_ id: UUID) -> ConnectionProfile? {
        guard var profile = profile(with: id) else { return nil }
        profile.password = password(for: id)
        profile.tlsPrivateKeyPassphrase = tlsPassphrase(for: id)
        profile.tlsPrivateKeyData = tlsPrivateKey(for: id)
        return profile
    }

    // MARK: - Import / export (FR-003)

    public func exportAll(to url: URL) throws {
        let file = ProfilesFile(profiles: profiles)
        let data = try encoder.encode(file)
        try data.write(to: url, options: .atomic)
    }

    public func importProfiles(from url: URL) throws -> Int {
        let data = try Data(contentsOf: url)
        let file = try decoder.decode(ProfilesFile.self, from: data)
        var imported = 0
        for profile in file.profiles {
            var incoming = profile
            if profiles.contains(where: { $0.id == incoming.id }) {
                incoming.id = UUID()
            }
            incoming.password = nil // secrets are never imported
            incoming.tlsPrivateKeyPassphrase = nil
            incoming.tlsPrivateKeyData = nil
            incoming.tls.privateKeyInKeychain = false
            profiles.append(incoming)
            imported += 1
        }
        sortAndSave()
        return imported
    }
}
