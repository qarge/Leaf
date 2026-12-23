// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import Editor
import LeafCore
import MarkdownEngine
import UserNotifications

/// Checklist reminders (ADR-0017): Leaf's own timer shows each as a notification when its time comes. They are read
/// from the notes; `remindersCheckedUpTo` remembers up to when they were shown, so those that came due while Leaf was
/// quit show when it starts, none shows twice, and one already past when Leaf first reads it never shows.
final class ReminderClock {
    private struct Due {
        let noteID: UUID?
        let path: String
        let noteTitle: String
        let reminder: Reminder
        let date: Date
    }

    /// How long after a change the notes are read again, so a burst of saves reads them once.
    private static let reloadDelay = Duration.seconds(1)

    /// macOS refused the notifications: an ad-hoc build gets no prompt, only a place in System Settings (the spike of
    /// 2026-10-15). Called once per run, the first time reminders need them.
    var onNotAllowed: () -> Void = {}
    private var reminders: [Due] = []
    private var timer: Timer?
    private var pending: Task<Void, Never>?
    private var hasAskedForPermission = false

    /// Remind Me: Format in the menu bar, and at the top of the right-click menu on a checklist item.
    static func menuItem() -> NSMenuItem {
        let menu = NSMenu(title: String(localized: "Remind Me"))
        for (title, preset) in [
            (String(localized: "In an Hour"), ReminderPreset.inAnHour),
            (String(localized: "This Evening (18:00)"), .thisEvening),
            (String(localized: "Tomorrow Morning (9:00)"), .tomorrowMorning),
            (String(localized: "Next Monday (9:00)"), .nextMonday),
        ] {
            menu.addItem(withTitle: title, action: #selector(MarkdownTextView.performReminder(_:)), keyEquivalent: "")
                .tag = preset.rawValue
        }
        menu.addItem(.separator())
        menu.addItem(
            withTitle: String(localized: "Remove Reminder"), action: #selector(MarkdownTextView.performReminder(_:)),
            keyEquivalent: ""
        ).tag = -1
        let item = NSMenuItem(title: String(localized: "Remind Me"), action: nil, keyEquivalent: "")
        item.image = NSImage(systemSymbolName: "bell", accessibilityDescription: nil)
        item.submenu = menu
        return item
    }

    /// At launch: the notes' reminders, then those that came due since Leaf last checked.
    func start(with summaries: [NoteSummary]) {
        pending?.cancel()  // a reload from the folder before still holds its store
        load(summaries)
        check()
    }

    /// After any change in the notes folder, Leaf's own saves included, a moment after the last one (as Spotlight
    /// does): what was due is shown first, so a time already past in the new text never fires.
    func reload(from store: NoteStore) {
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: Self.reloadDelay)  // cancelled, it is checked for next
            guard !Task.isCancelled else { return }
            let summaries = await store.allSummaries()
            guard !Task.isCancelled, let self else { return }
            check()
            load(summaries)
            arm()
        }
    }

    private func load(_ summaries: [NoteSummary]) {
        reminders = summaries.filter { $0.body.contains("(@") }.flatMap { summary in
            MarkdownDocument(summary.body).reminders.compactMap { reminder in
                reminder.time.date().map {
                    Due(
                        noteID: summary.noteID, path: summary.url.path, noteTitle: summary.title, reminder: reminder,
                        date: $0)
                }
            }
        }
        // Only a reminder still to come needs notifications: someone who turned them off is not asked over past ones.
        if reminders.contains(where: { $0.date > Date() }) { askForPermission() }
    }

    /// Shows every reminder due after the remembered time and up to now, then remembers now.
    private func check(now: Date = Date()) {
        let since = Preferences.store.object(forKey: Preferences.remindersCheckedUpTo) as? Date
        for due in reminders where Reminder.isDue(at: due.date, checkedUpTo: since, now: now) { notify(due) }
        Preferences.store.set(now, forKey: Preferences.remindersCheckedUpTo)
        arm()
    }

    private func arm() {
        timer?.invalidate()
        timer = nil
        let since = Preferences.store.object(forKey: Preferences.remindersCheckedUpTo) as? Date ?? Date()
        guard let next = reminders.map(\.date).filter({ $0 > since }).min() else { return }
        let timer = Timer(timeInterval: max(1, next.timeIntervalSinceNow), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        RunLoop.main.add(timer, forMode: .common)  // also while a menu is open or an alert waits
        self.timer = timer
    }

    private func notify(_ due: Due) {
        // Testing runs share the bundle ID, and with it the notification settings, with the installed Leaf.
        guard !Preferences.isTestingRun else {
            return Log.reminders.notice("Reminder due (testing run, not shown)")
        }
        let content = UNMutableNotificationContent()
        content.title = due.reminder.text.isEmpty ? due.noteTitle : due.reminder.text
        content.body = due.reminder.text.isEmpty ? "" : due.noteTitle
        content.sound = .default
        var info: [String: String] = ["path": due.path, "line": due.reminder.written]
        info["noteID"] = due.noteID?.uuidString
        content.userInfo = info
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        Task {
            do {
                try await UNUserNotificationCenter.current().add(request)
            } catch {
                Log.reminders.error("Could not show a reminder: \(error.localizedDescription, privacy: .private)")
            }
        }
    }

    private func askForPermission() {
        guard !hasAskedForPermission, !Preferences.isTestingRun else { return }
        hasAskedForPermission = true
        Task { [weak self] in
            do {
                let granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [
                    .alert, .sound,
                ])
                if !granted { self?.onNotAllowed() }
            } catch {
                Log.reminders.error("Could not get leave to notify: \(error.localizedDescription, privacy: .private)")
                self?.onNotAllowed()
            }
        }
    }
}
