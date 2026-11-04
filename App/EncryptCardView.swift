// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// The card over a note that encrypts it: the password twice and a hint. It says that nothing recovers a lost one.
struct EncryptCardView: View {
    @Bindable var model: LockModel
    private enum Field { case password, verify, hint }
    @FocusState private var focus: Field?

    var body: some View {
        OverlayCard(
            kind: .question, systemImage: "lock.fill", colors: Look.Tile.accent, title: Text("Encrypt the note"),
            detail: Text(
                "Use one password for all your encrypted notes. If it is lost, no one can open them, not even Leaf."),
            onCancel: model.onCancelEncrypting
        ) {
            if model.keepsPassword {
                Text("Leaf keeps it on this Mac for Touch ID.")
                    .font(.leafCallout).foregroundStyle(Look.muted).multilineTextAlignment(.center)
            }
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
                }
            }
            Text("The title and the pictures stay unencrypted.")
                .font(.leafCaption).foregroundStyle(Look.muted).multilineTextAlignment(.center)
            if model.problem == .mismatch {
                MessageLine(kind: .error, text: Text("The passwords don’t match."))
            }
        } actions: {
            SoftTextButton(title: "Encrypt", isProminent: true, action: encrypt)
                .disabled(model.isWorking)
                .accessibilityIdentifier("encryptButton")
        }
        .onExitCommand { model.onCancelEncrypting() }
        .onAppear { DispatchQueue.main.async { focus = .password } }  // once the field is there (CV-11.6)
    }

    private func encrypt() {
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
