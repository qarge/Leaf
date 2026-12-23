// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import os

/// The unified log, one logger per part of the app (CV-8.2). A line goes to the part that did the work.
enum Log {
    /// Launch, settings, shortcuts, services.
    static let app = Logger(subsystem: "Leaf", category: "App")
    /// The window, its modes, links, sticky notes, export, alerts.
    static let sheet = Logger(subsystem: "Leaf", category: "Sheet")
    /// Notes, saves, the journal, the folder, trash, archive, notebooks, import.
    static let storage = Logger(subsystem: "Leaf", category: "Storage")
    /// `ReminderClock` and notifications.
    static let reminders = Logger(subsystem: "Leaf", category: "Reminders")
    /// `SpotlightIndex`.
    static let spotlight = Logger(subsystem: "Leaf", category: "Spotlight")
    /// `NotesPassword`, Touch ID, sealing and opening notes.
    static let encryption = Logger(subsystem: "Leaf", category: "Encryption")
    /// Backups and restores.
    static let backups = Logger(subsystem: "Leaf", category: "Backups")
}
