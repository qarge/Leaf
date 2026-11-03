// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// The state of an encrypted note's lock and of the card that encrypts a note (ADR-0018).
@MainActor @Observable
final class LockModel {
    enum Problem {
        case wrongPassword
        /// Touch ID gave a password, and it is not this note's.
        case keptDoesNotOpen
        case mismatch
    }

    /// The locked note's title (its file's name: the text inside cannot be read) and its hint.
    var title = ""
    var hint: String?
    var password = ""
    var verify = ""
    var newHint = ""
    var problem: Problem?
    var busy = false
    /// A password is kept for Touch ID, and whether Touch ID (or the Mac's password) gives it.
    var canUseKept = false
    var touchID = true
    /// The card can keep the password: a Secure Enclave, not a testing run.
    var keepsPassword = false
    var focusRequest = 0

    /// Unlock, with the typed password or (nil) the kept one.
    @ObservationIgnored var onUnlock: (String?) -> Void = { _ in }
    @ObservationIgnored var onEncrypt: (_ password: String, _ hint: String) -> Void = { _, _ in }
    @ObservationIgnored var onCancelEncrypting: () -> Void = {}
}

extension View {
    /// A pressed-in capsule around a plain field, like the gallery's search.
    fileprivate func fieldSurface() -> some View {
        textFieldStyle(.plain)
            .font(.leafBody)
            .padding(.horizontal, 12)
            .frame(minHeight: 30)
            .softInset(in: Capsule())
    }
}

/// What the sheet shows in the editor's place while the note is locked: its title, Touch ID and the password.
struct LockedNoteView: View {
    @Bindable var model: LockModel
    @FocusState private var focused: Bool

    /// A sheet shorter than the lock (it can be 200 points high) scrolls it, so the field is never cut off. One scroll
    /// view at any height, centring the lock when it fits: two faces of `ViewThatFits` made the field anew as the sheet
    /// was resized, and it lost the keyboard.
    var body: some View {
        GeometryReader { proxy in
            ScrollView { lock.frame(minHeight: proxy.size.height) }
        }
        .onAppear { DispatchQueue.main.async { focused = true } }
        .onChange(of: model.focusRequest) { focused = true }
    }

    private var lock: some View {
        VStack(spacing: 14) {
            IconTile(systemImage: "lock.fill", colors: Look.Tile.accent, size: Look.TileSize.dialog)
                .accessibilityHidden(true)
            Text(verbatim: model.title).font(.leafTitle).multilineTextAlignment(.center).lineLimit(2)
            Text("This note is encrypted.").font(.leafBody).foregroundStyle(Look.muted)
            if model.canUseKept {
                SoftTextButton(
                    title: model.touchID ? "Unlock with Touch ID" : "Unlock with Your Mac’s Password", isProminent: true
                ) { model.onUnlock(nil) }
                .disabled(model.busy)
                .accessibilityIdentifier("unlockWithTouchIDButton")
            }
            HStack(spacing: 8) {
                SecureField("Password", text: $model.password)
                    .fieldSurface()
                    .focused($focused)
                    .onSubmit(unlock)
                    .accessibilityLabel(Text("Password"))
                    .accessibilityIdentifier("unlockPasswordField")
                SoftTextButton(title: "Unlock", isProminent: !model.canUseKept, action: unlock)
                    .disabled(model.busy || model.password.isEmpty)
                    .accessibilityIdentifier("unlockButton")
            }
            .frame(maxWidth: 320)
            if let hint = model.hint {
                Text("Hint: \(hint)").font(.leafCallout).foregroundStyle(Look.muted).multilineTextAlignment(.center)
            }
            switch model.problem {
            case .wrongPassword?: problem(Text("Wrong password."))
            case .keptDoesNotOpen?: problem(Text("The password kept for Touch ID does not open this note."))
            case .mismatch?, nil: EmptyView()
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }

    private func problem(_ text: Text) -> some View {
        text.font(.leafCallout).foregroundStyle(.red).multilineTextAlignment(.center)
    }

    /// Return with an empty field asks Touch ID, so the lock opens from the keyboard alone.
    private func unlock() {
        guard !model.busy else { return }
        if !model.password.isEmpty {
            model.onUnlock(model.password)
        } else if model.canUseKept {
            model.onUnlock(nil)
        }
    }
}

/// The card over a note that encrypts it: the password twice and a hint. It says that nothing recovers a lost one.
struct EncryptCard: View {
    @Bindable var model: LockModel
    private enum Field { case password, verify, hint }
    @FocusState private var focus: Field?

    var body: some View {
        // Scrolls in a sheet shorter than the card, like the lock. The dimmed backdrop scrolls with it: a click on it
        // closes the card, and the scroll view in front of it would take the click.
        GeometryReader { proxy in
            ScrollView {
                card.padding(.vertical, 12)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                    .background {
                        Color.black.opacity(0.18)
                            .contentShape(Rectangle())
                            .onTapGesture { model.onCancelEncrypting() }
                    }
            }
        }
        .onExitCommand { model.onCancelEncrypting() }
        .onAppear { DispatchQueue.main.async { focus = .password } }
    }

    private var card: some View {
        VStack(spacing: 12) {
            IconTile(systemImage: "lock.fill", colors: Look.Tile.accent, size: Look.TileSize.dialog)
                .accessibilityHidden(true)
            Text("Encrypt the note").font(.leafTitle)
            Group {
                Text(
                    "Use one password for all your encrypted notes. If it is lost, no one can open them, not even Leaf."
                )
                if model.keepsPassword { Text("Leaf keeps it on this Mac for Touch ID.") }
            }
            .font(.leafBody).foregroundStyle(Look.muted).multilineTextAlignment(.center)
            VStack(spacing: 8) {
                SecureField("Password", text: $model.password)
                    .fieldSurface()
                    .focused($focus, equals: .password)
                    .onSubmit { focus = .verify }
                    .accessibilityLabel(Text("Password"))
                    .accessibilityIdentifier("encryptPasswordField")
                SecureField("Verify", text: $model.verify)
                    .fieldSurface()
                    .focused($focus, equals: .verify)
                    .onSubmit(encrypt)
                    .accessibilityLabel(Text("Verify the password"))
                    .accessibilityIdentifier("encryptVerifyField")
                TextField("Hint (optional)", text: $model.newHint)
                    .fieldSurface()
                    .focused($focus, equals: .hint)
                    .onSubmit(encrypt)
                    .accessibilityLabel(Text("Password hint"))
            }
            Text("The title and the pictures stay unencrypted.")
                .font(.leafCaption).foregroundStyle(Look.muted).multilineTextAlignment(.center)
            if model.problem == .mismatch {
                Text("The passwords don’t match.").font(.leafCallout).foregroundStyle(.red)
            }
            HStack(spacing: 10) {
                SoftTextButton(title: "Cancel") { model.onCancelEncrypting() }
                    .keyboardShortcut(.cancelAction)
                SoftTextButton(title: "Encrypt", isProminent: true, action: encrypt)
                    .disabled(model.busy)
                    .accessibilityIdentifier("encryptButton")
            }
            .padding(.top, 4)
        }
        .padding(22)
        .frame(maxWidth: 340)
        .glassSurface(in: RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.2), radius: 20, y: 8)
        .accessibilityAddTraits(.isModal)
    }

    private func encrypt() {
        guard !model.password.isEmpty else {
            focus = .password
            return
        }
        guard model.password == model.verify else {
            model.problem = .mismatch
            focus = .verify
            return
        }
        model.onEncrypt(model.password, model.newHint)
    }
}
