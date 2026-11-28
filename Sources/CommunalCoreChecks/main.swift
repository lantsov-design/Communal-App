import Foundation
import CommunalCore

func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

check(CalculationEngine.progressive(consumption: 129, threshold: 70, low: 1.26, high: 2.89) == 258.71,
      "electricity threshold formula")
check(ChargeStatus.imported("Не оплачено") == .unpaid, "unpaid status parsing")
let waterReset = UtilityRecord(utility: .water, year: 2024, month: 6, previousReading: 405,
                               currentReading: 0, tariff: 54.04)
check(waterReset.consumption == 0 && waterReset.calculatedAmount == 0, "water meter reset")
let blankWithCachedAmount = UtilityRecord(utility: .gas, year: 2026, month: 11,
    previousReading: 10, tariff: 5, amountOverride: -50)
check(blankWithCachedAmount.calculatedAmount == nil, "incomplete meter charge is excluded from calculation")
check(CalculationEngine.summary(records: [blankWithCachedAmount]).first?.total == 0,
      "incomplete meter charge is excluded from monthly summary")
let overlappingProviders = [
    TariffPeriod(utility: .gas, startYear: 2025, startMonth: 1, provider: "Поставщик А", rate: 1),
    TariffPeriod(utility: .gas, startYear: 2025, startMonth: 1, provider: "Поставщик Б", rate: 2)
]
check(CalculationEngine.validateNoTariffOverlap(overlappingProviders).isEmpty,
      "tariff overlaps are scoped to a provider")

if let sourcePath = ProcessInfo.processInfo.environment["COMMUNAL_SOURCE_WORKBOOK"],
   FileManager.default.fileExists(atPath: sourcePath) {
    let original = URL(fileURLWithPath: sourcePath)
    var imported = AppDatabase()
    let report = try WorkbookService.importWorkbook(at: original, into: &imported)
    check(!imported.records.isEmpty, "source workbook contains records")
    check(report.errors.isEmpty, "source workbook imports without errors")
    print("Imported source workbook: \(imported.records.count) rows; warnings: \(report.warnings.count)")

    let exportedURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("communal-self-check-\(UUID().uuidString).xlsx")
    defer { try? FileManager.default.removeItem(at: exportedURL) }
    try WorkbookService.exportWorkbook(database: imported, to: exportedURL)
    var roundTrip = AppDatabase()
    let roundTripReport = try WorkbookService.importWorkbook(at: exportedURL, into: &roundTrip)
    print("Round-trip source rows \(imported.records.count), restored \(roundTrip.records.count), report +\(roundTripReport.added), errors \(roundTripReport.errors)")
    check(roundTrip.records.count == imported.records.count, "six-sheet XLSX round trip count")
    check(roundTripReport.errors.isEmpty, "round trip sheet parsing")
    print("XLSX round trip: \(roundTrip.records.count) rows")
} else {
    print("Set COMMUNAL_SOURCE_WORKBOOK to run the optional source workbook check; skipped.")
}

let databaseURL = FileManager.default.temporaryDirectory.appendingPathComponent("communal-check-\(UUID().uuidString).sqlite")
defer {
    try? FileManager.default.removeItem(at: databaseURL)
    try? FileManager.default.removeItem(atPath: databaseURL.path + "-wal")
    try? FileManager.default.removeItem(atPath: databaseURL.path + "-shm")
}
let repository = try SQLiteRepository(url: databaseURL)
var saved = AppDatabase()
saved.records.append(UtilityRecord(utility: .rent, year: 2025, month: 1, fixedAmount: 42, anomaly: true))
try repository.save(saved)
let loaded = try repository.load()
check(loaded.records == saved.records, "SQLite persistence")
let backupURL = FileManager.default.temporaryDirectory.appendingPathComponent("communal-backup-\(UUID().uuidString).json")
defer { try? FileManager.default.removeItem(at: backupURL) }
try repository.exportBackup(to: backupURL, database: saved)
let restoredBackup = try tryBackupRestore(repository: repository, url: backupURL)
check(restoredBackup == saved.records, "JSON backup restore")
print("All core checks passed.")

func tryBackupRestore(repository: SQLiteRepository, url: URL) throws -> [UtilityRecord] {
    try repository.restoreBackup(from: url).records
}
