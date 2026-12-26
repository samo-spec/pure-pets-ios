//
//  PPStickerKit.swift
//  Pure Pets
//
//  Created by Codex on 17/07/2026.
//

import SwiftUI
import UIKit
import FirebaseStorage

private enum PPStickerPalette {
    static let accent = Color(
        uiColor: UIColor { traitCollection in
            if traitCollection.userInterfaceStyle == .dark {
                return UIColor(red: 0.710, green: 0.745, blue: 0.720, alpha: 1.0)
            }
            return UIColor(red: 0.145, green: 0.166, blue: 0.165, alpha: 1.0)
        }
    )

    static let fieldSurface = Color(
        uiColor: UIColor { traitCollection in
            if traitCollection.userInterfaceStyle == .dark {
                return UIColor(white: 1.0, alpha: 0.085)
            }
            return UIColor(red: 0.955, green: 0.948, blue: 0.925, alpha: 0.82)
        }
    )
}

private extension Color {
    static var ppStickerAccent: Color { PPStickerPalette.accent }
    static var ppStickerFieldSurface: Color { PPStickerPalette.fieldSurface }
}

@objc(PPChatSticker)
public final class PPChatSticker: NSObject, Identifiable {
    @objc public let storagePath: String
    @objc public let downloadURLString: String
    @objc public let displayName: String

    public var id: String { cacheKey }

    @objc public var cacheKey: String {
        storagePath.isEmpty ? downloadURLString : storagePath
    }

    @objc public init(
        storagePath: String,
        downloadURLString: String,
        displayName: String
    ) {
        self.storagePath = storagePath
        self.downloadURLString = downloadURLString
        self.displayName = displayName
        super.init()
    }
}

private struct PPStickerManifestEntry: Codable {
    let storagePath: String
    let downloadURLString: String
    let displayName: String
}

fileprivate enum PPStickerPickerPhase: Equatable {
    case idle
    case loading
    case ready
    case empty
    case offline
    case failed
}

@objc(PPStickerStore)
public final class PPStickerStore: NSObject, ObservableObject {
    @objc public static let shared = PPStickerStore()

    @Published fileprivate(set) var stickers: [PPChatSticker] = []
    @Published fileprivate var phase: PPStickerPickerPhase = .idle
    @Published fileprivate var isRefreshing = false

    private let workQueue = DispatchQueue(label: "com.purepets.chat.stickers.cache", qos: .userInitiated)
    private var hasLoadedRemoteManifest = false

    private lazy var cacheDirectory: URL = {
        let root = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return root.appendingPathComponent("PPStickerCache", isDirectory: true)
    }()

    private var manifestURL: URL {
        cacheDirectory.appendingPathComponent("stickers.json", isDirectory: false)
    }

    public override init() {
        super.init()
    }

    @objc public func warmStickerCache() {
        refreshStickers(force: false)
    }

