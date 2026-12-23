import SwiftUI

// A realistic modern SwiftUI screen that must produce zero findings.
//
// Earlier versions validated the analyzer's clean path against a 20-line List,
// so a false positive on current idiom went unnoticed. This fixture exercises
// Observation ownership, value-driven navigation, scroll target alignment,
// structured concurrency with explicit cancellation, availability gating, and a
// Reduce Motion path.

struct ModernFeedRow: Identifiable, Sendable {
    let id: UUID
    let titleKey: LocalizedStringResource
    let detailKey: LocalizedStringResource
}

@Observable
@MainActor
final class ModernFeedModel {
    enum Phase: Equatable {
        case loading
        case loaded([ModernFeedRow])
        case empty
        case failed(String)
    }

    var phase: Phase = .loading
    var selection: ModernFeedRow.ID?

    private let loader: ModernFeedLoading

    init(loader: ModernFeedLoading) {
        self.loader = loader
    }

    func load() async {
        phase = .loading
        do {
            var collected: [ModernFeedRow] = []
            for try await page in loader.pages() {
                if Task.isCancelled { return }
                collected.append(contentsOf: page)
            }
            phase = collected.isEmpty ? .empty : .loaded(collected)
        } catch is CancellationError {
            return
        } catch {
            phase = .failed(String(describing: error))
        }
    }
}

protocol ModernFeedLoading: Sendable {
    func pages() -> AsyncThrowingStream<[ModernFeedRow], Error>
}

@available(iOS 17.0, *)
struct ModernFeedScreen: View {
    // @Observable state is owned with @State, not @StateObject.
    @State private var model: ModernFeedModel
    @State private var path: [ModernFeedRow.ID] = []
    // Retry bumps a token instead of launching a detached Task, so the reload is
    // owned by the view lifecycle and a previous load is cancelled on retry.
    @State private var reloadToken = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(loader: ModernFeedLoading) {
        _model = State(initialValue: ModernFeedModel(loader: loader))
    }

    var body: some View {
        NavigationStack(path: $path) {
            content
                .navigationTitle(Text(.init("feed.title")))
                .navigationDestination(for: ModernFeedRow.ID.self) { identifier in
                    ModernFeedDetailScreen(rowID: identifier)
                }
        }
        .task(id: reloadToken) { await model.load() }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView()
                .controlSize(.large)
                .accessibilityLabel(Text(.init("feed.loading")))
        case let .loaded(rows):
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(rows) { row in
                        ModernFeedCard(row: row, isSelected: model.selection == row.id)
                            .onTapGesture { model.selection = row.id }
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAction { model.selection = row.id }
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 16)
            }
            .scrollTargetBehavior(.viewAligned)
            .animation(reduceMotion ? nil : .snappy(duration: 0.24), value: model.selection)
        case .empty:
            ContentUnavailableView {
                Label(Text(.init("feed.empty.title")), systemImage: "tray")
            } description: {
                Text(.init("feed.empty.description"))
            }
        case let .failed(reason):
            VStack(spacing: 12) {
                Text(.init("feed.error.title"))
                    .font(.headline)
                Text(verbatim: reason)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button {
                    reloadToken += 1
                } label: {
                    Text(.init("feed.error.retry"))
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(24)
        }
    }
}

@available(iOS 17.0, *)
private struct ModernFeedCard: View {
    let row: ModernFeedRow
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(row.titleKey)
                .font(.headline)
                .lineLimit(2)
            Text(row.detailKey)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(isSelected ? Color.accentColor.opacity(0.12) : Color(.secondarySystemBackground))
        .clipShape(.rect(cornerRadius: 16))
    }
}

@available(iOS 17.0, *)
private struct ModernFeedDetailScreen: View {
    let rowID: ModernFeedRow.ID

    var body: some View {
        Text(verbatim: rowID.uuidString)
            .textSelection(.enabled)
            .padding(.horizontal, 20)
            .navigationTitle(Text(.init("feed.detail.title")))
    }
}
