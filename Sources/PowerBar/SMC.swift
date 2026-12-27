import Foundation
import IOKit

/// Minimal read-only client for the System Management Controller, which holds
/// the Mac's live power sensors. Apple does not document this interface, so
/// every read can fail and callers must cope with `nil`.
final class SMC {
    private var connection: io_connect_t = 0

    // Byte offsets into the 80-byte request/response struct AppleSMC expects.
    private enum Offset {
        static let key = 0
        static let dataSize = 28
        static let dataType = 32
        static let result = 40
        static let command = 42
        static let bytes = 48
        static let total = 80
    }

    private enum Command {
        static let readValue: UInt8 = 5
        static let readKeyInfo: UInt8 = 9
    }

    private static let callSelector: UInt32 = 2

    init?() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == kIOReturnSuccess else { return nil }
    }

    deinit {
        IOServiceClose(connection)
    }

    /// Reads a sensor such as "PDTR", or nil if it is missing.
    func read(_ name: String) -> Double? {
        let key = Self.fourCharCode(name)

        guard let info = call(key: key, command: Command.readKeyInfo) else { return nil }
        let size = info.loadUnaligned(fromByteOffset: Offset.dataSize, as: UInt32.self)
        let type = info.loadUnaligned(fromByteOffset: Offset.dataType, as: UInt32.self)
        guard size <= Offset.total - Offset.bytes,
              let value = call(key: key, command: Command.readValue, dataSize: size)
        else { return nil }
        return Self.decode(Array(value[Offset.bytes..<Offset.bytes + Int(size)]), type: type)
    }

    /// Numbers are little-endian on Apple silicon. Nil for types the app doesn't use.
    static func decode(_ bytes: [UInt8], type: UInt32) -> Double? {
        switch (type, bytes.count) {
        case (fourCharCode("flt "), 4):
            let float = bytes.loadUnaligned(fromByteOffset: 0, as: Float.self)
            return float.isFinite ? Double(float) : nil
        case (fourCharCode("ui16"), 2): return Double(bytes.loadUnaligned(fromByteOffset: 0, as: UInt16.self))
        case (fourCharCode("si16"), 2): return Double(bytes.loadUnaligned(fromByteOffset: 0, as: Int16.self))
        default: return nil
        }
    }

    private func call(key: UInt32, command: UInt8, dataSize: UInt32 = 0) -> [UInt8]? {
        var input = [UInt8](repeating: 0, count: Offset.total)
        var output = [UInt8](repeating: 0, count: Offset.total)
        var outputSize = Offset.total

        input.withUnsafeMutableBytes {
            $0.storeBytes(of: key, toByteOffset: Offset.key, as: UInt32.self)
            $0.storeBytes(of: dataSize, toByteOffset: Offset.dataSize, as: UInt32.self)
            $0.storeBytes(of: command, toByteOffset: Offset.command, as: UInt8.self)
        }

        let status = IOConnectCallStructMethod(
            connection, Self.callSelector, input, Offset.total, &output, &outputSize)
        guard status == kIOReturnSuccess, output[Offset.result] == 0 else { return nil }
        return output
    }

    static func fourCharCode(_ string: String) -> UInt32 {
        string.utf8.reduce(0) { $0 << 8 | UInt32($1) }
    }
}

private extension Array where Element == UInt8 {
    func loadUnaligned<T: BitwiseCopyable>(fromByteOffset offset: Int, as type: T.Type) -> T {
        withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: type) }
    }
}
