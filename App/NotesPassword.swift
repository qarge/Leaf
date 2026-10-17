// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import CryptoKit
import Foundation
import LocalAuthentication
import os

/// The encrypted notes' password, kept on this Mac for Touch ID (ADR-0018). It is sealed to a Secure Enclave key that
/// works only after Touch ID or the Mac's password: an ephemeral key's agreement with it, through HKDF, gives the
/// AES-GCM key. The Keychain that Touch ID can guard needs an entitlement an ad-hoc signed Leaf does not have
/// (-34018, the spike of 2026-10-17); the enclave key does not. What is kept opens only on this Mac's enclave, so it
/// lives in Leaf's defaults. Testing runs keep nothing, so they never ask for Touch ID.
enum NotesPassword {
    private static let preferencesKey = "notesPassword"

    private struct Kept: Sendable {
        let key: Data
        let ephemeral: Data
        let box: Data
    }

    private static var kept: Kept? {
        guard !Preferences.isTestingRun, let entry = Preferences.store.dictionary(forKey: preferencesKey),
            let key = entry["key"] as? Data, let ephemeral = entry["ephemeral"] as? Data,
            let box = entry["box"] as? Data
        else { return nil }
        return Kept(key: key, ephemeral: ephemeral, box: box)
    }

    /// A password is kept, so Touch ID (or the Mac's password) gives it.
    static var isKept: Bool { kept != nil }

    /// The hint kept with the password, for notes encrypted with it through Touch ID.
    static var hint: String? { Preferences.store.dictionary(forKey: preferencesKey)?["hint"] as? String }

    /// What unlocks the kept password: Touch ID, or the Mac's password where there is no sensor.
    static var usesTouchID: Bool {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        return context.biometryType == .touchID
    }

    /// Keeps `password` when none is kept yet and this Mac has a Secure Enclave. Making the key asks for nothing.
    static func keep(_ password: String, hint: String?) {
        guard !Preferences.isTestingRun, kept == nil, SecureEnclave.isAvailable else { return }
        do {
            guard
                let access = SecAccessControlCreateWithFlags(
                    nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, [.privateKeyUsage, .userPresence], nil)
            else { return }
            let key = try SecureEnclave.P256.KeyAgreement.PrivateKey(accessControl: access)
            let ephemeral = P256.KeyAgreement.PrivateKey()
            let box = try AES.GCM.seal(
                Data(password.utf8), using: try boxKey(ephemeral.sharedSecretFromKeyAgreement(with: key.publicKey)))
            var entry: [String: Any] = [
                "key": key.dataRepresentation, "ephemeral": ephemeral.publicKey.rawRepresentation, "box": box.combined!,
            ]
            if let hint, !hint.isEmpty { entry["hint"] = hint }
            Preferences.store.set(entry, forKey: preferencesKey)
        } catch {
            Log.app.error("Could not keep the notes password: \(error.localizedDescription, privacy: .private)")
        }
    }

    static func forget() {
        Preferences.store.removeObject(forKey: preferencesKey)
    }

    /// The kept password, once Touch ID or the Mac's password allows it; nil when none is kept or the person
    /// cancelled. `reason` ends the system's sentence "Leaf is trying to …". Kept data this Mac's enclave cannot open
    /// (restored from another Mac) is forgotten, so the next typed password is kept instead.
    static func password(reason: String) async -> String? {
        guard let kept else { return nil }
        switch await open(kept, reason: reason) {
        case .success(let password): return password
        case .failure(let error as LAError):
            Log.app.info("Touch ID gave no password: \(error.code.rawValue, privacy: .public)")
            return nil
        case .failure(let error):
            Log.app.error("The kept notes password is unusable: \(error.localizedDescription, privacy: .private)")
            forget()
            return nil
        }
    }

    /// Blocks while the system asks, so it runs off the main thread.
    @concurrent private static func open(_ kept: Kept, reason: String) async -> Result<String, any Error> {
        Result {
            let context = LAContext()
            context.localizedReason = reason
            let key = try SecureEnclave.P256.KeyAgreement.PrivateKey(
                dataRepresentation: kept.key, authenticationContext: context)
            let secret = try key.sharedSecretFromKeyAgreement(
                with: P256.KeyAgreement.PublicKey(rawRepresentation: kept.ephemeral))
            let plain = try AES.GCM.open(AES.GCM.SealedBox(combined: kept.box), using: boxKey(secret))
            guard let password = String(validating: plain, as: UTF8.self) else { throw CocoaError(.coderInvalidValue) }
            return password
        }
    }

    nonisolated private static func boxKey(_ secret: SharedSecret) -> SymmetricKey {
        secret.hkdfDerivedSymmetricKey(
            using: SHA256.self, salt: Data(), sharedInfo: Data("Leaf notes password".utf8), outputByteCount: 32)
    }
}
