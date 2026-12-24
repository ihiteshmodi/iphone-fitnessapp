import XCTest

/// Where UI tests find the seeded database. The simulator cannot read ~/Desktop (macOS privacy prompt hangs the
/// app), so `scripts/run-ui-tests.sh` copies output/fitness.seed.sqlite to /Users/Shared first.
enum UITestSeed {
    static let sharedPath = "/Users/Shared/fitness-ui-seed.sqlite"
    static let sharedWhoopPath = "/Users/Shared/whoop-ui-seed.sqlite"

    static var path: String {
        if FileManager.default.fileExists(atPath: sharedPath) { return sharedPath }
        let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        return repository.appendingPathComponent("output/fitness.seed.sqlite").path
    }

    static var launchArguments: [String] {
        var args = ["-UITestImportPath", path]
        if FileManager.default.fileExists(atPath: sharedWhoopPath) {
            args += ["-UITestWhoopImportPath", sharedWhoopPath]
        }
        return args
    }

    /// Disabled, not deleted: these tests expect the data in the old output/fitness.seed.sqlite, which is missing.
    /// Once a test database with that data is back, remove the calls to switch them on again.
    static func skipUntilTestDataIsBack() throws {
        throw XCTSkip("Disabled: the test database this expects (output/fitness.seed.sqlite) is missing")
    }
}