    fileprivate func refreshStickers(force: Bool) {
        guard !isRefreshing else { return }
        if hasLoadedRemoteManifest, !force, !stickers.isEmpty { return }

        isRefreshing = true
        if stickers.isEmpty { phase = .loading }

        // The first gallery presentation must not synchronously read and
        // decode a disk manifest on the same thread that handles taps.
        workQueue.async { [weak self] in
            guard let self else { return }
            let cached = self.loadCachedManifest()
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if self.stickers.isEmpty, !cached.isEmpty {
                    self.stickers = cached
                    self.phase = .ready
                }
                self.loadRemoteStickers()
            }
        }
    }

    private func loadRemoteStickers() {
        let folder = Storage.storage().reference().child("stickers")
        listStickerReferences(in: folder) { [weak self] references, error in
            guard let self else { return }

            if let error {
                DispatchQueue.main.async {
                    self.isRefreshing = false
                    self.phase = self.isOfflineError(error) ? .offline : .failed
                }
                return
            }

            self.workQueue.async { [weak self] in
                guard let self else { return }
                let items = references
                    .filter { self.isSupportedStickerReference($0) }
                    .sorted { $0.fullPath.localizedStandardCompare($1.fullPath) == .orderedAscending }

                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    guard !items.isEmpty else {
                        self.isRefreshing = false
                        self.stickers = []
                        self.phase = .empty
                        self.persistManifest([])
                        return
                    }
                    self.resolveDownloadURLs(for: items)
                }
            }
        }
    }

    private func listStickerReferences(
        in folder: StorageReference,
        completion: @escaping ([StorageReference], Error?) -> Void
    ) {
        folder.listAll { result, error in
            if let error {
                completion([], error)
                return
            }

            var references = result?.items ?? []
            let prefixes = result?.prefixes ?? []
            guard !prefixes.isEmpty else {
                completion(references, nil)
                return
            }

            let group = DispatchGroup()
            let lock = NSLock()
            var firstError: Error?

            for prefix in prefixes {
                group.enter()
                self.listStickerReferences(in: prefix) { nestedReferences, nestedError in
                    lock.lock()
                    if let nestedError, firstError == nil {
                        firstError = nestedError
                    }
                    references.append(contentsOf: nestedReferences)
                    lock.unlock()
                    group.leave()
                }
            }

            group.notify(queue: .main) {
                completion(references, firstError)
            }
        }
    }

    @objc(imageForStickerWithStoragePath:downloadURLString:completion:)
    public func imageForSticker(
        storagePath: String,
        downloadURLString: String,
        completion: @escaping (UIImage?) -> Void
    ) {
        AppRemoteImagePipeline.load(
            urlString: downloadURLString,
            cacheKey: storagePath.isEmpty ? nil : storagePath,
            completion: completion
        )
    }

    private func resolveDownloadURLs(for items: [StorageReference]) {
        let group = DispatchGroup()
        let lock = NSLock()
        var resolved: [PPChatSticker] = []

        for item in items {
            group.enter()
            item.downloadURL { url, _ in
                defer { group.leave() }
                guard let url else { return }
                let sticker = PPChatSticker(
                    storagePath: item.fullPath,
                    downloadURLString: url.absoluteString,
                    displayName: item.name
                )
                lock.lock()
                resolved.append(sticker)
                lock.unlock()
            }
        }

        group.notify(queue: .main) {
            let stickers = resolved.sorted {
                $0.storagePath.localizedStandardCompare($1.storagePath) == .orderedAscending
            }

            self.isRefreshing = false
            self.hasLoadedRemoteManifest = true
            self.stickers = stickers
            self.phase = stickers.isEmpty ? .empty : .ready
            self.persistManifest(stickers)
            self.prefetch(stickers)
        }
    }

    private func prefetch(_ stickers: [PPChatSticker]) {
        // Visible gallery cells load on demand. Bound speculative work so
        // opening the sheet cannot enqueue the entire remote catalog at once.
        for sticker in stickers.prefix(12) {
            imageForSticker(
                storagePath: sticker.storagePath,
                downloadURLString: sticker.downloadURLString
            ) { _ in }
        }
    }

    private func persistManifest(_ stickers: [PPChatSticker]) {
        let entries = stickers.map {
            PPStickerManifestEntry(
                storagePath: $0.storagePath,
                downloadURLString: $0.downloadURLString,
                displayName: $0.displayName
            )
        }
        workQueue.async {
            try? FileManager.default.createDirectory(
                at: self.cacheDirectory,
                withIntermediateDirectories: true
            )
            if let data = try? JSONEncoder().encode(entries) {
                try? data.write(to: self.manifestURL, options: .atomic)
            }
        }
    }

    private func loadCachedManifest() -> [PPChatSticker] {
        guard let data = try? Data(contentsOf: manifestURL),
              let entries = try? JSONDecoder().decode(
                [PPStickerManifestEntry].self,
                from: data
              ) else {
            return []
        }

        return entries.map {
            PPChatSticker(
                storagePath: $0.storagePath,
                downloadURLString: $0.downloadURLString,
                displayName: $0.displayName
            )
        }
    }

    private func isSupportedStickerReference(_ reference: StorageReference) -> Bool {
        let name = reference.name
        guard !name.hasPrefix(".") else { return false }
        let ext = (name as NSString).pathExtension.lowercased()
        return ["png", "webp", "gif", "jpg", "jpeg", "heic"].contains(ext)
    }

    private func isOfflineError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            return [
                NSURLErrorNotConnectedToInternet,
                NSURLErrorNetworkConnectionLost,
                NSURLErrorCannotConnectToHost,
                NSURLErrorTimedOut,
                NSURLErrorInternationalRoamingOff,
                NSURLErrorDataNotAllowed
            ].contains(nsError.code)
        }

        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? Error {
            return isOfflineError(underlying)
        }

        return false
    }

}

