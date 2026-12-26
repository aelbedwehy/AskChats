import Foundation

/// The smallest zip an XLSX file can be: entries stored without compression.
enum ZipArchive {
    private static let table: [UInt32] = (0..<256).map { index in
        (0..<8).reduce(UInt32(index)) { value, _ in value & 1 == 1 ? 0xEDB8_8320 ^ (value >> 1) : value >> 1 }
    }

    static func checksum(_ data: Data) -> UInt32 {
        ~data.reduce(~UInt32(0)) { crc, byte in table[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8) }
    }

    /// 1 January 1980, the earliest date the format holds; files made from the same table are identical.
    private static let dosDate: UInt16 = 0x0021
    private static let utf8Names: UInt16 = 0x0800

    static func make(_ entries: [(name: String, data: Data)]) -> Data {
        var file = Data(), directory = Data()
        for entry in entries {
            let name = Data(entry.name.utf8)
            let offset = UInt32(file.count), size = UInt32(entry.data.count), crc = checksum(entry.data)
            var shared = Data()
            shared.append(little: UInt16(20))
            shared.append(little: utf8Names)
            shared.append(little: UInt16(0))
            shared.append(little: UInt16(0))
            shared.append(little: dosDate)
            shared.append(little: crc)
            shared.append(little: size)
            shared.append(little: size)
            shared.append(little: UInt16(name.count))
            shared.append(little: UInt16(0))
            file.append(little: UInt32(0x0403_4B50))
            file.append(shared)
            file.append(name)
            file.append(entry.data)
            directory.append(little: UInt32(0x0201_4B50))
            directory.append(little: UInt16(20))
            directory.append(shared)
            // Comment length, disk number, internal and external attributes.
            directory.append(little: UInt16(0))
            directory.append(little: UInt16(0))
            directory.append(little: UInt16(0))
            directory.append(little: UInt32(0))
            directory.append(little: offset)
            directory.append(name)
        }
        let start = UInt32(file.count)
        file.append(directory)
        file.append(little: UInt32(0x0605_4B50))
        file.append(little: UInt32(0))
        file.append(little: UInt16(entries.count))
        file.append(little: UInt16(entries.count))
        file.append(little: UInt32(directory.count))
        file.append(little: start)
        file.append(little: UInt16(0))
        return file
    }
}

private extension Data {
    mutating func append<T: FixedWidthInteger>(little value: T) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }
}
