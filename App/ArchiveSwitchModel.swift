// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// The archive's switch in Settings: on at once; off asks first what becomes of the notes already archived, when
/// there are any (the owner's choice, 2026-10-06). The only writer of `Preferences.archiveEnabled`; it reads it once,
/// when Settings are built after launch, so a testing run's reset has come first.
@Observable
final class ArchiveSwitchModel {
    /// Whether the archive is used at all.
    private(set) var isArchiveEnabled = Preferences.isOn(
        Preferences.archiveEnabled, byDefault: Preferences.isArchiveEnabledByDefault)
    {
        didSet { Preferences.store.set(isArchiveEnabled, forKey: Preferences.archiveEnabled) }
    }
    /// The archived notes counted, while Settings ask what becomes of them.
    private(set) var archivedCount: Int?
    /// The archived notes are going back to the notes; the switch waits for them.
    private(set) var isUnarchiving = false
    /// Counts the notes in the archive folder.
    @ObservationIgnored var onCountArchived: () async -> Int = { 0 }
    /// Moves every archived note back into the notes folder.
    @ObservationIgnored var onUnarchiveAll: () async -> Void = {}
    /// The count under way. A newer press, an answer or the sheet hiding makes it useless (CV-7.7).
    @ObservationIgnored private var counting: Task<Void, Never>?

    /// What the switch shows: on while the archive is on and nobody is being asked about turning it off. On takes
    /// effect at once; off counts the archived notes first.
    var isSwitchOn: Bool {
        get { isArchiveEnabled && archivedCount == nil && !isUnarchiving }
        set { newValue ? turnOn() : askToTurnOff() }
    }

    /// Cancel, Esc, a click beside the question, the sheet hiding: the archive stays on.
    func dismiss() {
        counting?.cancel()
        archivedCount = nil
    }

    /// Leave Them: the archived notes stay in their folder, out of sight until the archive is on again.
    func leaveArchived() {
        dismiss()
        isArchiveEnabled = false
    }

    /// Unarchive Them: every archived note goes back to the notes, then the archive goes off. The move writes, so
    /// nothing cancels it (CV-7.6), and the switch waits for it, so no press can cross it.
    func unarchiveAll() {
        dismiss()
        isUnarchiving = true
        let unarchive = onUnarchiveAll
        Task { [weak self] in
            await unarchive()
            self?.isUnarchiving = false
            self?.isArchiveEnabled = false
        }
    }

    private func turnOn() {
        dismiss()
        isArchiveEnabled = true
    }

    /// With nothing archived the archive goes off at once; otherwise Settings ask. The newest press wins.
    private func askToTurnOff() {
        counting?.cancel()
        let count = onCountArchived
        counting = Task { [weak self] in
            let archived = await count()
            // A newer press, an answer or the sheet hiding came first: what it did stands.
            guard !Task.isCancelled, let self else { return }
            if archived == 0 { isArchiveEnabled = false } else { archivedCount = archived }
        }
    }
}
