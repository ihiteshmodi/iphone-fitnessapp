import XCTest
@testable import FitnessCore

final class GlobalSearchTests: XCTestCase {
    func testSearchingStressFindsStandaloneStressScreenAndStressTrendMetric() {
        let index = GlobalSearchIndex.buildEntries()
        let hits = GlobalSearchIndex.search("stress", in: index)

        XCTAssertEqual(hits.first?.destination, .stress)
        XCTAssertTrue(hits.contains { $0.destination == .trendMetric("stress") })
    }

    func testSearchingVo2FindsLongevityAndVo2Screen() {
        let index = GlobalSearchIndex.buildEntries()
        let hits = GlobalSearchIndex.search("VO2", in: index)

        XCTAssertTrue(hits.contains { $0.destination == .longevityVo2 })
    }

    func testSearchingSpecificTrendMetricAndBloodworkMarkerResolvesExactDestinationIds() {
        let index = GlobalSearchIndex.buildEntries(extraLabMarkers: [
            (id: "ferritin", name: "Ferritin", chapter: "Iron & Hematology"),
            (id: "apob", name: "Apolipoprotein B", chapter: "Lipids"),
        ])

        let sdnnHits = GlobalSearchIndex.search("sdnn", in: index)
        XCTAssertTrue(sdnnHits.contains { $0.destination == .trendMetric("sdnn") })

        let ferritinHits = GlobalSearchIndex.search("ferritin", in: index)
        XCTAssertEqual(ferritinHits.first?.destination, .bloodworkMarker("ferritin"))
    }

    func testSearchingUnmatchedTermReturnsEmptyResults() {
        let index = GlobalSearchIndex.buildEntries()
        XCTAssertTrue(GlobalSearchIndex.search("zzzznotametric", in: index).isEmpty)
    }
}
