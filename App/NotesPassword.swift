// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import CryptoKit
import Foundation
import LocalAuthentication
import os

/// The one notes password an earlier Leaf kept on this Mac for Touch ID (ADR-0018). Nothing is encrypted with it any
/// more (ADR-0019): it only opens version 1 notes through Touch ID. It is sealed to a Secure Enclave key that works only
/// after Touch ID or the Mac's password: an ephemeral key's agreement with it, through HKDF, gives the AES-GCM key. The
/// Keychain that Touch ID can guard needs an entitlement an ad-hoc signed Leaf does not have (-34018, the spike of
/// 2026-10-17); the enclave key does not. Testing runs read nothing kept, so they never ask for Touch ID.
enum NotesPassword {
    /// Why kept data gives no password.
    private enum KeptError: Error {
        /// It opened, but is not text.
        case notText
    }

    private struct Kept: Sendable {
        let key: Data
        let ephemeral: Data
        let box: Data
    }

    private static var kept: Kept? {
        guard !Preferences.isTestingRun, let entry = Preferences.store.dictionary(forKey: Preferences.notesPassword),
            let key = entry["key"] as? Data, let ephemeral = entry["ephemeral"] as? Data,
            let box = entry["box"] as? Data
        else { return nil }
        return Kept(key: key, ephemeral: ephemeral, box: box)
    }

    /// A password is kept, so Touch ID (or the Mac's password) gives it.
    static var isKept: Bool { kept != nil }

    /// Removes the kept password.
    static func forget() {
        Preferences.store.removeObject(forKey: Preferences.notesPassword)
    }

    /// The kept password, once Touch ID or the Mac's password allows it; nil when none is kept or the person
    /// cancelled. `reason` ends the system's sentence "Leaf is trying to …". Kept data this Mac's enclave cannot open
    /// (restored from another Mac) is forgotten: it can never open anything here.
    static func password(reason: String) async -> String? {
        guard let kept else { return nil }
        switch await open(kept, reason: reason) {
        case .success(let password): return password
        case .failure(let error as LAError):
            Log.encryption.info(
                "Could not get the kept password by Touch ID: \(error.code.rawValue, privacy: .private)")
            return nil
        case .failure(let error):
            Log.encryption.error("Could not open the kept password: \(error.localizedDescription, privacy: .private)")
            forget()
            return nil
        }
    }

    /// Blocks while the system asks, so it runs off the main thread.
    @concurrent nonisolated private static func open(_ kept: Kept, reason: String) async -> Result<String, any Error> {
        Result {
            let context = LAContext()
            context.localizedReason = reason
            let key = try SecureEnclave.P256.KeyAgreement.PrivateKey(
                dataRepresentation: kept.key, authenticationContext: context)
            let secret = try key.sharedSecretFromKeyAgreement(
                with: P256.KeyAgreement.PublicKey(rawRepresentation: kept.ephemeral))
            let plain = try AES.GCM.open(AES.GCM.SealedBox(combined: kept.box), using: boxKey(secret))
            guard let password = String(validating: plain, as: UTF8.self) else { throw KeptError.notText }
            return password
        }
    }

    nonisolated private static func boxKey(_ secret: SharedSecret) -> SymmetricKey {
        secret.hkdfDerivedSymmetricKey(
            using: SHA256.self, salt: Data(), sharedInfo: Data("Leaf notes password".utf8), outputByteCount: 32)
    }
}
