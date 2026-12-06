// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import CryptoKit
import Foundation
import IOKit
import LeafCore
import LocalAuthentication

/// This Mac's Secure Enclave, which opens notes encrypted for Touch ID (ADR-0019). Each such note gets an enclave key of
/// its own, usable only after Touch ID or the Mac's password; the note keeps the key's blob, which only this Mac's
/// enclave can use. Making a key asks nothing. Testing runs never make or use one, so a test never asks for Touch ID.
enum NoteEnclave {
    /// Touch ID notes can be made and opened here: a Secure Enclave, and not a testing run.
    static var isAvailable: Bool { SecureEnclave.isAvailable && !Preferences.isTestingRun }

    /// What the enclave asks for: Touch ID when it can be used now, or the Mac's password: where there is no sensor,
    /// and where one has no finger enrolled, is locked out, or sits on a closed lid. `biometryType` alone names the
    /// sensor whatever `canEvaluatePolicy` answers (review of items 15-27).
    static var usesTouchID: Bool {
        let context = LAContext()
        return context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
            && context.biometryType == .touchID
    }

    /// This Mac's identifier in Touch ID openings: its hardware UUID, hashed, so a note's file never shows it. It stays
    /// as long as the logic board, and with it the Secure Enclave, does; wiped settings do not change it. Nil when
    /// the system does not say.
    nonisolated static let macID: Data? = {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        defer { IOObjectRelease(service) }
        guard service != 0,
            let uuid = IORegistryEntryCreateCFProperty(service, "IOPlatformUUID" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? String
        else { return nil }
        return Data(SHA256.hash(data: Data("Leaf Mac \(uuid)".utf8)).prefix(16))
    }()

    /// A new enclave key for a note encrypted now, named with this Mac's identifier. Off the main thread: the enclave
    /// takes its time.
    @concurrent static func newRecipient() async throws -> EnclaveRecipient {
        guard let macID,
            let access = SecAccessControlCreateWithFlags(
                nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, [.privateKeyUsage, .userPresence], nil)
        else { throw CocoaError(.featureUnsupported) }
        let key = try SecureEnclave.P256.KeyAgreement.PrivateKey(accessControl: access)
        return try EnclaveRecipient(macID: macID, publicKey: key.publicKey, keyBlob: key.dataRepresentation)
    }

    /// Whether this Mac's enclave should open `opening`: one made here, or any when this Mac's identifier cannot be
    /// read, so a note is never refused on a guess.
    static func canOpen(_ opening: EnclaveOpening) -> Bool { isAvailable && isThisMacs(opening) }

    nonisolated private static func isThisMacs(_ opening: EnclaveOpening) -> Bool {
        macID == nil || macID == opening.macID
    }

    /// The note's lock through its Touch ID opening, once Touch ID or the Mac's password allows it. `reason` ends the
    /// system's sentence "Leaf is trying to …". A cancel fails with an `LAError`. Blocks while the system asks, so it
    /// runs off the main thread.
    @concurrent static func lock(opening body: String, reason: String) async -> Result<NoteLock, any Error> {
        Result {
            let context = LAContext()
            context.localizedReason = reason
            return try NoteCipher.lock(opening: body) { opening in
                guard isThisMacs(opening) else { return nil }  // another Mac's: its enclave key is not here
                let key = try SecureEnclave.P256.KeyAgreement.PrivateKey(
                    dataRepresentation: opening.keyBlob, authenticationContext: context)
                return try key.sharedSecretFromKeyAgreement(
                    with: P256.KeyAgreement.PublicKey(rawRepresentation: opening.ephemeral))
            }
        }
    }
}
