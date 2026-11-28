import XCTest
@testable import CommunalCore

final class CalculationTests: XCTestCase {
    func testElectricityThresholdAndCurrencyRounding() {
        XCTAssertEqual(CalculationEngine.progressive(consumption: 129, threshold: 70, low: 1.26, high: 2.89), 258.71)
        XCTAssertEqual(CalculationEngine.progressive(consumption: 73, threshold: 150, low: 1.56, high: 2.12), 113.88)
        XCTAssertEqual(CalculationEngine.progressive(consumption: 176, threshold: 100, low: 1.91, high: 4.40), 525.40)
    }

    func testProgressiveArbitraryRangesAndValidation() throws {
        let ranges = [TariffRange(lowerBound: 0, upperBound: 50, rate: 1),
                      TariffRange(lowerBound: 50, upperBound: 100, rate: 2),
                      TariffRange(lowerBound: 100, upperBound: nil, rate: 3)]
        XCTAssertEqual(try CalculationEngine.progressive(consumption: 120, ranges: ranges), 210)
        XCTAssertThrowsError(try CalculationEngine.progressive(consumption: 100, ranges: [
            TariffRange(lowerBound: 0, upperBound: 80, rate: 1),
            TariffRange(lowerBound: 70, upperBound: nil, rate: 2)
        ]))
    }

    func testBlankAndResetReadings() {
        let blank = UtilityRecord(utility: .gas, year: 2025, month: 1, previousReading: 10,
                                  tariff: 5, amountOverride: -131_989)
        XCTAssertNil(blank.consumption)
        XCTAssertNil(blank.calculatedAmount)
        XCTAssertEqual(CalculationEngine.summary(records: [blank]).first?.total, 0)
        let reset = UtilityRecord(utility: .water, year: 2024, month: 6, previousReading: 405,
                                  currentReading: 0, tariff: 54.04)
        XCTAssertEqual(reset.consumption, 0)
        XCTAssertEqual(reset.calculatedAmount, 0)
    }

    func testEditingCalculationInputsInvalidatesImportedAmounts() {
        let importedGas = UtilityRecord(
            utility: .gas, year: 2025, month: 1, previousReading: 100,
            currentReading: 110, tariff: 5, amountOverride: 50
        )
        var editedGas = importedGas
        editedGas.currentReading = 120
        editedGas.invalidateCalculationOverrides(ifInputsChangedFrom: importedGas)
        XCTAssertNil(editedGas.amountOverride)
        XCTAssertEqual(editedGas.calculatedAmount, 100)

        let importedElectricity = UtilityRecord(
            utility: .electricity, year: 2025, month: 1, previousReading: 0,
            currentReading: 120, lowTariff: 1, highTariff: 2, threshold: 100,
            amountOverride: 140
        )
        var editedElectricity = importedElectricity
        editedElectricity.highTariff = 3
        editedElectricity.invalidateCalculationOverrides(ifInputsChangedFrom: importedElectricity)
        XCTAssertNil(editedElectricity.amountOverride)
        XCTAssertEqual(editedElectricity.calculatedAmount, 160)

        var noteOnlyEdit = importedGas
        noteOnlyEdit.note = "reviewed"
        noteOnlyEdit.invalidateCalculationOverrides(ifInputsChangedFrom: importedGas)
        XCTAssertEqual(noteOnlyEdit.amountOverride, 50)
    }

    func testTariffOverlapIsScopedToProvider() {
        let periods = [
            TariffPeriod(utility: .gas, startYear: 2025, startMonth: 1, provider: "Поставщик А", rate: 1),
            TariffPeriod(utility: .gas, startYear: 2025, startMonth: 1, provider: "Поставщик Б", rate: 2)
        ]
        XCTAssertTrue(CalculationEngine.validateNoTariffOverlap(periods).isEmpty)
    }

    func testMonthlySummaryOmitsDraftsFromAmounts() {
        let rows = [
            UtilityRecord(utility: .gas, year: 2025, month: 1, previousReading: 100,
                          currentReading: 110, tariff: 5.12, status: .paid),
            UtilityRecord(utility: .rent, year: 2025, month: 1, fixedAmount: 1, anomaly: true)
        ]
        let january = CalculationEngine.summary(records: rows).first
        XCTAssertEqual(january?.consumption[.gas], 10)
        XCTAssertEqual(january?.amount[.gas], 51.2)
        XCTAssertEqual(january?.total, 52.2)
    }

