import SmolVidCore
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @State private var showInspector = true
    @State private var isDropTargeted = false

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            FileHistorySidebar()
                .navigationSplitViewColumnWidth(min: 180, ideal: 270, max: 380)
        } detail: {
            VStack(spacing: 0) {
                if model.ffmpeg == nil && model.items.isEmpty {
                    FFmpegMissingView()
                } else if model.items.isEmpty {
                    DropZoneView(isTargeted: isDropTargeted)
                } else if model.isBatch {
                    BatchView()
                    CompressControls()
                        .padding(.vertical, 20)
                } else {
                    FilePairView()
                }
            }
            // Reach under the toolbar, so its buttons float on the same background.
            .background(TranslucentBackground().ignoresSafeArea())
            .navigationSplitViewColumnWidth(min: 280, ideal: 560)
            .dropDestination(for: URL.self) { urls, _ in
                // Nothing can be added during a run.
                guard !model.isCompressing else { return false }
                model.add(urls)
                return true
            } isTargeted: { isDropTargeted = $0 && !model.isCompressing }
            .overlay {
                if isDropTargeted && !model.items.isEmpty {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(Color.accentColor, lineWidth: 3)
                        .padding(4)
                        .allowsHitTesting(false)
                }
            }
            .toolbarBackground(.hidden, for: .windowToolbar)
            .toolbar {
                Button { model.openPanel() } label: {
                    Label("Open File", systemImage: "plus")
                }
                .help("Open videos or folders")
                // Without a title, this keeps the close button on the right.
                Spacer()
                Button { model.close() } label: {
                    Label("Close", systemImage: "xmark")
                }
                .help(model.isBatch ? "Close these files" : "Close the current file")
                .disabled(model.items.isEmpty || model.isCompressing)
            }
        }
        .inspector(isPresented: $showInspector) {
            ProfileInspector()
                .inspectorColumnWidth(min: 240, ideal: 300, max: 360)
                .toolbar {
                    Spacer()
                    Button { showInspector.toggle() } label: {
                        Label("Profile Settings", systemImage: "sidebar.right")
                    }
                    .help("Show or hide profile settings")
                }
        }
        .background(TitlelessWindow())
        .sheet(item: $model.compareItem) { CompareView(item: $0) }
    }
}

// MARK: - Empty state

struct DropZoneView: View {
    @Environment(AppModel.self) private var model
    var isTargeted: Bool

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "film.circle.fill")
                .font(.system(size: 64, weight: .light))
                .foregroundStyle(isTargeted ? Color.accentColor : .secondary)
                .symbolEffect(.bounce, value: isTargeted)
            VStack(spacing: 6) {
                Text("Drop Videos or Folders Here")
                    .font(.title2.weight(.semibold))
                Text("They’re compressed with the “\(model.selectedProfile.name)” profile.")
                    .foregroundStyle(.secondary)
            }
            Button("Choose Files…") { model.openPanel() }
                .controlSize(.large)
            Text(model.settings.destinationSummary)
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .multilineTextAlignment(.center)
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .background {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                .foregroundStyle(isTargeted ? Color.accentColor : Color.secondary.opacity(0.35))
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(isTargeted ? Color.accentColor.opacity(0.08) : .clear)
                )
                .padding(20)
        }
        .animation(.easeOut(duration: 0.15), value: isTargeted)
    }
}

/// Shown instead of the drop zone while ffmpeg, which does the compressing, isn't installed.
struct FFmpegMissingView: View {
    @Environment(AppModel.self) private var model

