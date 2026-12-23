// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// What the sheet shows in the editor's place while the note is locked: its title and only the ways it opens, Touch ID
/// first; the password field when the note has a password and Touch ID cannot open it, or when asked for (ADR-0019).
struct LockedNoteView: View {
    /// The ways the note opens and what the last try came to.
    @Bindable var model: LockModel
    @FocusState private var isFocused: Bool

    /// The password's field and its button, at most.
    private static let passwordWidth: CGFloat = 320

    /// A sheet shorter than the lock (it can be 200 points high) scrolls it, so the field is never cut off. One scroll
    /// view at any height, centring the lock when it fits: two faces of `ViewThatFits` made the field anew as the sheet
    /// was resized, and it lost the keyboard.
    var body: some View {
        GeometryReader { proxy in
            ScrollView { lock.frame(minHeight: proxy.size.height) }
        }
        .onAppear { DispatchQueue.main.async { isFocused = true } }  // once the field is there (CV-11.6)
        .onChange(of: model.focusRequest) { DispatchQueue.main.async { isFocused = true } }
    }

    private var lock: some View {
        VStack(spacing: Look.Space.xl) {
            IconTile(systemImage: "lock.fill", colors: Look.Tile.accent, size: Look.TileSize.dialog)
                .accessibilityHidden(true)
            Text(verbatim: model.title).font(.leafTitle).multilineTextAlignment(.center).lineLimit(2)
            if model.isFromNewerLeaf {
                Text("This note was encrypted by a newer version of Leaf.").font(.leafBody).foregroundStyle(Look.muted)
                    .multilineTextAlignment(.center)
            } else if model.isDamaged {
                Text("This note’s encrypted text is damaged, so Leaf cannot open it.").font(.leafBody)
                    .foregroundStyle(Look.muted).multilineTextAlignment(.center)
            } else {
                ways
            }
        }
        .padding(Look.Inset.dialog)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var ways: some View {
        Text("This note is encrypted.").font(.leafBody).foregroundStyle(Look.muted)
        if model.canUseTouchID {
            SoftTextButton(
                title: model.usesTouchID ? "Unlock with Touch ID" : "Unlock with Your Mac’s Password", isProminent: true
            ) { model.onUnlock(nil) }
            .disabled(model.isWorking)
            .keyboardShortcut(model.showsPasswordField ? nil : .defaultAction)  // Return, with no field to type in
            .accessibilityIdentifier("unlockWithTouchIDButton")
        }
        if model.opensElsewhere {
            Text("This note opens only on the Mac that encrypted it.").font(.leafCallout).foregroundStyle(Look.muted)
                .multilineTextAlignment(.center)
        }
        if model.showsPasswordField {
            HStack(spacing: Look.Space.m) {
                SoftField(title: "Password") {
                    SecureField("Password", text: $model.password)
                        .focused($isFocused)
                        .onSubmit(unlock)
                        .accessibilityIdentifier("unlockPasswordField")
                }
                SoftTextButton(title: "Unlock", isProminent: !model.canUseTouchID, action: unlock)
                    .disabled(model.isWorking || model.password.isEmpty)
                    .accessibilityIdentifier("unlockButton")
            }
            .frame(maxWidth: Self.passwordWidth)
        } else if model.hasPassword {
            SoftTextButton(title: "Use Password…") {
                model.showsPasswordField = true
                model.focusRequest += 1
            }
            .accessibilityIdentifier("usePasswordButton")
        }
        switch model.problem {
        case .wrongPassword?: MessageLine(kind: .error, text: Text("Wrong password."))
        case .keptDoesNotOpen?:
            MessageLine(kind: .error, text: Text("The password kept for Touch ID does not open this note."))
        case .touchIDCannotOpen?:
            MessageLine(
                kind: .error,
                text: model.usesTouchID
                    ? Text("Touch ID cannot open this note on this Mac.")
                    : Text("Your Mac’s password cannot open this note on this Mac."))
        case .damaged?, .mismatch?, nil: EmptyView()
        }
        if model.showsHint, let hint = model.hint {
            Text("Hint: \(hint)").font(.leafCallout).foregroundStyle(Look.muted).multilineTextAlignment(.center)
        }
    }

    /// Return with an empty field asks Touch ID, so the lock opens from the keyboard alone.
    private func unlock() {
        guard !model.isWorking else { return }
        if !model.password.isEmpty {
            model.onUnlock(model.password)
        } else if model.canUseTouchID {
            model.onUnlock(nil)
        }
    }
}
