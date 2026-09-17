// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import Search
import SwiftUI

/// State of search (⌘P) inside the sheet.
@Observable
final class QuickOpenModel {
    var query = ""
    var results: [SearchResult] = []
    var selection: URL?
    /// Bumped each time search is shown, so the field takes keyboard focus again.
    var focusRequest = 0

    @ObservationIgnored var search: (String) async -> [SearchResult] = { _ in [] }
    @ObservationIgnored var onOpen: (SearchResult) -> Void = { _ in }
    @ObservationIgnored var onClose: () -> Void = {}

    func refresh() async {
        let query = query
        let results = await search(query)
        guard query == self.query else { return }  // a newer query is on its way
        self.results = results
        selection = results.first?.url
    }

    func moveSelection(by step: Int) {
        guard !results.isEmpty else { return }
        let index = results.firstIndex { $0.url == selection } ?? 0
        selection = results[min(max(index + step, 0), results.count - 1)].url
    }

    func openSelection() {
        if let result = results.first(where: { $0.url == selection }) { onOpen(result) }
    }
}

struct QuickOpenView: View {
    @Bindable var model: QuickOpenModel
    @FocusState private var fieldFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search notes", text: $model.query)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .focused($fieldFocused)
                    .onSubmit { model.openSelection() }
                    .onKeyPress(.upArrow) {
                        model.moveSelection(by: -1)
                        return .handled
                    }
                    .onKeyPress(.downArrow) {
                        model.moveSelection(by: 1)
                        return .handled
                    }
                    .accessibilityIdentifier("searchField")
            }
            .padding(.horizontal, 14)
            .frame(height: 40)
            .glassSurface(in: Capsule())
            .padding(.horizontal, 12)
            .padding(.top, 6)
            .padding(.bottom, 8)

            if model.results.isEmpty {
                Text(model.query.isEmpty ? "No notes yet" : "No matching notes")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(model.results) { result in
                                ResultRow(result: result, selected: result.url == model.selection)
                                    .id(result.url)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        model.selection = result.url
                                        model.onOpen(result)
                                    }
                                    .accessibilityElement(children: .ignore)
                                    .accessibilityAddTraits(.isButton)
                                    .accessibilityIdentifier("searchResult")
                                    .accessibilityLabel(Text(verbatim: result.title))
                                    .accessibilityValue(Text(verbatim: result.snippet ?? ""))
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.bottom, 12)
                    }
                    .onChange(of: model.selection) { _, selection in
                        if let selection { proxy.scrollTo(selection) }
                    }
                }
            }
        }
        .task(id: model.query) { await model.refresh() }
        .onAppear { fieldFocused = true }
        .onChange(of: model.focusRequest) { fieldFocused = true }
        .onExitCommand { model.onClose() }
    }
}

private struct ResultRow: View {
    let result: SearchResult
    let selected: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(highlighted(result.title, result.titleMatches)).fontWeight(.medium).lineLimit(1)
                if let snippet = result.snippet {
                    Text(highlighted(snippet, result.snippetMatches))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            RelativeDateText(date: result.modified)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background {
            if selected { RoundedRectangle(cornerRadius: 10).fill(Color.accentColor.opacity(0.18)) }
        }
    }

    /// `text` with the matched UTF-16 ranges in the accent color.
    private func highlighted(_ text: String, _ ranges: [Range<Int>]) -> AttributedString {
        var attributed = AttributedString(text)
        for range in ranges {
            guard let stringRange = Range(NSRange(range), in: text),
                let attributedRange = Range(stringRange, in: attributed)
            else { continue }
            attributed[attributedRange].foregroundColor = .accentColor
            attributed[attributedRange].inlinePresentationIntent = .stronglyEmphasized
        }
        return attributed
    }
}
