import CoreGraphics
import Testing

@testable import ShellRS

/// How 状态 lays out each core's column: a hundred cores in a few even rows
/// rather than a row each, and a tap finds the core under it.
@MainActor
struct StatusPartsTests {
    /// An iPhone's list row.
    static let width: CGFloat = 370

    @Test func manyCoresTakeAFewEvenRows() {
        let geometry = CoreBars.geometry(width: Self.width, count: 128)
        #expect(geometry.rows == 4)
        #expect(geometry.perRow == 32)
        #expect(geometry.bar >= 6)
        // The widest row fits.
        let row = CGFloat(geometry.perRow) * geometry.bar + CGFloat(geometry.perRow - 1) * 3
        #expect(row <= Self.width + 0.001)
        #expect(geometry.height == CGFloat(4 * 32 + 3 * 6))
    }

    @Test func theRowsAreFilledEvenly() {
        // 41 fit to a row: three rows of 34, not 41, 41 and 18.
        let geometry = CoreBars.geometry(width: Self.width, count: 100)
        #expect(geometry.rows == 3)
        #expect(geometry.perRow == 34)
    }

    @Test func fewCoresAreOneRowOfWiderColumns() {
        let geometry = CoreBars.geometry(width: Self.width, count: 4)
        #expect(geometry.rows == 1)
        #expect(geometry.perRow == 4)
        #expect(geometry.bar == CGFloat(24))
        #expect(geometry.gap == CGFloat(6))
        #expect(CoreBars.index(at: CGPoint(x: 24 + 6 + 1, y: 1), in: geometry, count: 4) == 1)
        // Twelve have that room, fourteen do not.
        #expect(CoreBars.geometry(width: Self.width, count: 12).bar == CGFloat(24))
        let more = CoreBars.geometry(width: Self.width, count: 14)
        #expect(more.rows == 1)
        #expect(more.gap == CGFloat(3))
        #expect(more.bar <= 24)
    }

    @Test func beforeItIsMeasuredItIsOneRow() {
        let geometry = CoreBars.geometry(width: 0, count: 16)
        #expect(geometry.rows == 1)
        #expect(geometry.height == CGFloat(32))
    }

    @Test func aRateIsAtMostFourCharactersAndItsUnit() {
        let cases: [(Double?, String, String)] = [
            (0, "0", "B/s"),
            (900, "900", "B/s"),
            (999.4, "999", "B/s"),
            // Not 「1000 B/s」, five characters.
            (999.5, "1", "K/s"),
            (2048, "2", "K/s"),
            (1.6 * 1024 * 1024, "1.6", "M/s"),
            (10.74 * 1024 * 1024, "10.7", "M/s"),
            (99.96 * 1024, "100", "K/s"),
            (898 * 1024, "898", "K/s"),
            (999.7 * 1024, "1", "M/s"),
            (3 * 1024 * 1024 * 1024, "3", "G/s"),
            (-5, "0", "B/s"),
            (nil, "—", "B/s"),
        ]
        for (bytes, number, unit) in cases {
            let rate = StatusFormat.compactRate(bytes)
            #expect(rate.number == number, "\(String(describing: bytes))")
            #expect(rate.unit == unit, "\(String(describing: bytes))")
            #expect(rate.number.count <= 4)
        }
    }

    @Test func aRateOnACardIsOneWidth() {
        for bytes in [nil, 0, 999, 1.6 * 1024 * 1024, 10.74 * 1024 * 1024] {
            #expect(StatusFormat.evenRate(bytes).count == 8, "\(String(describing: bytes))")
        }
        #expect(StatusFormat.evenRate(1.6 * 1024 * 1024) == " 1.6 M/s")
    }

    @Test func aChartOfRatesEndsAtARoundFigureOverTheHighest() {
        let kilo = 1024.0
        let cases = [
            (0, 2 * kilo), (1.5 * kilo, 2 * kilo), (2 * kilo, 2 * kilo), (9 * kilo, 10 * kilo),
            (130 * kilo, 200 * kilo), (700 * kilo, 800 * kilo), (900 * kilo, 2 * kilo * kilo),
            (2.4 * kilo * kilo, 4 * kilo * kilo),
        ]
        for (highest, top) in cases {
            #expect(StatusFormat.rateTop(highest) == top, "\(highest)")
        }
    }

    @Test func someOfAllSaysTheUnitOnce() {
        #expect(StatusFormat.outOf("0.4 GB", "4 GB") == "0.4 / 4 GB")
        #expect(StatusFormat.outOf("512 MB", "4 GB") == "512 MB / 4 GB")
    }

    @Test func anUptimeOnACardIsShortAndWhole() {
        let minute: Double = 60, hour = 60 * minute, day = 24 * hour
        #expect(StatusFormat.shortUptime(0) == "0m")
        #expect(StatusFormat.shortUptime(59) == "0m")
        #expect(StatusFormat.shortUptime(8 * minute) == "8m")
        #expect(StatusFormat.shortUptime(15 * hour + 8 * minute) == "15h 8m")
        #expect(StatusFormat.shortUptime(15 * hour + 30) == "15h")
        #expect(StatusFormat.shortUptime(12 * day + 6 * hour + 59 * minute) == "12d 6h")
        #expect(StatusFormat.shortUptime(12 * day + 30 * minute) == "12d")
        #expect(StatusFormat.shortUptime(400 * day) == "400d")
    }

    @Test func aTapFindsTheCoreUnderIt() {
        let geometry = CoreBars.geometry(width: Self.width, count: 100)
        let column = geometry.bar + 3
        // Row 1, column 2.
        let point = CGPoint(x: 2 * column + 1, y: 38 + 1)
        #expect(CoreBars.index(at: point, in: geometry, count: 100) == 34 + 2)
        // The last row has 32: nothing at its 34th place.
        let past = CGPoint(x: 33 * column + 1, y: 2 * 38 + 1)
        #expect(CoreBars.index(at: past, in: geometry, count: 100) == nil)
        // Below the last row, and right of the widest.
        #expect(CoreBars.index(at: CGPoint(x: 1, y: 3 * 38 + 1), in: geometry, count: 100) == nil)
        #expect(
            CoreBars.index(at: CGPoint(x: 34 * column + 1, y: 1), in: geometry, count: 100) == nil)
    }
}
