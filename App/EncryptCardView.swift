// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// The card over a note that encrypts it (ADR-0019): the first time with Touch ID, a word that the note opens only on
/// this Mac; with a password, the note's own password twice and its hint, and that nothing recovers a lost one.
struct EncryptCardView: View {
    private enum Field { case password, verify, hint }

    /// The card's fields and what its buttons do.
    @Bindable var model: LockModel
    @FocusState private var focus: Field?

    var body: some View {
        OverlayCard(
            kind: .question, systemImage: isChanging ? "key.fill" : "lock.fill", colors: Look.Tile.accent,
            title: isChanging ? Text("Change Password") : Text("Encrypt the Note"), detail: detail,
            onCancel: model.onCancelEncrypting
        ) {
            if model.cardPurpose == .newPassword(addsTouchID: true) {
                (model.usesTouchID
                    ? Text("Touch ID also opens it on this Mac.") : Text("Your Mac’s password also opens it here."))
                    .font(.leafCallout).foregroundStyle(Look.muted).multilineTextAlignment(.center)
            }
            if asksPassword { fields }
            if !isChanging {
                Text("The title stays unencrypted.")
                    .font(.leafCaption).foregroundStyle(Look.muted).multilineTextAlignment(.center)
            }
            if model.problem == .mismatch {
                MessageLine(kind: .error, text: Text("The passwords do not match."))
            }
        } actions: {
            SoftTextButton(title: isChanging ? "Change Password" : "Encrypt", isProminent: true, action: encrypt)
                .disabled(model.isWorking)
                .keyboardShortcut(asksPassword ? nil : .defaultAction)  // undone by Remove Encryption (DS-3.7)
                .accessibilityIdentifier(isChanging ? "changePasswordButton" : "encryptButton")
        }
        .onExitCommand { model.onCancelEncrypting() }
        .onAppear { DispatchQueue.main.async { focus = asksPassword ? .password : nil } }  // once it is there (CV-11.6)
    }

    private var asksPassword: Bool { model.cardPurpose != .touchIDNotice }
    private var isChanging: Bool { model.cardPurpose == .changePassword }

    private var detail: Text {
        switch model.cardPurpose {
        case .touchIDNotice:
            model.usesTouchID
                ? Text(
                    "Touch ID opens this note on this Mac only. If this Mac is erased or replaced, no one can open it, not even Leaf."
                )
                : Text(
                    "Your Mac’s password opens this note on this Mac only. If this Mac is erased or replaced, no one can open it, not even Leaf."
                )
        case .newPassword:
            Text("If the password is lost, no one can open this note, not even Leaf.")
        case .changePassword:
            Text("The old password will open only copies made before now, such as backups.")
        }
    }

    private var fields: some View {
        VStack(spacing: Look.Space.m) {
            SoftField(title: "Password") {
                SecureField("Password", text: $model.password)
                    .focused($focus, equals: .password)
                    .onSubmit { focus = .verify }
                    .accessibilityIdentifier("encryptPasswordField")
            }
            SoftField(title: "Verify the password") {
                SecureField("Verify", text: $model.verify)
                    .focused($focus, equals: .verify)
                    .onSubmit(encrypt)
                    .accessibilityIdentifier("encryptVerifyField")
            }
            SoftField(title: "Password hint") {
                TextField("Hint (optional)", text: $model.newHint)
                    .focused($focus, equals: .hint)
                    .onSubmit(encrypt)
                    .accessibilityIdentifier("encryptHintField")
            }
        }
        .tabGoesRound([.password, .verify, .hint], focus: $focus)
    }

    private func encrypt() {
        guard asksPassword else { return model.onEncrypt(nil, "") }
        guard !model.password.isEmpty else {
            focus = .password
            return
        }
        guard model.password == model.verify else {
            model.showProblem(.mismatch)
            focus = .verify
            return
        }
        model.onEncrypt(model.password, model.newHint)
    }
}
