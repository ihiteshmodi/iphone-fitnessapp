import FitnessCore
import SwiftUI

/// Holds the finished marker list for the Markers screen. The database is read once per data change; each search or
/// filter change is worked out on a background thread and only the finished list is published.
@MainActor
final class MarkerLibraryModel: ObservableObject {
    struct Request {
        var chapter: String?
        var search: String
        var quickFilter: MarkerQuickFilter
        var customFilter: MarkerCustomFilter?
    }

    @Published private(set) var viewModel: MarkerLibraryViewModel = .empty
    @Published private(set) var isLoading = true

    private var snapshot: MarkerLibrarySnapshot?
    private var runner: LatestWinsRunner<(MarkerLibrarySnapshot, Request), MarkerLibraryViewModel>?

    /// Reads the database again (first appearance, or the draws, settings or genotypes changed), then filters.
    func reload(from labs: LabsModel, _ request: Request) {
        let prefs = labs.preferences ?? LabPreferences(sex: labs.sex, showDrugNotes: labs.showDrugNotes)
        do {
            snapshot = try MarkerLibraryPresenter.snapshot(
                catalogue: labs.catalogue, draws: labs.draw, preferences: prefs, genotypes: labs.genotypes, today: labs.today)
        } catch {
            labs.errorMessage = error.localizedDescription
            return
        }
        refilter(request)
    }

    /// Filters the snapshot already read; a newer call cancels the one before it.
    func refilter(_ request: Request) {
        guard let snapshot else { return }
        let runner = runner ?? makeRunner()
        self.runner = runner
        runner.submit((snapshot, request))
    }

    private func makeRunner() -> LatestWinsRunner<(MarkerLibrarySnapshot, Request), MarkerLibraryViewModel> {
        LatestWinsRunner(
            compute: { input in
                let (snapshot, request) = input
                return MarkerLibraryPresenter.build(
                    snapshot: snapshot, fixedChapter: request.chapter, search: request.search,
                    quickFilter: request.quickFilter, customFilter: request.customFilter)
            },
            onResult: { [weak self] in
                self?.viewModel = $0
                self?.isLoading = false
            })
    }
}
