// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// Find, and optionally replace, inside the note. It floats under the toolbar, over the text.
struct FindBarView: View {
    private enum Field {
        case query
        case replacement
    }

    /// The bar's width, in points.
    private static let width: CGFloat = 360
    /// A field at its narrowest, in points: it gives way before the buttons do.
    private static let fieldMinWidth: CGFloat = 60

    /// The fields, the count and what the buttons do.
    @Bindable var model: FindModel
    @FocusState private var focus: Field?

    var body: some View {
        VStack(spacing: Look.Space.m) {
            HStack(spacing: Look.Space.s) {
                SoftField(title: "Find in Note", systemImage: "magnifyingglass", kind: .bare) {
                    TextField("Find in Note", text: $model.query)
                        .foregroundStyle(model.isBroken ? AnyShapeStyle(Look.danger) : AnyShapeStyle(.primary))
                        .focused($focus, equals: .query)
                        .onSubmit { model.onStep(1) }
                        .accessibilityIdentifier("findField")
                }
                .frame(minWidth: Self.fieldMinWidth)
                .layoutPriority(-1)  // the field shrinks; the buttons stay
                // A text face, `.*`, in the accent while it is on (DS-3.2).
                SoftIconButton(
                    face: .text(".*"), label: "Regular Expression", size: Look.IconButtonSize.small, isBordered: false,
                    tint: model.isRegularExpression ? Look.accent : Look.muted, staysPressed: model.isRegularExpression
                ) {
                    model.isRegularExpression.toggle()
                    model.onQuery(model.query)
                }
                .accessibilityIdentifier("regexButton")
                HStack(spacing: 0) {
                    SoftIconButton(
                        systemImage: "chevron.left", label: "Find Previous", size: Look.IconButtonSize.small,
                        isBordered: false
                    ) {
                        model.onStep(-1)
                    }
                    SoftIconButton(
                        systemImage: "chevron.right", label: "Find Next", size: Look.IconButtonSize.small,
                        isBordered: false
                    ) {
                        model.onStep(1)
                    }
                }
                if !model.query.isEmpty {
                    Text(counter)
                        .font(.leafCaption)
                        .monospacedDigit()
                        .foregroundStyle(Look.muted)
                        .fixedSize()
                        .accessibilityElement()
                        .accessibilityAddTraits(.isStaticText)
                        .accessibilityLabel(Text(verbatim: counter))
                        .accessibilityIdentifier("findCounter")
                }
                SoftIconButton(
                    systemImage: "arrow.2.squarepath", label: "Replace", size: Look.IconButtonSize.small,
                    isBordered: false,
                    staysPressed: model.isReplacing
                ) {
                    model.onToggleReplace()
                    // The field comes with this change: asked at once, it is not there yet (CV-11.6).
                    if model.isReplacing { DispatchQueue.main.async { focus = .replacement } }
                }
                .accessibilityIdentifier("replaceToggleButton")
                SoftIconButton(
                    systemImage: "xmark", label: "Close", size: Look.IconButtonSize.small, isBordered: false,
                    action: model.onDismiss
                )
                .accessibilityIdentifier("findCloseButton")
            }
            if model.isReplacing {
                HStack(spacing: Look.Space.s) {
                    SoftField(title: "Replace with", systemImage: "arrow.turn.down.right", kind: .bare) {
                        TextField("Replace with", text: $model.replacement)
                            .focused($focus, equals: .replacement)
                            .onSubmit(model.onReplace)
                            .accessibilityIdentifier("replaceField")
                    }
                    .frame(minWidth: Self.fieldMinWidth)
                    .layoutPriority(-1)
                    SoftTextButton(title: "Replace", action: model.onReplace)
                        .accessibilityIdentifier("replaceButton")
                    SoftTextButton(title: "All", action: model.onReplaceAll)
                        .accessibilityLabel(Text("Replace All"))
                        .accessibilityIdentifier("replaceAllButton")
                }
            }
        }
        .padding(Look.Space.l)
        .frame(width: Self.width)
        .glassSurface(in: RoundedRectangle(cornerRadius: Look.Radius.medium))
        .shadow(color: Look.Shadow.menu.color, radius: Look.Shadow.menu.radius, y: Look.Shadow.menu.y)
        .pointerStyle(.default)
        .onChange(of: model.query) { model.onQuery(model.query) }
        .onAppear { DispatchQueue.main.async { focus = .query } }  // once the field is there (CV-11.6)
        .onChange(of: model.focusRequest) { focus = .query }
        .tabGoesRound(model.isReplacing ? [.query, .replacement] : [.query], focus: $focus)
        .onExitCommand(perform: model.onDismiss)
    }

    private var counter: String {
        model.isBroken
            ? String(localized: "Bad expression")
            : model.total == 0
                ? String(localized: "No matches")
                : String(
                    localized: "\(model.current)/\(model.total)",
                    comment: "The find bar's counter: the match at the caret, then how many there are")
    }
}