struct PPStickerPickerSheet: View {
    @ObservedObject private var store = PPStickerStore.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let onSelect: (PPChatSticker) -> Void

    private var columns: [GridItem] {
        [
            GridItem(
                .adaptive(minimum: 74.0, maximum: 96.0),
                spacing: PPSpace.md
            )
        ]
    }

    var body: some View {
        VStack(spacing: 0.0) {
            header

            if store.phase == .offline, !store.stickers.isEmpty {
                offlineBanner
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            content
        }
        .background(sheetBackground)
        .onAppear {
            store.refreshStickers(force: false)
        }
        .modifier(PPStickerSheetPresentationModifier())
    }

    private var header: some View {
        HStack(spacing: PPSpace.sm) {
            VStack(alignment: .leading, spacing: 2.0) {
                Text(localized("chat_stickers_title"))
                    .font(.ppBeirutiBold(size: 22, relativeTo: .title3))
                    .foregroundStyle(Color.ppTextPrimary)
                    .lineLimit(1)
                Text(localized("chat_stickers_subtitle"))
                    .font(.ppBeirutiMedium(size: 13, relativeTo: .caption))
                    .foregroundStyle(Color.ppTextSecondary)
                    .lineLimit(2)
            }

            Spacer(minLength: PPSpace.sm)

            Button {
                store.refreshStickers(force: true)
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 14.0, weight: .semibold))
                    .frame(width: 36.0, height: 36.0)
                    .contentShape(Circle())
            }
            .buttonStyle(PPStickerIconButtonStyle(reduceMotion: reduceMotion))
            .accessibilityLabel(Text(localized("chat_stickers_retry")))

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13.0, weight: .bold))
                    .frame(width: 36.0, height: 36.0)
                    .contentShape(Circle())
            }
            .buttonStyle(PPStickerIconButtonStyle(reduceMotion: reduceMotion))
            .accessibilityLabel(Text(localized("cancel")))
        }
        .padding(.horizontal, PPSpace.lg)
        .padding(.top, PPSpace.lg)
        .padding(.bottom, PPSpace.md)
    }

    @ViewBuilder
    private var content: some View {
        if store.stickers.isEmpty {
            switch store.phase {
            case .loading, .idle:
                stickerStateView(
                    icon: "hourglass",
                    titleKey: "chat_stickers_loading_title",
                    subtitleKey: "chat_stickers_loading_subtitle",
                    showsProgress: true
                )
            case .empty:
                stickerStateView(
                    icon: "face.smiling",
                    titleKey: "chat_stickers_empty_title",
                    subtitleKey: "chat_stickers_empty_subtitle",
                    showsProgress: false
                )
            case .offline:
                retryStateView(
                    icon: "wifi.slash",
                    titleKey: "chat_stickers_offline_title",
                    subtitleKey: "chat_stickers_offline_subtitle"
                )
            case .failed:
                retryStateView(
                    icon: "exclamationmark.triangle",
                    titleKey: "chat_stickers_error_title",
                    subtitleKey: "chat_stickers_error_subtitle"
                )
            case .ready:
                EmptyView()
            }
        } else {
            ScrollView {
                LazyVGrid(columns: columns, spacing: PPSpace.md) {
                    ForEach(store.stickers) { sticker in
                        PPStickerPickerItem(sticker: sticker) {
                            onSelect(sticker)
                            dismiss()
                        }
                    }
                }
                .padding(.horizontal, PPSpace.lg)
                .padding(.top, PPSpace.xs)
                .padding(.bottom, PPSpace.xl)
            }
            .overlay(alignment: .top) {
                if store.isRefreshing {
                    ProgressView()
                        .tint(Color.ppStickerAccent)
                        .padding(.top, PPSpace.xs)
                }
            }
        }
    }

    private var offlineBanner: some View {
        HStack(spacing: PPSpace.xs) {
            Image(systemName: "wifi.slash")
                .font(.system(size: 12.0, weight: .semibold))
            Text(localized("chat_stickers_offline_cached"))
                .font(.ppBeirutiMedium(size: 13, relativeTo: .caption))
                .lineLimit(1)
        }
        .foregroundStyle(Color.ppWarning)
        .padding(.horizontal, PPSpace.md)
        .padding(.vertical, PPSpace.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ppWarning.opacity(0.10))
    }

    private func stickerStateView(
        icon: String,
        titleKey: String,
        subtitleKey: String,
        showsProgress: Bool
    ) -> some View {
        VStack(spacing: PPSpace.md) {
            if showsProgress {
                PPPeekabooMedia(kind: .sticker)
                    .aspectRatio(1, contentMode: .fit)
                    .frame(maxWidth: 88, maxHeight: 88)
                    .layoutPriority(-1)
                    .accessibilityHidden(true)
            } else {
                Image(systemName: icon)
                    .font(.system(size: 32.0, weight: .semibold))
                    .foregroundStyle(Color.ppStickerAccent)
            }

            VStack(spacing: 4.0) {
                Text(localized(titleKey))
                    .font(.ppBeirutiBold(size: 18, relativeTo: .headline))
                    .foregroundStyle(Color.ppTextPrimary)
                Text(localized(subtitleKey))
                    .font(.ppBeirutiMedium(size: 14, relativeTo: .subheadline))
                    .foregroundStyle(Color.ppTextSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
            }
        }
        .padding(.horizontal, PPSpace.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func retryStateView(
        icon: String,
        titleKey: String,
        subtitleKey: String
    ) -> some View {
        VStack(spacing: PPSpace.lg) {
            stickerStateView(
                icon: icon,
                titleKey: titleKey,
                subtitleKey: subtitleKey,
                showsProgress: false
            )
            Button {
                store.refreshStickers(force: true)
            } label: {
                Label(localized("chat_stickers_retry"), systemImage: "arrow.clockwise")
                    .font(.ppBeirutiBold(size: 15, relativeTo: .body))
                    .padding(.horizontal, PPSpace.lg)
                    .frame(height: 44.0)
            }
            .buttonStyle(PPStickerRetryButtonStyle(reduceMotion: reduceMotion))
            .padding(.bottom, PPSpace.xl)
        }
    }

    private var sheetBackground: some View {
        ZStack {
            Rectangle()
                .fill(.regularMaterial)
            Rectangle()
                .fill(
                    Color(
                        uiColor: UIColor { traitCollection in
                            traitCollection.userInterfaceStyle == .dark
                                ? UIColor(red: 0.080, green: 0.086, blue: 0.092, alpha: 0.90)
                                : UIColor(red: 0.990, green: 0.985, blue: 0.968, alpha: 0.92)
                        }
                    )
                )
        }
        .ignoresSafeArea()
    }

    private func localized(_ key: String) -> String {
        NSLocalizedString(key, comment: "")
    }
}

private struct PPStickerPickerItem: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let sticker: PPChatSticker
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            ZStack {
                RoundedRectangle(cornerRadius: 18.0, style: .continuous)
                    .fill(.thinMaterial)
                    .overlay {
                        RoundedRectangle(cornerRadius: 18.0, style: .continuous)
                            .fill(Color.ppStickerFieldSurface.opacity(0.66))
                    }

                AppRemoteImage(
                    urlString: sticker.downloadURLString,
                    cacheKey: sticker.cacheKey,
                    displaySize: CGSize(width: 96, height: 96),
                    contentMode: .fit,
                    showsRetryAction: false
                ) {
                    PPPeekabooMedia(kind: .sticker)
                } failurePlaceholder: {
                    Image(systemName: "photo")
                        .font(.system(size: 20.0, weight: .semibold))
                        .foregroundStyle(Color.ppTextSecondary)
                }
                .padding(PPSpace.sm)
            }
            .aspectRatio(1.0, contentMode: .fit)
            .contentShape(RoundedRectangle(cornerRadius: 18.0, style: .continuous))
        }
        .buttonStyle(PPStickerItemButtonStyle(reduceMotion: reduceMotion))
        .accessibilityLabel(Text(NSLocalizedString("chat_stickers_send_accessibility", comment: "")))
    }
}

