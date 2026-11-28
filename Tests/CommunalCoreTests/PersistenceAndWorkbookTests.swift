import XCTest
@testable import CommunalCore

final class PersistenceAndWorkbookTests: XCTestCase {
    func testSQLiteRepositoryPersistsDatabase() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("communal-test-\(UUID().uuidString).sqlite")
        defer {
            try? FileManager.default.removeItem(at: url)
            try? FileManager.default.removeItem(atPath: url.path + "-wal")
            try? FileManager.default.removeItem(atPath: url.path + "-shm")
        }
        let repository = try SQLiteRepository(url: url)
        var db = AppDatabase()
        db.records.append(UtilityRecord(utility: .rent, year: 2025, month: 1, fixedAmount: 1,
                                        note: "аномалия исходной книги", anomaly: true))
        try repository.save(db)
        let loaded = try repository.load()
        XCTAssertEqual(loaded.records, db.records)
        XCTAssertEqual(loaded.schemaVersion, 1)
    }

    func testSixSheetXLSXExportImportRoundTrip() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("communal-roundtrip-\(UUID().uuidString).xlsx")
        defer { try? FileManager.default.removeItem(at: url) }
        var original = AppDatabase()
        original.records = [
            UtilityRecord(utility: .electricity, year: 2025, month: 1, previousReading: 100,
                currentReading: 102, lowTariff: 1.26, highTariff: 2.89, threshold: 70,
                amountOverride: 2.52, status: .paid, accountNumber: "TEST-ACCOUNT-001", note: "round-trip note"),
            UtilityRecord(utility: .gas, year: 2025, month: 1, previousReading: 10,
                currentReading: 12, tariff: 5.12, amountOverride: 10.24, status: .paid),
            UtilityRecord(utility: .water, year: 2025, month: 1, previousReading: 5,
                currentReading: 0, tariff: 68.54, amountOverride: 0, status: .noConsumption),
            UtilityRecord(utility: .rent, year: 2025, month: 1, fixedAmount: 150, status: .paid),
            UtilityRecord(utility: .trash, year: 2025, month: 1, fixedAmount: 25, status: .paid)
        ]
        try WorkbookService.exportWorkbook(database: original, to: url)
        var restored = AppDatabase()
        let report = try WorkbookService.importWorkbook(at: url, into: &restored)
        XCTAssertEqual(report.added, 5)
        XCTAssertEqual(restored.records.count, 5)
        XCTAssertEqual(Set(restored.records.map(\.utility)), Set(Utility.allCases))
        XCTAssertEqual(restored.records.first(where: { $0.utility == .electricity })?.note, "round-trip note")
    }

    func testOptionalWorkbookCanBeParsedWhenProvided() throws {
        guard let path = ProcessInfo.processInfo.environment["COMMUNAL_SOURCE_WORKBOOK"],
              FileManager.default.fileExists(atPath: path) else {
            throw XCTSkip("Set COMMUNAL_SOURCE_WORKBOOK to run the optional source workbook check")
        }
        let source = URL(fileURLWithPath: path)
        var database = AppDatabase()
        let report = try WorkbookService.importWorkbook(at: source, into: &database, duplicatePolicy: .skip)
        XCTAssertGreaterThan(report.added, 0)
        XCTAssertTrue(report.errors.isEmpty)
        XCTAssertFalse(database.records.isEmpty)
    }
}
