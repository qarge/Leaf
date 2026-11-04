// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// Find, and optionally replace, inside the note. It floats under the toolbar, over the text.
struct FindBarView: View {
    @Bindable var model: FindModel
    @FocusState private var focus: Field?

    private enum Field {
        case query
        case replacement
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                SoftField(title: "Find in note", systemImage: "magnifyingglass", kind: .bare) {
                    TextField("Find in note", text: $model.query)
                        .foregroundStyle(model.isBroken ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
                        .focused($focus, equals: .query)
                        .onSubmit { model.onStep(1) }
                        .accessibilityIdentifier("findField")
                }
                .frame(minWidth: 60)
                .layoutPriority(-1)  // the field shrinks; the buttons stay
                // A text face, `.*`, in the accent while it is on (DS-3.2).
                SoftIconButton(
                    face: .text(".*"), label: "Regular expression", size: Look.IconButtonSize.small, isBordered: false,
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
                    if model.isReplacing { focus = .replacement }
                }
                .accessibilityIdentifier("replaceToggleButton")
                SoftIconButton(
                    systemImage: "xmark", label: "Close", size: Look.IconButtonSize.small, isBordered: false,
                    action: model.onClose
                )
                .accessibilityIdentifier("findCloseButton")
            }
            if model.isReplacing {
                HStack(spacing: 6) {
                    SoftField(title: "Replace with", systemImage: "arrow.turn.down.right", kind: .bare) {
                        TextField("Replace with", text: $model.replacement)
                            .focused($focus, equals: .replacement)
                            .onSubmit(model.onReplace)
                            .accessibilityIdentifier("replaceField")
                    }
                    .frame(minWidth: 60)
                    .layoutPriority(-1)
                    SoftTextButton(title: "Replace", action: model.onReplace)
                        .accessibilityIdentifier("replaceButton")
                    SoftTextButton(title: "All", action: model.onReplaceAll)
                        .accessibilityLabel(Text("Replace All"))
                        .accessibilityIdentifier("replaceAllButton")
                }
            }
        }
        .padding(10)
        .frame(width: 360)
        .glassSurface(in: RoundedRectangle(cornerRadius: 14))
        .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
        .pointerStyle(.default)
        .onChange(of: model.query) { model.onQuery(model.query) }
        .onAppear { focus = .query }
        .onChange(of: model.focusRequest) { focus = .query }
        .onExitCommand(perform: model.onClose)
    }

    private var counter: String {
        model.isBroken
            ? String(localized: "Bad pattern")
            : (model.total == 0 ? String(localized: "No matches") : "\(model.current)/\(model.total)")
    }
}
