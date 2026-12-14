import Foundation

// Découpage des trames pour BLE (lot 1.6).
//
// Une écriture ou notification BLE est limitée par le MTU (souvent 182 octets utiles
// entre iPhone et Mac), alors qu'une trame peut faire jusqu'à 512 octets
// (pairingResponse = 343). Chaque morceau commence par un octet d'état :
// 0x00 = la suite arrive, 0x01 = dernier morceau. Le réassembleur rejette tout ce
// qui dépasserait 512 octets ou porterait un état inconnu [E6].

public enum FragmentError: Error, Equatable, Sendable {
    case chunkTooSmall
    case emptyChunk
    case invalidFlag
    case tooLong
}

public enum Fragmenter {
    static let more: UInt8 = 0x00
    static let last: UInt8 = 0x01

    /// Découpe `data` en morceaux d'au plus `maxChunkSize` octets (octet d'état compris).
    public static func split(_ data: Data, maxChunkSize: Int) throws -> [Data] {
        guard maxChunkSize >= 2 else { throw FragmentError.chunkTooSmall }
        let bytes = [UInt8](data)
        let room = maxChunkSize - 1
        var chunks: [Data] = []
        var offset = 0
        repeat {
            let end = min(offset + room, bytes.count)
            let flag = end == bytes.count ? last : more
            chunks.append(Data([flag] + bytes[offset..<end]))
            offset = end
        } while offset < bytes.count
        return chunks
    }
}

public struct Reassembler {
    private var buffer: [UInt8] = []
    public let maxSize: Int

    public init(maxSize: Int = WireFormat.maxFrameSize) {
        self.maxSize = maxSize
    }

    /// Ajoute un morceau. Renvoie la trame complète au dernier morceau, nil sinon.
    /// En cas d'erreur, le tampon est vidé : on repart proprement au message suivant.
    public mutating func append(_ chunk: Data) throws -> Data? {
        let bytes = [UInt8](chunk)
        guard let flag = bytes.first else { reset(); throw FragmentError.emptyChunk }
        guard flag == Fragmenter.more || flag == Fragmenter.last else { reset(); throw FragmentError.invalidFlag }
        guard buffer.count + bytes.count - 1 <= maxSize else { reset(); throw FragmentError.tooLong }
        buffer.append(contentsOf: bytes.dropFirst())
        guard flag == Fragmenter.last else { return nil }
        defer { reset() }
        return Data(buffer)
    }

    public mutating func reset() {
        buffer.removeAll(keepingCapacity: true)
    }
}

/// Écriture BLE longue (Prepare Write + Execute Write) : quand une écriture dépasse
/// un paquet, iOS livre au périphérique plusieurs segments, chacun avec son décalage,
/// dans un seul appel. On les recolle en un morceau avant le réassembleur [E6].
public enum LongWrite {
    public enum Error: Swift.Error, Equatable, Sendable {
        case empty
        case notContiguous
        case tooLong
    }

    public static func combine(_ segments: [(offset: Int, value: Data)]) throws -> Data {
        guard !segments.isEmpty else { throw Error.empty }
        var out = Data()
        for segment in segments.sorted(by: { $0.offset < $1.offset }) {
            guard segment.offset == out.count else { throw Error.notContiguous }
            out.append(segment.value)
            // + 1 : l'octet d'état du morceau.
            guard out.count <= WireFormat.maxFrameSize + 1 else { throw Error.tooLong }
        }
        return out
    }
}