    func testNewRecordUsesActiveAccountAndMatchingProviderTariff() {
        var database = AppDatabase()
        database.accounts = [
            ProviderAccount(utility: .gas, provider: "Старый поставщик", accountNumber: "111",
                            startYear: 2022, startMonth: 1, endYear: 2024, endMonth: 12),
            ProviderAccount(utility: .gas, provider: "Поставщик А", accountNumber: "222",
                            startYear: 2025, startMonth: 1)
        ]
        database.tariffs = [
            TariffPeriod(utility: .gas, startYear: 2025, startMonth: 1, provider: "Поставщик А", rate: 6.25),
            TariffPeriod(utility: .gas, startYear: 2025, startMonth: 1, provider: "Поставщик Б", rate: 9.5),
            TariffPeriod(utility: .gas, startYear: 2025, startMonth: 1, rate: 3.0)
        ]

        let record = ReferenceDataResolver.makeRecord(
            utility: .gas, year: 2025, month: 1, previousReading: 40, database: database
        )

        XCTAssertEqual(record.provider, "Поставщик А")
        XCTAssertEqual(record.accountNumber, "222")
        XCTAssertEqual(record.previousReading, 40)
        XCTAssertEqual(record.tariff, 6.25)

        database.tariffs.removeAll { $0.provider == "Поставщик А" }
        let genericRecord = ReferenceDataResolver.makeRecord(
            utility: .gas, year: 2025, month: 1, database: database
        )
        XCTAssertEqual(genericRecord.tariff, 3.0)
    }

    func testNewRecordUsesElectricityBandsAndFixedCharge() {
        var database = AppDatabase()
        database.accounts = [
            ProviderAccount(utility: .electricity, provider: "Энергосбыт", accountNumber: "555",
                            startYear: 2025, startMonth: 1),
            ProviderAccount(utility: .rent, provider: "Комбинат", accountNumber: "777",
                            startYear: 2025, startMonth: 1)
        ]
        database.tariffs = [
            TariffPeriod(utility: .electricity, startYear: 2025, startMonth: 1, provider: "Энергосбыт",
                         ranges: [TariffRange(lowerBound: 0, upperBound: 100, rate: 1.91),
                                  TariffRange(lowerBound: 100, upperBound: nil, rate: 4.40)]),
            TariffPeriod(utility: .rent, startYear: 2025, startMonth: 1, rate: 942)
        ]

        let electricity = ReferenceDataResolver.makeRecord(
            utility: .electricity, year: 2025, month: 2, database: database
        )
        let rent = ReferenceDataResolver.makeRecord(
            utility: .rent, year: 2025, month: 2, database: database
        )

        XCTAssertEqual(electricity.threshold, 100)
        XCTAssertEqual(electricity.lowTariff, 1.91)
        XCTAssertEqual(electricity.highTariff, 4.40)
        XCTAssertEqual(electricity.accountNumber, "555")
        XCTAssertEqual(rent.fixedAmount, 942)
        XCTAssertEqual(rent.accountNumber, "777")
    }

    func testLegacyDatabaseInfersSeededReferenceData() throws {
        var database = AppDatabase()
        database.tariffs = [TariffPeriod(utility: .gas, startYear: 2025, startMonth: 1, rate: 5)]
        let encoded = try JSONEncoder().encode(database)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object.removeValue(forKey: "referenceDataSeeded")
        let legacyData = try JSONSerialization.data(withJSONObject: object)

        let restored = try JSONDecoder().decode(AppDatabase.self, from: legacyData)

        XCTAssertTrue(restored.referenceDataSeeded)
    }

    func testClearedDatabaseKeepsReferenceDataDisabledAfterDecode() throws {
        let encoded = try JSONEncoder().encode(AppDatabase(referenceDataSeeded: true))
        let restored = try JSONDecoder().decode(AppDatabase.self, from: encoded)

        XCTAssertTrue(restored.referenceDataSeeded)
        XCTAssertTrue(restored.records.isEmpty)
        XCTAssertTrue(restored.tariffs.isEmpty)
        XCTAssertTrue(restored.accounts.isEmpty)
        XCTAssertTrue(restored.journal.isEmpty)
    }
}
