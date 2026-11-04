// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// The card over a note that encrypts it: the password twice and a hint. It says that nothing recovers a lost one.
struct EncryptCardView: View {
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
        .onAppear { DispatchQueue.main.async { focus = .password } }  // once the field is there (CV-11.6)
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
            HStack(spacing: 10) {
                SoftTextButton(title: "Cancel") { model.onCancelEncrypting() }
                    .keyboardShortcut(.cancelAction)
                SoftTextButton(title: "Encrypt", isProminent: true, action: encrypt)
                    .disabled(model.isWorking)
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
            model.showProblem(.mismatch)
            focus = .verify
            return
        }
        model.onEncrypt(model.password, model.newHint)
    }
}