private struct PPStickerIconButtonStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color.ppStickerAccent)
            .background(Color.ppStickerFieldSurface, in: Circle())
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.94 : 1.0))
            .opacity(configuration.isPressed ? 0.76 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

private struct PPStickerRetryButtonStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .background(Color.ppStickerAccent, in: Capsule(style: .continuous))
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.97 : 1.0))
            .opacity(configuration.isPressed ? 0.84 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

private struct PPStickerItemButtonStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.965 : 1.0))
            .shadow(
                color: .black.opacity(configuration.isPressed ? 0.06 : 0.10),
                radius: configuration.isPressed ? 6.0 : 12.0,
                x: 0.0,
                y: configuration.isPressed ? 2.0 : 6.0
            )
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

private struct PPStickerSheetPresentationModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 16.0, *) {
            content
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        } else {
            content
        }
    }
}

// MARK: - Messaging sticker gallery

/// A focused sticker gallery. Selection stays local until the user explicitly
/// sends; the original PPChatSticker then enters the existing chat pipeline once.
struct PPMessageStickerStage: View {
    @ObservedObject private var store = PPStickerStore.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var searchFocused: Bool

    @State private var selectedID: String?
    @State private var searchText = ""
    @State private var pendingMessageID: String?
    @State private var isSending = false
    @State private var didSend = false
    @State private var sendFailed = false
    @State private var isVisible = false

