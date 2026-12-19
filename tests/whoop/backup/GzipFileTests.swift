import XCTest
@testable import FitnessCore

final class GzipFileTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("gzip-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    private func write(_ data: Data, as name: String) throws -> URL {
        let url = dir.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }

    /// Bigger than the 1 MB pieces, and varied enough that it neither shrinks to nothing nor stays raw.
    private func sampleData(megabytes: Double = 3.5) -> Data {
        var generator = SystemRandomNumberGenerator()
        var out = Data()
        while Double(out.count) < megabytes * 1_048_576 {
            out.append(Data("row-\(out.count),".utf8))
            out.append(Data((0..<64).map { _ in UInt8.random(in: 0...255, using: &generator) }))
        }
        return out
    }

    private func gzipped(_ data: Data) throws -> URL {
        let plain = try write(data, as: "plain.bin")
        let gz = dir.appendingPathComponent("plain.bin.gz")
        try GzipFile.compress(from: plain, to: gz)
        return gz
    }

    func testRoundTripAcrossSeveralPiecesGivesBackTheSameBytes() throws {
        let data = sampleData()
        let gz = try gzipped(data)
        let back = dir.appendingPathComponent("back.bin")

        try GzipFile.decompress(from: gz, to: back)

        XCTAssertEqual(try Data(contentsOf: back), data)
        XCTAssertTrue(GzipFile.hasGzipHeader(gz))
    }

    func testAnEmptyFileRoundTrips() throws {
        let gz = try gzipped(Data())
        let back = dir.appendingPathComponent("empty.bin")

        try GzipFile.decompress(from: gz, to: back)

        XCTAssertEqual(try Data(contentsOf: back).count, 0)
    }

    func testTheOutputIsARealGzipFileThatTheSystemToolAccepts() throws {
        let gz = try gzipped(sampleData(megabytes: 1.2))
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/gzip")
        process.arguments = ["-t", gz.path]
        try XCTSkipUnless(FileManager.default.isExecutableFile(atPath: process.executableURL!.path))
        try process.run()
        process.waitUntilExit()

        XCTAssertEqual(process.terminationStatus, 0)
    }

    func testProgressNeverGoesBackwardsAndReachesOne() throws {
        let plain = try write(sampleData(), as: "p.bin")
        var seen: [Double] = []

        try GzipFile.compress(from: plain, to: dir.appendingPathComponent("p.gz")) { seen.append($0) }

        XCTAssertEqual(seen, seen.sorted())
        XCTAssertEqual(seen.last, 1.0)
        XCTAssertGreaterThan(seen.count, 2)
    }

    func testAFlippedByteIsRefusedAndNoOutputIsLeftBehind() throws {
        var bytes = try Data(contentsOf: try gzipped(sampleData()))
        bytes[bytes.count / 2] ^= 0xFF
        let damaged = try write(bytes, as: "damaged.gz")
        let out = dir.appendingPathComponent("out.bin")

        XCTAssertThrowsError(try GzipFile.decompress(from: damaged, to: out))
        XCTAssertFalse(FileManager.default.fileExists(atPath: out.path))
    }

    func testACutOffFileIsRefused() throws {
        let bytes = try Data(contentsOf: try gzipped(sampleData()))
        let cut = try write(bytes.prefix(bytes.count - 20), as: "cut.gz")
        let out = dir.appendingPathComponent("out.bin")

        XCTAssertThrowsError(try GzipFile.decompress(from: cut, to: out))
        XCTAssertFalse(FileManager.default.fileExists(atPath: out.path))
    }

    func testAWrongChecksumAtTheEndIsRefused() throws {
        var bytes = try Data(contentsOf: try gzipped(sampleData(megabytes: 0.2)))
        bytes[bytes.count - 8] ^= 0x01
        let bad = try write(bytes, as: "badcrc.gz")

        XCTAssertThrowsError(try GzipFile.decompress(from: bad, to: dir.appendingPathComponent("o.bin")))
    }

    func testExtraBytesAfterTheEndAreRefused() throws {
        var bytes = try Data(contentsOf: try gzipped(sampleData(megabytes: 0.2)))
        bytes.append(contentsOf: [1, 2, 3, 4])
        let padded = try write(bytes, as: "padded.gz")

        XCTAssertThrowsError(try GzipFile.decompress(from: padded, to: dir.appendingPathComponent("o.bin")))
    }

    func testEmptyAndNonGzipFilesAreNotGzip() throws {
        XCTAssertFalse(GzipFile.hasGzipHeader(try write(Data(), as: "empty")))
        XCTAssertFalse(GzipFile.hasGzipHeader(try write(Data("SQLite format 3\0".utf8), as: "sqlite")))
        XCTAssertThrowsError(try GzipFile.decompress(from: try write(Data("plain text".utf8), as: "t.gz"), to: dir.appendingPathComponent("o.bin")))
        XCTAssertThrowsError(try GzipFile.decompress(from: try write(Data(), as: "e.gz"), to: dir.appendingPathComponent("o.bin")))
    }
}
