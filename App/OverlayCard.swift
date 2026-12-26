// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A card over a screen (DS-3.7), in one of two layouts. A question asks before a destructive or large action: an icon
/// tile above its title, then its text, any content of its own and the buttons, all centred, with Cancel first. A
/// panel holds a picker or a list: a small tile beside its title and a close button at the right, then its content,
/// and its buttons, if any, at the right.
///
/// Both sit on `Look.dimming`, which takes every click outside the card as Cancel; Esc is Cancel too. Only the card is
/// modal for VoiceOver: an empty group made modal hid the whole of Settings. A card taller than the sheet scrolls, its
/// dimming with it. The caller's action button is `.defaultAction` only when what it does can be undone.
struct OverlayCard<Content: View, Actions: View>: View {
    /// The two layouts.
    enum Kind {
        case question
        case panel
    }

    /// Which layout this card has.
    let kind: Kind
    /// The icon tile's symbol.
    let systemImage: String
    /// The icon tile's colours, one of `Look.Tile`.
    let colors: [Color]
    /// The question, or the panel's name.
    let title: Text
    /// The question's text, or a line under a panel's title.
    var detail: Text?
    /// Cancel, Esc, the close button and a click outside.
    let onCancel: () -> Void
    /// What stands between the text and the buttons.
    @ViewBuilder let content: Content
    /// The buttons after Cancel: the action at the right, painted red when it destroys.
    @ViewBuilder let actions: Actions

    var body: some View {
        // The dimming scrolls with the card: a click on it is Cancel, and the scroll view in front of it would take
        // the click.
        GeometryReader { proxy in
            ScrollView {
                card
                    .accessibilityAddTraits(.isModal)
                    .padding(Look.Space.xxxl)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                    .background {
                        Look.dimming.contentShape(Rectangle()).onTapGesture(perform: onCancel)
                    }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .onAppear { NotificationCenter.default.post(name: .cardDidShow, object: nil) }
    }

    @ViewBuilder
    private var card: some View {
        switch kind {
        case .question:
            VStack(spacing: Look.Space.xl) {
                IconTile(systemImage: systemImage, colors: colors, size: Look.TileSize.dialog)
                title.font(.leafTitle).multilineTextAlignment(.center)
                if let detail {
                    detail
                        .font(.leafCallout)
                        .foregroundStyle(Look.muted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                content
                // Side by side while they fit, one under another in a narrow sheet.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Look.Space.m) { buttons }.fixedSize()
                    VStack(spacing: Look.Space.m) { buttons }
                }
                .padding(.top, Look.Space.xs)
            }
            .padding(Look.Inset.dialog)
            .frame(maxWidth: Look.Width.dialog)
            .glassSurface(in: RoundedRectangle(cornerRadius: Look.Radius.dialog))
            .shadow(color: Look.Shadow.card.color, radius: Look.Shadow.card.radius, y: Look.Shadow.card.y)
        case .panel:
            VStack(alignment: .leading, spacing: Look.Space.xl) {
                HStack(spacing: Look.Space.m) {
                    IconTile(systemImage: systemImage, colors: colors, size: Look.TileSize.small)
                    title.font(.leafHeadline).lineLimit(1)
                    Spacer(minLength: 0)
                    SoftIconButton(
                        systemImage: "xmark", label: "Close", size: Look.IconButtonSize.medium, action: onCancel
                    )
                    .keyboardShortcut(.cancelAction)
                }
                if let detail { detail.font(.leafCaption).foregroundStyle(Look.muted) }
                content
                if Actions.self != EmptyView.self {
                    HStack(spacing: Look.Space.m) {
                        Spacer(minLength: 0)
                        actions
                    }
                }
            }
            .font(.leafBody)
            .padding(Look.Inset.panel)
            .frame(maxWidth: Look.Width.panel, maxHeight: Look.panelHeight)
            .fixedSize(horizontal: false, vertical: true)
            .glassSurface(in: RoundedRectangle(cornerRadius: Look.Radius.large))
            .shadow(color: Look.Shadow.card.color, radius: Look.Shadow.card.radius, y: Look.Shadow.card.y)
        }
    }

    @ViewBuilder
    private var buttons: some View {
        SoftTextButton(title: "Cancel", action: onCancel).keyboardShortcut(.cancelAction)
        actions
    }
}

extension OverlayCard where Actions == EmptyView {
    /// A panel without buttons of its own: its close button is its Cancel.
    init(
        panel title: Text, systemImage: String, colors: [Color], detail: Text? = nil, onCancel: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.init(
            kind: .panel, systemImage: systemImage, colors: colors, title: title, detail: detail, onCancel: onCancel,
            content: content
        ) { EmptyView() }
    }
}