    let onSelect: (PPChatSticker, String, @escaping (Result<Void, Error>) -> Void) -> Void

    private var selected: PPChatSticker? {
        store.stickers.first { $0.id == selectedID }
    }

    private var filteredStickers: [PPChatSticker] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return store.stickers }
        return store.stickers.filter { stickerName($0).localizedStandardContains(query) }
    }

    private var columns: [GridItem] {
        let minimum: CGFloat = dynamicTypeSize.isAccessibilitySize ? 116 : 76
        let maximum: CGFloat = dynamicTypeSize.isAccessibilitySize ? 160 : 112
        return [GridItem(.adaptive(minimum: minimum, maximum: maximum), spacing: 12)]
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            if !store.stickers.isEmpty {
                searchField

                if store.phase == .offline || store.phase == .failed {
                    retainedBanner
                }

                if filteredStickers.isEmpty {
                    noSearchResults
                } else {
                    stickerGrid
                }
            } else {
                emptyContent
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.ppBackground.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let selected {
                selectedDock(for: selected)
            }
        }
        .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
        .environment(\.locale, Locale(identifier: Language.currentLanguageCode() ?? "en"))
        .modifier(PPStickerStagePresentation(expandToLarge: searchFocused))
        .interactiveDismissDisabled(isSending)
        .onAppear {
            isVisible = true
            store.refreshStickers(force: false)
        }
        .onDisappear {
            isVisible = false
            searchFocused = false
        }
        .onChange(of: store.stickers.map(\.id)) { ids in
            if let selectedID, !ids.contains(selectedID) {
                self.selectedID = nil
                pendingMessageID = nil
                sendFailed = false
            }
        }
        .onChange(of: scenePhase) { phase in
            guard phase != .active else { return }
            searchFocused = false
        }
        .accessibilityIdentifier("pp.messaging.sticker-stage")
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(copy("chat_stickers_title"))
                    .font(.ppBeirutiBold(size: 26, relativeTo: .title2))
                    .foregroundStyle(Color.ppTextPrimary)
                    .accessibilityAddTraits(.isHeader)

                Text(copy("chat_sticker_picker_subtitle"))
                    .font(.ppBeirutiRegular(size: 14, relativeTo: .subheadline))
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                searchFocused = false
                store.refreshStickers(force: true)
            } label: {
                Group {
                    if store.isRefreshing {
                        ProgressView().tint(Color.ppTextPrimary)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 15, weight: .semibold))
                    }
                }
                .frame(width: 42, height: 42)
                .background(Color.ppSurface, in: Circle())
                .contentShape(Circle())
            }
            .buttonStyle(PPStickerGalleryPressStyle())
            .disabled(store.isRefreshing || isSending || didSend)
            .accessibilityLabel(copy("chat_stickers_retry"))
            .accessibilityIdentifier("pp.sticker.refresh")

            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .frame(width: 42, height: 42)
                    .background(Color.ppSurface, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(PPStickerGalleryPressStyle())
            .disabled(isSending || didSend)
            .accessibilityLabel(copy("Close"))
        }
        .foregroundStyle(Color.ppTextPrimary)
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 14)
    }

    // MARK: Search

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Color.ppTextSecondary)
                .accessibilityHidden(true)

            TextField(copy("chat_sticker_picker_search"), text: $searchText)
                .font(.ppBeirutiMedium(size: 15, relativeTo: .body))
                .foregroundStyle(Color.ppTextPrimary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($searchFocused)
                .accessibilityIdentifier("pp.sticker.search")

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(Color.ppTextSecondary)
                        .frame(width: 32, height: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(copy("chat_sticker_picker_clear_search"))
            }
        }
        .padding(.leading, 15)
        .padding(.trailing, 8)
        .frame(height: 48)
        .background(
            Color.ppSurface,
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.ppSurfaceBorder.opacity(0.62), lineWidth: 0.8)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 14)
    }

    // MARK: Collection

    private var stickerGrid: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(filteredStickers) { sticker in
                    PPStickerGalleryCell(
                        sticker: sticker,
                        name: stickerName(sticker),
                        isSelected: selectedID == sticker.id,
                        selectedValue: copy("chat_sticker_picker_selected"),
                        hint: copy("chat_sticker_stage_preview_hint")
                    ) {
                        select(sticker)
                    }
                    .disabled(isSending || didSend)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 24)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("pp.sticker.collection")
    }

    private var noSearchResults: some View {
        VStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 28, weight: .regular))
                .foregroundStyle(Color.ppTextSecondary)
                .accessibilityHidden(true)

            Text(copy("chat_sticker_picker_no_results"))
                .font(.ppBeirutiSemiBold(size: 18, relativeTo: .headline))
                .foregroundStyle(Color.ppTextPrimary)

            Text(copy("chat_sticker_picker_no_results_detail"))
                .font(.ppBeirutiRegular(size: 14, relativeTo: .subheadline))
                .foregroundStyle(Color.ppTextSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                searchText = ""
            } label: {
                Text(copy("chat_sticker_picker_clear_search"))
                    .font(.ppBeirutiSemiBold(size: 14, relativeTo: .body))
                    .foregroundStyle(Color.ppPrimary)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PPStickerGalleryPressStyle())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(28)
        .multilineTextAlignment(.center)
    }

    private var retainedBanner: some View {
        HStack(spacing: 9) {
            Image(systemName: store.phase == .offline ? "wifi.slash" : "arrow.clockwise")
                .font(.system(size: 12, weight: .semibold))
                .accessibilityHidden(true)

            Text(copy(store.phase == .offline
                      ? "chat_stickers_offline_cached"
                      : "chat_sticker_stage_retained"))
                .font(.ppBeirutiMedium(size: 13, relativeTo: .caption))
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .foregroundStyle(Color.ppTextSecondary)
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
        .accessibilityElement(children: .combine)
    }

    // MARK: Empty, loading and failure states

    private var emptyContent: some View {
        VStack(spacing: 14) {
            if store.phase == .loading || store.phase == .idle {
                PPPeekabooMedia(kind: .sticker)
                    .aspectRatio(1, contentMode: .fit)
                    .frame(maxWidth: 104, maxHeight: 104)
                    .layoutPriority(-1)
                    .accessibilityHidden(true)
            } else {
                Image(systemName: emptyIcon)
                    .font(.system(size: 34, weight: .regular))
                    .foregroundStyle(Color.ppTextSecondary)
                    .accessibilityHidden(true)
            }

            Text(copy(emptyTitleKey))
                .font(.ppBeirutiSemiBold(size: 19, relativeTo: .title3))
                .foregroundStyle(Color.ppTextPrimary)
                .multilineTextAlignment(.center)

            Text(copy(emptyDetailKey))
                .font(.ppBeirutiRegular(size: 14, relativeTo: .subheadline))
                .foregroundStyle(Color.ppTextSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if store.phase != .loading && store.phase != .idle {
                Button {
                    store.refreshStickers(force: true)
                } label: {
                    Label(copy("chat_stickers_retry"), systemImage: "arrow.clockwise")
                        .font(.ppBeirutiSemiBold(size: 14, relativeTo: .body))
                        .foregroundStyle(Color.ppAccentText)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 44)
                        .background(Color.ppPrimary, in: Capsule(style: .continuous))
                }
                .buttonStyle(PPStickerGalleryPressStyle())
                .disabled(store.isRefreshing)
            }
        }
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(28)
    }

    private var emptyIcon: String {
        switch store.phase {
        case .offline: return "wifi.slash"
        case .failed: return "exclamationmark.triangle"
        default: return "face.smiling"
        }
    }

    private var emptyTitleKey: String {
        switch store.phase {
        case .loading, .idle: return "chat_stickers_loading_title"
        case .empty, .ready: return "chat_stickers_empty_title"
        case .offline: return "chat_stickers_offline_title"
        case .failed: return "chat_stickers_error_title"
        }
    }

    private var emptyDetailKey: String {
        switch store.phase {
        case .loading, .idle: return "chat_stickers_loading_subtitle"
        case .empty, .ready: return "chat_sticker_stage_empty_detail"
        case .offline: return "chat_stickers_offline_subtitle"
        case .failed: return "chat_stickers_error_subtitle"
        }
    }

    // MARK: Selected sticker and primary action

    private func selectedDock(for sticker: PPChatSticker) -> some View {
        VStack(spacing: 8) {
            if sendFailed {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .accessibilityHidden(true)

                    Text(copy("chat_sticker_stage_send_failed_detail"))
                        .font(.ppBeirutiMedium(size: 13, relativeTo: .caption))
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 0)
                }
                .foregroundStyle(Color.ppError)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("pp.sticker.send-error")
            }

            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 17, style: .continuous)
                        .fill(Color.ppSurface)
                    stickerArtwork(sticker, size: 56, retryable: false)
                }
                .frame(width: 64, height: 64)
                .overlay {
                    RoundedRectangle(cornerRadius: 17, style: .continuous)
                        .strokeBorder(Color.ppSurfaceBorder.opacity(0.7), lineWidth: 0.8)
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(copy("chat_sticker_picker_selected"))
                        .font(.ppBeirutiMedium(size: 12, relativeTo: .caption))
                        .foregroundStyle(Color.ppTextSecondary)

                    Text(stickerName(sticker))
                        .font(.ppBeirutiSemiBold(size: 15, relativeTo: .subheadline))
                        .foregroundStyle(Color.ppTextPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button { commit(sticker) } label: {
                    HStack(spacing: 8) {
                        if isSending {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.white)
                        } else {
                            Image(systemName: sendFailed ? "arrow.clockwise" : "paperplane.fill")
                                .font(.system(size: 14, weight: .bold))
                                .accessibilityHidden(true)
                        }

                        Text(copy(isSending
                                  ? "chat_sticker_stage_sending"
                                  : sendFailed
                                      ? "chat_passage_retry"
                                      : "chat_sticker_stage_send"))
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.ppBeirutiBold(size: 15, relativeTo: .headline))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(minWidth: 136, minHeight: 52)
                    .background(
                        isSending ? Color.ppPressedAction : Color.ppPrimary,
                        in: Capsule(style: .continuous)
                    )
                    .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(PPStickerGalleryPressStyle())
                .disabled(isSending || didSend)
                .accessibilityLabel(copy(isSending
                                         ? "chat_sticker_stage_sending"
                                         : sendFailed
                                             ? "chat_passage_retry"
                                             : "chat_sticker_stage_send"))
                .accessibilityIdentifier("pp.sticker.send")
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .background {
            Color.ppSurface
                .overlay(alignment: .top) {
                    Rectangle().fill(Color.ppSurfaceBorder).frame(height: 1)
                }
                .ignoresSafeArea(edges: .bottom)
        }
        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        .animation(
            reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.88),
            value: selectedID
        )
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: sendFailed)
    }

    private func stickerArtwork(_ sticker: PPChatSticker, size: CGFloat, retryable: Bool) -> some View {
        AppRemoteImage(
            urlString: sticker.downloadURLString,
            cacheKey: sticker.cacheKey,
            displaySize: CGSize(width: size, height: size),
            contentMode: .fit,
            showsRetryAction: retryable
        ) {
            PPPeekabooMedia(kind: .sticker)
        } failurePlaceholder: {
            Image(systemName: "photo")
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(Color.ppTextSecondary)
        }
        .frame(width: size, height: size)
    }

    // MARK: Interaction

    private func select(_ sticker: PPChatSticker) {
        guard !isSending, !didSend, selectedID != sticker.id else { return }
        searchFocused = false
        pendingMessageID = nil
        sendFailed = false
        withAnimation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.86)) {
            selectedID = sticker.id
        }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    private func commit(_ sticker: PPChatSticker) {
        // The CTA is rendered only for a selected sticker. Capture that exact
        // value instead of resolving it again from a store that may refresh
        // between the render and the tap. A visible button tap must never be
        // silently discarded by a view-lifecycle or scene-phase check.
        guard !isSending, !didSend else { return }

        searchFocused = false
        let messageID = pendingMessageID ?? UUID().uuidString
        pendingMessageID = messageID
        isSending = true
        sendFailed = false
        UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.7)

        onSelect(sticker, messageID) { result in
            DispatchQueue.main.async {
                guard isVisible else { return }
                isSending = false

                switch result {
                case .success:
                    didSend = true
                    pendingMessageID = nil
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    if reduceMotion {
                        dismiss()
                    } else {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                            guard isVisible else { return }
                            dismiss()
                        }
                    }

                case .failure:
                    sendFailed = true
                    UINotificationFeedbackGenerator().notificationOccurred(.error)
                }
            }
        }
    }

    private func stickerName(_ sticker: PPChatSticker) -> String {
        let raw = sticker.displayName.removingPercentEncoding ?? sticker.displayName
        let name = (raw as NSString).deletingPathExtension
            .replacingOccurrences(of: "_", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? copy("chat_sticker_stage_unnamed") : name
    }

    private func copy(_ key: String) -> String {
        Language.get(key, alter: key) ?? NSLocalizedString(key, comment: "")
    }
}

