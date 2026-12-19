import Foundation
import zlib

/// Streams a file through gzip in 1 MB pieces, so memory stays flat however large the file is.
/// zlib writes and checks the real gzip framing (header, CRC-32 and length at the end), so the files open in any gzip tool
/// and a damaged or cut-off file is always noticed.
public enum GzipFile {
    public static let damaged = "This file is damaged or incomplete, so it could not be unpacked"

    private static let pieceSize = 1 << 20
    private static let gzipWindowBits: Int32 = 15 + 16

    /// True when the first bytes are the gzip signature; the file name is never looked at.
    public static func hasGzipHeader(_ url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        let head = (try? handle.read(upToCount: 3)) ?? Data()
        return Array(head) == [0x1F, 0x8B, 0x08]
    }

    /// `progress` gets the fraction of the input read so far (0...1), never going backwards and ending at 1.
    public static func compress(from source: URL, to destination: URL, progress: (Double) -> Void = { _ in }) throws {
        do {
            try runCompress(from: source, to: destination, progress: progress)
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
    }

    /// Unpacks `source`. The CRC-32 and length at the end are checked; anything wrong throws and leaves no output file.
    public static func decompress(from source: URL, to destination: URL, progress: (Double) -> Void = { _ in }) throws {
        do {
            try runDecompress(from: source, to: destination, progress: progress)
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
    }

    private static func fileSize(_ url: URL) -> Int64 {
        ((try? FileManager.default.attributesOfItem(atPath: url.path)[.size]) as? NSNumber)?.int64Value ?? 0
    }

    private static func runCompress(from source: URL, to destination: URL, progress: (Double) -> Void) throws {
        let total = max(1, fileSize(source))
        guard FileManager.default.createFile(atPath: destination.path, contents: nil) else {
            throw ValidationError("Could not create \(destination.lastPathComponent)")
        }
        let input = try FileHandle(forReadingFrom: source)
        let output = try FileHandle(forWritingTo: destination)
        defer { try? input.close(); try? output.close() }

        var stream = z_stream()
        guard deflateInit2_(&stream, Z_DEFAULT_COMPRESSION, Z_DEFLATED, gzipWindowBits, 8, Z_DEFAULT_STRATEGY,
                            zlibVersion(), Int32(MemoryLayout<z_stream>.size)) == Z_OK else {
            throw ValidationError("Could not start compressing")
        }
        defer { deflateEnd(&stream) }

        let inBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: pieceSize)
        let outBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: pieceSize)
        defer { inBuffer.deallocate(); outBuffer.deallocate() }

        var readSoFar: Int64 = 0
        var finished = false
        progress(0)
        while !finished {
            // The pool frees each piece as soon as it is used; without it Foundation keeps every piece until the loop ends.
            try autoreleasepool {
                let piece = try input.read(upToCount: pieceSize) ?? Data()
                piece.copyBytes(to: inBuffer, count: piece.count)
                stream.next_in = inBuffer
                stream.avail_in = UInt32(piece.count)
                let flush = piece.isEmpty ? Z_FINISH : Z_NO_FLUSH
                repeat {
                    stream.next_out = outBuffer
                    stream.avail_out = UInt32(pieceSize)
                    let code = deflate(&stream, flush)
                    guard code == Z_OK || code == Z_STREAM_END || code == Z_BUF_ERROR else {
                        throw ValidationError("Compressing failed (code \(code))")
                    }
                    let produced = pieceSize - Int(stream.avail_out)
                    if produced > 0 { try output.write(contentsOf: Data(bytes: outBuffer, count: produced)) }
                    if code == Z_STREAM_END { finished = true }
                } while stream.avail_out == 0 && !finished
                readSoFar += Int64(piece.count)
                progress(min(1, Double(readSoFar) / Double(total)))
            }
        }
        progress(1)
    }

    private static func runDecompress(from source: URL, to destination: URL, progress: (Double) -> Void) throws {
        guard hasGzipHeader(source) else { throw ValidationError(damaged) }
        let total = max(1, fileSize(source))
        guard FileManager.default.createFile(atPath: destination.path, contents: nil) else {
            throw ValidationError("Could not create \(destination.lastPathComponent)")
        }
        let input = try FileHandle(forReadingFrom: source)
        let output = try FileHandle(forWritingTo: destination)
        defer { try? input.close(); try? output.close() }

        var stream = z_stream()
        guard inflateInit2_(&stream, gzipWindowBits, zlibVersion(), Int32(MemoryLayout<z_stream>.size)) == Z_OK else {
            throw ValidationError("Could not start unpacking")
        }
        defer { inflateEnd(&stream) }

        let inBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: pieceSize)
        let outBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: pieceSize)
        defer { inBuffer.deallocate(); outBuffer.deallocate() }

        var readSoFar: Int64 = 0
        var ended = false
        progress(0)
        while !ended {
            try autoreleasepool {
                let piece = try input.read(upToCount: pieceSize) ?? Data()
                guard !piece.isEmpty else { throw ValidationError(damaged) }   // file ended before the gzip stream did
                piece.copyBytes(to: inBuffer, count: piece.count)
                stream.next_in = inBuffer
                stream.avail_in = UInt32(piece.count)
                repeat {
                    stream.next_out = outBuffer
                    stream.avail_out = UInt32(pieceSize)
                    let code = inflate(&stream, Z_NO_FLUSH)
                    guard code == Z_OK || code == Z_STREAM_END || (code == Z_BUF_ERROR && stream.avail_in == 0) else {
                        throw ValidationError(damaged)
                    }
                    let produced = pieceSize - Int(stream.avail_out)
                    if produced > 0 { try output.write(contentsOf: Data(bytes: outBuffer, count: produced)) }
                    if code == Z_STREAM_END { ended = true }
                } while stream.avail_out == 0 && !ended
                readSoFar += Int64(piece.count)
                progress(min(1, Double(readSoFar) / Double(total)))
            }
        }
        // Anything after the end of the gzip stream means the file is not what we wrote.
        let extra = (try input.read(upToCount: 1)) ?? Data()
        guard stream.avail_in == 0, extra.isEmpty else { throw ValidationError(damaged) }
        progress(1)
    }
}
