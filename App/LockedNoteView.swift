// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// What the sheet shows in the editor's place while the note is locked: its title, Touch ID and the password.
struct LockedNoteView: View {
    @Bindable var model: LockModel
    @FocusState private var isFocused: Bool

    /// A sheet shorter than the lock (it can be 200 points high) scrolls it, so the field is never cut off. One scroll
    /// view at any height, centring the lock when it fits: two faces of `ViewThatFits` made the field anew as the sheet
    /// was resized, and it lost the keyboard.
    var body: some View {
        GeometryReader { proxy in
            ScrollView { lock.frame(minHeight: proxy.size.height) }
        }
        .onAppear { DispatchQueue.main.async { isFocused = true } }  // once the field is there (CV-11.6)
        .onChange(of: model.focusRequest) { isFocused = true }
    }

    private var lock: some View {
        VStack(spacing: 14) {
            IconTile(systemImage: "lock.fill", colors: Look.Tile.accent, size: Look.TileSize.dialog)
                .accessibilityHidden(true)
            Text(verbatim: model.title).font(.leafTitle).multilineTextAlignment(.center).lineLimit(2)
            Text("This note is encrypted.").font(.leafBody).foregroundStyle(Look.muted)
            if model.canUseKept {
                SoftTextButton(
                    title: model.usesTouchID ? "Unlock with Touch ID" : "Unlock with Your Mac’s Password",
                    isProminent: true
                ) { model.onUnlock(nil) }
                .disabled(model.isWorking)
                .accessibilityIdentifier("unlockWithTouchIDButton")
            }
            HStack(spacing: 8) {
                SoftField(title: "Password") {
                    SecureField("Password", text: $model.password)
                        .focused($isFocused)
                        .onSubmit(unlock)
                        .accessibilityIdentifier("unlockPasswordField")
                }
                SoftTextButton(title: "Unlock", isProminent: !model.canUseKept, action: unlock)
                    .disabled(model.isWorking || model.password.isEmpty)
                    .accessibilityIdentifier("unlockButton")
            }
            .frame(maxWidth: 320)
            if let hint = model.hint {
                Text("Hint: \(hint)").font(.leafCallout).foregroundStyle(Look.muted).multilineTextAlignment(.center)
            }
            switch model.problem {
            case .wrongPassword?: MessageLine(kind: .error, text: Text("Wrong password."))
            case .keptDoesNotOpen?:
                MessageLine(kind: .error, text: Text("The password kept for Touch ID does not open this note."))
            case .mismatch?, nil: EmptyView()
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }

    /// Return with an empty field asks Touch ID, so the lock opens from the keyboard alone.
    private func unlock() {
        guard !model.isWorking else { return }
        if !model.password.isEmpty {
            model.onUnlock(model.password)
        } else if model.canUseKept {
            model.onUnlock(nil)
        }
    }
}