/// Stable, independent image loading keeps a selected grid cell from sharing
/// view identity with the preview in the bottom send dock.
private struct PPStickerGalleryCell: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let sticker: PPChatSticker
    let name: String
    let isSelected: Bool
    let selectedValue: String
    let hint: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                GeometryReader { geometry in
                    let side = min(geometry.size.width, geometry.size.height)
                    ZStack(alignment: .topTrailing) {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(Color.ppSurface)

                        AppRemoteImage(
                            urlString: sticker.downloadURLString,
                            cacheKey: sticker.cacheKey,
                            displaySize: CGSize(width: side * 0.76, height: side * 0.76),
                            contentMode: .fit,
                            showsRetryAction: false
                        ) {
                            PPPeekabooMedia(kind: .sticker)
                        } failurePlaceholder: {
                            Image(systemName: "photo")
                                .font(.system(size: 20, weight: .regular))
                                .foregroundStyle(Color.ppTextSecondary)
                        }
                        .frame(width: side * 0.80, height: side * 0.80)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                        if isSelected {
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .fill(Color.ppPrimary.opacity(0.045))

                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(Color.ppPrimary, lineWidth: 1.8)

                            Image(systemName: "checkmark")
                                .font(.system(size: 10, weight: .heavy))
                                .foregroundStyle(.white)
                                .frame(width: 24, height: 24)
                                .background(Color.ppPrimary, in: Circle())
                                .overlay {
                                    Circle().strokeBorder(Color.ppSurface, lineWidth: 2)
                                }
                                .padding(7)
                        }
                    }
                    .frame(width: geometry.size.width, height: geometry.size.height)
                }
                .aspectRatio(1, contentMode: .fit)

                Text(name)
                    .font(.ppBeirutiMedium(size: 12, relativeTo: .caption))
                    .foregroundStyle(isSelected ? Color.ppTextPrimary : Color.ppTextSecondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PPStickerGalleryPressStyle())
        .scaleEffect(isSelected && !reduceMotion ? 1.012 : 1)
        .animation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.78), value: isSelected)
        .accessibilityLabel(Text(name))
        .accessibilityValue(Text(isSelected ? selectedValue : ""))
        .accessibilityHint(Text(hint))
        .accessibilityIdentifier("pp.sticker.preview.\(sticker.id)")
    }
}

private struct PPStickerGalleryPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion ? 1 : (configuration.isPressed ? 0.965 : 1))
            .opacity(configuration.isPressed ? 0.84 : 1)
            .animation(
                reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.84),
                value: configuration.isPressed
            )
    }
}

private struct PPStickerStagePresentation: ViewModifier {
    let expandToLarge: Bool

    func body(content: Content) -> some View {
        if #available(iOS 16.0, *) {
            content.modifier(PPStickerStageDetentsModifier(expandToLarge: expandToLarge))
        } else {
            content
        }
    }
}

@available(iOS 16.0, *)
private struct PPStickerStageDetentsModifier: ViewModifier {
    let expandToLarge: Bool
    @State private var selectedDetent: PresentationDetent = .medium

    func body(content: Content) -> some View {
        content
            .presentationDetents([.medium, .large], selection: $selectedDetent)
            .presentationDragIndicator(.visible)
            .onChange(of: expandToLarge) { focused in
                if focused {
                    selectedDetent = .large
                }
            }
    }
}
