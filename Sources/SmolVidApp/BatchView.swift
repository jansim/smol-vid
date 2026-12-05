import QuickLookThumbnailing
import SmolVidCore
import SwiftUI
import UniformTypeIdentifiers

/// Several files added together, such as a folder: one row each, with what compressing it did.
///
/// A scroll view of cards rather than a `List`: the table's striped rows clashed with the translucent window,
/// and kept drawing stripes past the last row when overscrolled.
struct BatchView: View {
    @Environment(AppModel.self) private var model
    @State private var selection = Set<VideoItem.ID>()
    /// Where a Shift-click range starts.
    @State private var anchor: VideoItem.ID?

    var body: some View {
        VStack(spacing: 10) {
            BatchSummary(items: model.items)
                .padding(.horizontal, 24)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(model.items.enumerated()), id: \.element.id) { index, item in
                        if index > 0 {
                            Divider().padding(.leading, 64).padding(.trailing, 12)
                        }
                        BatchRow(item: item, isSelected: selection.contains(item.id))
                            .contentShape(Rectangle())
                            // The double-click runs alongside the single click rather than ahead of it,
                            // so selecting doesn't wait to see whether a second click follows.
                            .onTapGesture { click(item) }
                            .simultaneousGesture(TapGesture(count: 2).onEnded { open(item) })
                            .contextMenu { menu(for: item) }
                    }
                }
                .padding(4)
                .background {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(.background.opacity(0.55))
                        .overlay {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                        }
                        .shadow(color: .black.opacity(0.06), radius: 3, y: 1)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 14)
            }
            // Only bounce when there is something to scroll to.
            .scrollBounceBehavior(.basedOnSize)
            .mask {
                // Fade rows out under the controls instead of cutting them off.
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: 12)
                }
            }
        }
        .padding(.top, 8)
        .focusable()
        .focusEffectDisabled()
        .onDeleteCommand {
            guard !model.isCompressing else { return }
            items(selection).forEach(model.remove)
            selection = []
        }
        .onChange(of: model.items.map(\.id)) { _, ids in
            selection.formIntersection(ids)
        }
    }

    /// Click selects one row, Command-click toggles a row, Shift-click selects a range.
    private func click(_ item: VideoItem) {
        // The second click of a double-click opens; the first already selected.
        guard (NSApp.currentEvent?.clickCount ?? 1) < 2 else { return }
        let flags = NSEvent.modifierFlags
        if flags.contains(.command) {
            if selection.remove(item.id) == nil { selection.insert(item.id) }
            anchor = item.id
        } else if flags.contains(.shift), let anchor,
                  let from = model.items.firstIndex(where: { $0.id == anchor }),
                  let to = model.items.firstIndex(where: { $0.id == item.id }) {
            selection = Set(model.items[min(from, to)...max(from, to)].map(\.id))
        } else {
            selection = [item.id]
            anchor = item.id
        }
    }

    /// The menu acts on the selection when the row is part of it, else on the row alone.
    @ViewBuilder private func menu(for item: VideoItem) -> some View {
        let items = selection.contains(item.id) ? items(selection) : [item]
        Button("Open") { items.forEach(open) }
        Button("Show in Finder") {
            NSWorkspace.shared.activateFileViewerSelecting(items.map(file))
        }
        let revertible = items.filter { model.canRevert($0) }
        Button(revertible.count > 1 ? "Revert \(revertible.count) Files to Originals" : "Revert to Original") {
            model.revert(revertible)
        }
        .disabled(revertible.isEmpty)
        Divider()
        Button("Remove from List") {
            items.forEach(model.remove)
            selection.subtract(items.map(\.id))
        }
        .disabled(model.isCompressing)
    }

    private func items(_ ids: Set<VideoItem.ID>) -> [VideoItem] {
        model.items.filter { ids.contains($0.id) }
    }

    /// The compressed file once there is one, the original before.
    private func file(_ item: VideoItem) -> URL {
        if let result = item.result, !result.keptOriginal { return result.outputURL }
        return item.url
    }

    private func open(_ item: VideoItem) {
        NSWorkspace.shared.open(file(item))
    }
}

