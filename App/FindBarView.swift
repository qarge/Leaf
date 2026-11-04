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
                Image(systemName: "magnifyingglass").foregroundStyle(Look.muted).accessibilityHidden(true)
                TextField("Find in note", text: $model.query)
                    .textFieldStyle(.plain)
                    .font(.leafBody)
                    .foregroundStyle(model.isBroken ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
                    .focused($focus, equals: .query)
                    .onSubmit { model.onStep(1) }
                    .frame(minWidth: 60)
                    .layoutPriority(-1)  // the field shrinks; the buttons stay
                    .accessibilityLabel(Text("Find in note"))
                    .accessibilityIdentifier("findField")
                Button {
                    model.isRegularExpression.toggle()
                    model.onQuery(model.query)
                } label: {
                    Text(verbatim: ".*")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(
                            model.isRegularExpression ? AnyShapeStyle(Look.brand) : AnyShapeStyle(Look.muted)
                        )
                        .frame(width: 26, height: 22)
                        .contentShape(Capsule())
                }
                .buttonStyle(
                    SoftButtonStyle(shape: Capsule(), isRaised: false, staysPressed: model.isRegularExpression)
                )
                .help(Text("Regular expression"))
                .accessibilityLabel(Text("Regular expression"))
                .accessibilityAddTraits(model.isRegularExpression ? .isSelected : [])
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
                    Image(systemName: "arrow.turn.down.right").foregroundStyle(Look.muted).accessibilityHidden(true)
                    TextField("Replace with", text: $model.replacement)
                        .textFieldStyle(.plain)
                        .font(.leafBody)
                        .frame(minWidth: 60)
                        .layoutPriority(-1)
                        .focused($focus, equals: .replacement)
                        .onSubmit(model.onReplace)
                        .accessibilityLabel(Text("Replace with"))
                        .accessibilityIdentifier("replaceField")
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
