import Testing
@testable import PowerWidget

struct SMCTests {
    private func decode(_ bytes: [UInt8], _ type: String) -> Double? {
        SMC.decode(bytes, type: SMC.fourCharCode(type))
    }

    @Test func decodesEachSensorType() {
        #expect(decode([0x00, 0x00, 0xC0, 0x3F], "flt ") == 1.5)
        #expect(decode([0x49, 0x2E], "ui16") == 11849)
    }

    /// The battery's current goes negative while draining.
    @Test func keepsTheSignOfCurrents() {
        #expect(decode([0x72, 0xFC], "si16") == -910)
        #expect(decode([0x72, 0xFC], "ui16") == 64626)
    }

    @Test func ignoresAnythingElse() {
        #expect(decode([0x01], "ui8 ") == nil)
        #expect(decode([0x00, 0x00], "flt ") == nil)
        #expect(decode([0x00, 0x00, 0xC0, 0x7F], "flt ") == nil)
    }
}