/// How many files there are, and what compressing them saved so far.
private struct BatchSummary: View {
    let items: [VideoItem]

    var body: some View {
        let total = items.reduce(Int64(0)) { $0 + $1.originalSize }
        let results = items.compactMap(\.result)
        let before = results.reduce(Int64(0)) { $0 + $1.originalSize }
        let saved = results.reduce(Int64(0)) { $0 + $1.savedBytes }
        HStack {
            Text("\(items.count) files · \(Format.bytes(total))")
            Spacer()
            if !results.isEmpty {
                let fraction = before > 0 ? Double(saved) / Double(before) : 0
                Text("\(results.count) compressed, \(Format.bytes(saved)) saved (−\(Format.percent(fraction)))")
            }
        }
        .font(.callout.monospacedDigit())
        .foregroundStyle(.secondary)
    }
}

private struct BatchRow: View {
    @Environment(\.displayScale) private var displayScale
    let item: VideoItem
    let isSelected: Bool
    @State private var thumbnail: NSImage?
    @State private var isHovering = false

    private static let videoIcon = NSWorkspace.shared.icon(for: .movie)
    private static let thumbnailSize = CGSize(width: 40, height: 40)

    var body: some View {
        HStack(spacing: 12) {
            preview
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(item.url.deletingLastPathComponent().path(percentEncoded: false))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.head)
            }
            Spacer(minLength: 16)
            status
                .font(.callout.monospacedDigit())
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.18) : isHovering ? Color.primary.opacity(0.05) : .clear)
        }
        .onHover { isHovering = $0 }
        .help(item.url.path(percentEncoded: false))
        .task(id: item.url) { await loadThumbnail() }
    }

    /// The video's frame, cropped to a square tile; the movie icon as is when there is none.
    @ViewBuilder private var preview: some View {
        let size = Self.thumbnailSize
        if let thumbnail {
            Image(nsImage: thumbnail)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: size.width, height: size.height)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5)
                }
        } else {
            Image(nsImage: Self.videoIcon)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: size.width, height: size.height)
        }
    }

    @ViewBuilder private var status: some View {
        switch item.status {
        case .ready:
            Text([item.info?.duration.map(VideoInfo.formatDuration), Format.bytes(item.originalSize)]
                .compactMap { $0 }.joined(separator: " · "))
                .foregroundStyle(.secondary)
        case .waiting:
            Label("Waiting", systemImage: "clock")
                .foregroundStyle(.tertiary)
        case .compressing:
            HStack(spacing: 8) {
                ProgressView(value: item.progress)
                    .progressViewStyle(.linear)
                    .tint(Theme.violet)
                    .frame(width: 110)
                Text(Format.percent(item.progress))
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 36, alignment: .trailing)
            }
        case .failed(let message):
            Label("Failed", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .help(message)
        case .done(let result) where result.keptOriginal:
            Text("\(Format.bytes(result.originalSize)) · already optimal")
                .foregroundStyle(.secondary)
        case .done(let result):
            HStack(spacing: 10) {
                Text("\(Format.bytes(result.originalSize)) → \(Format.bytes(result.compressedSize))")
                    .foregroundStyle(.secondary)
                Text("−" + Format.percent(result.savedFraction))
                    .fontWeight(.semibold)
                    .foregroundStyle(Theme.grape)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Theme.violet.opacity(0.15)))
                    .frame(minWidth: 56, alignment: .trailing)
            }
        }
    }

    /// A frame via Quick Look, which caches thumbnails; formats it can't read keep the movie icon.
    private func loadThumbnail() async {
        let request = QLThumbnailGenerator.Request(
            fileAt: item.url, size: Self.thumbnailSize, scale: displayScale, representationTypes: .thumbnail
        )
        thumbnail = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).nsImage
    }
}
