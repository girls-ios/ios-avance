import XCTest
@testable import AvanceCore

/// Écritures BLE longues : quand un morceau dépasse le MTU, iOS livre plusieurs
/// requêtes (une par segment, avec leur décalage) dans un seul appel. Il faut les
/// recoller avant de passer le morceau au réassembleur, sinon l'octet d'état est
/// lu au milieu des données et l'écriture est refusée.
final class LongWriteTests: XCTestCase {
    private let frame = Data((0..<117).map { UInt8($0) }) // taille d'un handshakeInit

    func testSingleSegmentIsReturnedAsIs() throws {
        let chunk = Data([0x01, 0xAA, 0xBB])
        XCTAssertEqual(try LongWrite.combine([(offset: 0, value: chunk)]), chunk)
    }

    func testSegmentsAreJoinedByOffset() throws {
        let chunk = try XCTUnwrap(Fragmenter.split(frame, maxChunkSize: 512).first)
        // ATT MTU 23 : segments de 18 octets (Prepare Write), livrés dans l'ordre.
        var segments: [(offset: Int, value: Data)] = []
        var offset = 0
        while offset < chunk.count {
            let end = min(offset + 18, chunk.count)
            segments.append((offset: offset, value: chunk.subdata(in: offset..<end)))
            offset = end
        }
        XCTAssertGreaterThan(segments.count, 1)
        let joined = try LongWrite.combine(segments)
        XCTAssertEqual(joined, chunk)
        var reassembler = Reassembler()
        XCTAssertEqual(try reassembler.append(joined), frame)
    }

    func testSegmentsOutOfOrderAreSortedByOffset() throws {
        let chunk = Data([0x01] + Array(repeating: 0x42, count: 40))
        let segments: [(offset: Int, value: Data)] = [
            (offset: 20, value: chunk.subdata(in: 20..<chunk.count)),
            (offset: 0, value: chunk.subdata(in: 0..<20)),
        ]
        XCTAssertEqual(try LongWrite.combine(segments), chunk)
    }

    func testGapOrOverlapIsRefused() {
        let a = Data(repeating: 1, count: 10)
        XCTAssertThrowsError(try LongWrite.combine([(offset: 0, value: a), (offset: 12, value: a)]))
        XCTAssertThrowsError(try LongWrite.combine([(offset: 0, value: a), (offset: 5, value: a)]))
        XCTAssertThrowsError(try LongWrite.combine([(offset: 3, value: a)]))
    }

    func testEmptyOrTooLongIsRefused() {
        XCTAssertThrowsError(try LongWrite.combine([]))
        let big = Data(repeating: 0, count: WireFormat.maxFrameSize)
        XCTAssertThrowsError(try LongWrite.combine([(offset: 0, value: big), (offset: big.count, value: big)]))
    }

    /// Le Mac découpe selon la taille d'un paquet (MTU - 3) : chaque morceau tient en
    /// une écriture simple, sans écriture longue.
    func testMacChunksFitInOnePacket() throws {
        for packet in [20, 182, 244, 509] {
            let chunks = try Fragmenter.split(Data(repeating: 7, count: 387), maxChunkSize: packet)
            XCTAssertTrue(chunks.allSatisfy { $0.count <= packet })
        }
    }
}
