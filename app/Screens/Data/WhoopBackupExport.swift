import FitnessCore
import SwiftUI

private struct WhoopBackupShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

/// Runs a WHOOP backup off the main thread and reports its phase, so the screen stays alive while 700+ MB is copied,
/// compressed and checked. The share sheet is offered only once the self-check has passed.
@MainActor
final class WhoopBackupExportModel: ObservableObject {
    enum State: Equatable {
        case idle
        case running(WhoopBackupProgress, since: Date)
    }

    @Published private(set) var state: State = .idle
    @Published fileprivate var shareItem: WhoopBackupShareItem?
    @Published private(set) var errorMessage: String?

    var isBusy: Bool { state != .idle }

    func start(_ variant: WhoopBackupVariant, whoop: WhoopBLEManager) {
        guard !isBusy else { return }
        errorMessage = nil
        let source: (path: String, today: ISODate)
        do { source = try whoop.whoopBackupSource() } catch {
            errorMessage = MoreErrorText.message(for: error)
            return
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("whoop-export-\(UUID().uuidString)")
        state = .running(.preparing, since: Date())

        // Every hop back to the main queue goes through the same queue, so updates arrive in order and the result comes last.
        Task.detached(priority: .userInitiated) { [weak self] in
            do {
                let url = try WhoopBackupExporter().export(sourcePath: source.path, variant: variant, today: source.today, to: directory) { progress in
                    DispatchQueue.main.async { self?.apply(progress) }
                }
                DispatchQueue.main.async { self?.finish(url: url, whoop: whoop) }
            } catch {
                try? FileManager.default.removeItem(at: directory)
                DispatchQueue.main.async { self?.fail(error) }
            }
        }
    }

    private func apply(_ progress: WhoopBackupProgress) {
        guard case .running(_, let since) = state else { return }
        state = .running(progress, since: since)
    }

    private func finish(url: URL, whoop: WhoopBLEManager) {
        state = .idle
        whoop.noteWhoopBackupDone()
        shareItem = WhoopBackupShareItem(url: url)
    }

    private func fail(_ error: Error) {
        state = .idle
        errorMessage = MoreErrorText.message(for: error)
    }
}

/// The two WHOOP export buttons with their progress line. Replaces the old plain ".sqlite" export.
struct WhoopBackupExportButtons: View {
    let fullIdentifier: String
    let slimIdentifier: String
    @EnvironmentObject private var whoop: WhoopBLEManager
    @StateObject private var model = WhoopBackupExportModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button("Full backup (.sqlite.gz)") { model.start(.full, whoop: whoop) }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(model.isBusy)
                .accessibilityIdentifier(fullIdentifier)
            Button("Slim (.sqlite.gz, no raw debug frames)") { model.start(.slim, whoop: whoop) }
                .buttonStyle(PrimaryButtonStyle(ghost: true))
                .disabled(model.isBusy)
                .accessibilityIdentifier(slimIdentifier)
            if case .running(let progress, let since) = model.state {
                progressLine(progress, since: since)
            }
            if let message = model.errorMessage {
                Text(message)
                    .font(.system(size: 12)).foregroundColor(Theme.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("whoop-backup-error")
            }
        }
        .sheet(item: $model.shareItem) { item in ShareSheet(items: [item.url]) }
    }

    @ViewBuilder
    private func progressLine(_ progress: WhoopBackupProgress, since: Date) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            TimelineView(.periodic(from: since, by: 1)) { context in
                Text(progress.statusText(elapsedSeconds: Int(context.date.timeIntervalSince(since))))
                    .font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.text)
                    .accessibilityIdentifier("whoop-backup-status")
            }
            if case .compressing(let percent) = progress {
                ProgressView(value: Double(percent), total: 100).tint(Theme.green)
            } else {
                ProgressView().tint(Theme.green)
            }
        }
    }
}