    private static let command = "brew install ffmpeg"

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "shippingbox.circle.fill")
                .font(.system(size: 64, weight: .light))
                .foregroundStyle(.orange)
            VStack(spacing: 6) {
                Text("smol-vid Needs ffmpeg")
                    .font(.title2.weight(.semibold))
                Text("ffmpeg does the compressing. Install it with Homebrew, in Terminal:")
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                Text(Self.command)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 6).fill(.quaternary))
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(Self.command, forType: .string)
                } label: {
                    Label("Copy", systemImage: "doc.on.doc")
                }
                .help("Copy the command")
            }
            Button("Check Again") { model.locateFFmpeg() }
                .controlSize(.large)
            Text("smol-vid looks in /opt/homebrew/bin, /usr/local/bin and /opt/local/bin.")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .multilineTextAlignment(.center)
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Compress controls

/// The Compress button with the profile picker centered below it, shown under the video.
struct CompressControls: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 12) {
            if model.isCompressing {
                Button(model.isCancelling ? "Cancelling…" : "Cancel") { model.cancel() }
                    .controlSize(.extraLarge)
                    .frame(minWidth: 140)
                    .disabled(model.isCancelling)
                    .keyboardShortcut(.cancelAction)
            } else {
                Button {
                    model.compress()
                } label: {
                    Label(compressTitle, systemImage: "wand.and.stars")
                        .frame(minWidth: 140)
                }
                .buttonStyle(CompressButtonStyle(size: .large))
                .disabled(!model.canCompress)
                .keyboardShortcut(.defaultAction)
            }
            Picker("Profile", selection: $model.selectedProfileID) {
                ForEach(CompressionProfile.builtIns) { Text(model.displayName(of: $0)).tag($0.id) }
            }
            .labelsHidden()
            .fixedSize()
            .disabled(model.isCompressing)
            let revertible = model.revertible
            if !revertible.isEmpty {
                Button {
                    model.revert(revertible)
                } label: {
                    Label(revertTitle(revertible.count), systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .help(revertible.count == 1 ? "Move the compressed file to the Trash and restore the original" : "Move the compressed files to the Trash and restore the originals")
            }
            if model.isCompressing {
                VStack(spacing: 3) {
                    ProgressView(value: model.runProgress)
                        .frame(width: 220)
                    Text(progressText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
            if model.ffmpeg == nil {
                Label("ffmpeg is not installed: brew install ffmpeg", systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var compressTitle: String {
        guard model.isBatch else { return model.current?.isFinished == true ? "Compress Again" : "Compress" }
        let count = model.compressibleCount
        let files = count == 1 ? "1 File" : "\(count) Files"
        return model.compressesAgain ? "Compress \(files) Again" : "Compress \(files)"
    }

    private func revertTitle(_ count: Int) -> String {
        guard model.isBatch else { return "Revert to Original" }
        return count == 1 ? "Revert 1 File to Original" : "Revert \(count) Files to Originals"
    }

    /// The time left once a run is projected to take a while, the percentage before.
    private var progressText: String {
        if let seconds = model.timeRemaining { return Format.timeRemaining(seconds) }
        return "Compressing… \(Format.percent(model.runProgress))"
    }
}

/// Hides the window title and lets the toolbar buttons float without a bar behind them.
struct TitlelessWindow: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { WindowObserver() }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class WindowObserver: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.titlebarSeparatorStyle = .none
            window.toolbar?.showsBaselineSeparator = false
        }
    }
}

/// The desktop showing through the window, like a sidebar.
struct TranslucentBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

enum Format {
    static func bytes(_ count: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: count, countStyle: .file)
    }

    static func percent(_ fraction: Double) -> String {
        fraction.formatted(.percent.precision(.fractionLength(0)))
    }

    /// "About 40 seconds remaining", rounded so that it doesn't change every moment.
    static func timeRemaining(_ seconds: TimeInterval) -> String {
        let rounded = seconds < 60 ? max(5, (seconds / 5).rounded(.up) * 5) : (seconds / 60).rounded() * 60
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .full
        formatter.allowedUnits = [.hour, .minute, .second]
        formatter.maximumUnitCount = 2
        formatter.includesApproximationPhrase = true
        formatter.includesTimeRemainingPhrase = true
        return formatter.string(from: rounded) ?? ""
    }
}
