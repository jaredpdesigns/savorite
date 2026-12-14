//
//  YearDetailView.swift
//  Savorite
//

import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct YearDetailView: View {
    let title: String
    let albums: [AlbumEntry]
    let musicManager: MusicManager
    let searchText: String
    
    @State private var toastMessage: String?
    @State private var selectedView: AlbumView = .all
    @State private var isExportPopoverPresented = false
    @AppStorage("includePlayCountInJSON") private var includePlayCount = false
    
    enum AlbumView: String, CaseIterable {
        case all = "All Albums"
        case top = "Top Albums"
    }
    
    private let columns = [
        GridItem(.adaptive(minimum: 220, maximum: 280), spacing: 20, alignment: .top)
    ]
    
    private let topAlbumsThreshold = 3
    
    private var filteredAlbums: [AlbumEntry] {
        if searchText.isEmpty {
            return albums
        }
        let lowercasedSearch = searchText.lowercased()
        return albums.filter { album in
            album.album.lowercased().contains(lowercasedSearch) ||
            album.artist.lowercased().contains(lowercasedSearch) ||
            album.sortArtist.lowercased().contains(lowercasedSearch)
        }
    }
    
    private var topAlbums: [AlbumEntry] {
        albums.filter { album in
            if let playCount = musicManager.playCountsByLibraryId[album.libraryId] {
                return playCount >= topAlbumsThreshold
            }
            return false
        }
    }
    
    private var displayedAlbums: [AlbumEntry] {
        let rawList: [AlbumEntry]
        if !searchText.isEmpty {
            rawList = filteredAlbums
        } else {
            switch selectedView {
            case .all:
                rawList = albums
            case .top:
                rawList = topAlbums
            }
        }
        
        return rawList.sorted { lhs, rhs in
            let artistComparison = lhs.sortArtist.localizedCaseInsensitiveCompare(rhs.sortArtist)
            if artistComparison == .orderedSame {
                return lhs.album.localizedCaseInsensitiveCompare(rhs.album) == .orderedAscending
            }
            return artistComparison == .orderedAscending
        }
    }
    
    private var includedAlbums: [AlbumEntry] {
        displayedAlbums.filter { !musicManager.isExcluded($0) }
    }
    
    private var includedCount: Int {
        includedAlbums.count
    }
    
    private var excludedCount: Int {
        displayedAlbums.filter { musicManager.isExcluded($0) }.count
    }
    
    var body: some View {
        VStack(spacing: 0) {
            if searchText.isEmpty {
                Picker("Album Filter", selection: $selectedView) {
                    ForEach(AlbumView.allCases, id: \.self) { view in
                        Text(view.rawValue).tag(view)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal)
                .padding(.top, 12)
                .padding(.bottom, 8)
                .accessibilityLabel("Filter displayed albums")
            }
            
            if selectedView == .top && topAlbums.isEmpty && searchText.isEmpty {
                topAlbumsEmptyState
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 20) {
                        ForEach(displayedAlbums) { album in
                            AlbumCard(
                                album: album,
                                isExcluded: musicManager.isExcluded(album),
                                playCount: musicManager.playCountsByLibraryId[album.libraryId],
                                isArtworkHidden: musicManager.isArtworkHidden
                            ) {
                                musicManager.toggleExclusion(for: album)
                            }
                        }
                    }
                    .padding()
                }
            }
            
            HStack {
                if excludedCount > 0 {
                    Text("\(includedCount) favorites (\(excludedCount) hidden)")
                } else {
                    Text("\(includedCount) favorites")
                }
            }
            .font(.body)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(.bar)
            .accessibilityLabel(
                excludedCount > 0
                ? "\(includedCount) albums included in export, \(excludedCount) albums hidden from export"
                : "\(includedCount) favorite albums"
            )
        }
        .navigationTitle(title)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    isExportPopoverPresented.toggle()
                } label: {
                    Label("Export", systemImage: "square.and.arrow.up")
                }
                .accessibilityLabel("Export options")
                .accessibilityHint("Offers options to copy or download album details in JSON, plain text, or Markdown")
                .popover(isPresented: $isExportPopoverPresented, arrowEdge: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        exportActionButton("Copy as Plain Text", systemImage: "text.page.fill") {
                            copyAsPlainText()
                        }
                        exportActionButton("Copy as Markdown List", systemImage: "list.star") {
                            copyAsMarkdown()
                        }
                        
                        Divider()
                            .padding(.vertical, 4)
                        
                        exportActionButton("Copy as JSON", systemImage: "document.on.document.fill") {
                            copyAsJSON()
                        }
                        exportActionButton("Download JSON", systemImage: "text.document.fill") {
                            downloadJSON()
                        }
                        
                        Divider()
                            .padding(.vertical, 4)
                        
                        Toggle("Include play count", isOn: $includePlayCount)
                            .toggleStyle(.switch)
                    }
                    .padding(8)
                    .frame(minWidth: 280)
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            if let message = toastMessage {
                Text(message)
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.regularMaterial, in: Capsule())
                    .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
                    .padding(.top, 8)
                    .padding(.trailing, 16)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .accessibilityLabel(message)
                    .accessibilityAddTraits(.isStaticText)
                    .accessibilitySortPriority(1)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: toastMessage)
        .onChange(of: searchText) { _, _ in
            selectedView = .all
        }
    }
    
    private func exportActionButton(
        _ title: LocalizedStringKey,
        systemImage: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            isExportPopoverPresented = false
            action()
        } label: {
            Label(title, systemImage: systemImage)
                .font(.body)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .disabled(includedCount == 0)
    }
    
    private func showToast(_ message: String) {
        toastMessage = message
        Task {
            try? await Task.sleep(for: .seconds(2))
            toastMessage = nil
        }
    }
    
    private func copyAsJSON() {
        guard let data = musicManager.exportJSON(
            albums: displayedAlbums,
            includePlayCount: includePlayCount
        ),
              let jsonString = String(data: data, encoding: .utf8) else { return }
        
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(jsonString, forType: .string)
        
        showToast("Copied \(includedCount) albums as JSON")
    }
    
    private func copyAsPlainText() {
        guard !includedAlbums.isEmpty else { return }
        
        let lines = includedAlbums.map { album in
            let url = album.itunesId > 0
            ? "https://music.apple.com/us/album/\(album.itunesId)"
            : ""
            return "“\(album.album)” by \(album.artist): \(url)"
        }
        
        let list = lines.joined(separator: "\n")
        
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(list, forType: .string)
        
        showToast("Copied \(includedAlbums.count) albums as plain text")
    }
    
    private func copyAsMarkdown() {
        guard !includedAlbums.isEmpty else { return }
        
        let lines = includedAlbums.map { album in
            let url = album.itunesId > 0
            ? "https://music.apple.com/us/album/\(album.itunesId)"
            : ""
            return "- “[\(album.album)](\(url))” by \(album.artist)"
        }
        
        let markdown = lines.joined(separator: "\n")
        
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(markdown, forType: .string)
        
        showToast("Copied \(includedAlbums.count) albums as Markdown")
    }
    
    private func downloadJSON() {
        guard let data = musicManager.exportJSON(
            albums: displayedAlbums,
            includePlayCount: includePlayCount
        ) else { return }
        
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "\(title).json"
        panel.canCreateDirectories = true
        
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try data.write(to: url)
                showToast("Saved \(includedCount) albums to \(title).json")
            } catch { }
        }
    }
    
    private var topAlbumsEmptyState: some View {
        VStack(spacing: 24) {
            Label("No Top Albums Yet", systemImage: "heart.slash.fill")
                .font(.largeTitle.bold())
            
            VStack(spacing: 12) {
                Text("Top Albums appear here when you've listened to them at least \(topAlbumsThreshold) times")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                
                Text("Keep listening to discover your favorites!")
                    .foregroundStyle(.secondary)
                    .font(.body)
                    .multilineTextAlignment(.center)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}
