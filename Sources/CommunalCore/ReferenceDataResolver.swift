import Foundation

public enum ReferenceDataResolver {
    public static func makeRecord(
        utility: Utility,
        year: Int,
        month: Int,
        previousReading: Double? = nil,
        database: AppDatabase
    ) -> UtilityRecord {
        let account = account(for: utility, year: year, month: month, accounts: database.accounts)
        let tariff = tariff(
            for: utility,
            year: year,
            month: month,
            provider: account?.provider,
            tariffs: database.tariffs
        )
        var record = UtilityRecord(
            utility: utility,
            year: year,
            month: month,
            previousReading: previousReading,
            accountNumber: account?.accountNumber ?? "",
            provider: account?.provider ?? ""
        )

        guard let tariff else { return record }
        switch utility {
        case .electricity:
            let ranges = tariff.ranges.sorted { $0.lowerBound < $1.lowerBound }
            if ranges.count == 2 {
                record.threshold = ranges[0].upperBound ?? ranges[1].lowerBound
                record.lowTariff = ranges[0].rate
                record.highTariff = ranges[1].rate
            } else if ranges.isEmpty, let rate = tariff.rate {
                record.threshold = 0
                record.lowTariff = rate
                record.highTariff = rate
            }
        case .gas, .water:
            record.tariff = tariff.rate
        case .rent, .trash:
            record.fixedAmount = tariff.rate
        }
        return record
    }

    public static func account(
        for utility: Utility,
        year: Int,
        month: Int,
        accounts: [ProviderAccount]
    ) -> ProviderAccount? {
        accounts
            .filter {
                $0.utility == utility &&
                contains(year: year, month: month,
                         startYear: $0.startYear, startMonth: $0.startMonth,
                         endYear: $0.endYear, endMonth: $0.endMonth)
            }
            .max {
                ($0.startYear, $0.startMonth, $0.id.uuidString) <
                ($1.startYear, $1.startMonth, $1.id.uuidString)
            }
    }

    public static func tariff(
        for utility: Utility,
        year: Int,
        month: Int,
        provider: String?,
        tariffs: [TariffPeriod]
    ) -> TariffPeriod? {
        let applicable = tariffs
            .filter {
                $0.utility == utility &&
                contains(year: year, month: month,
                         startYear: $0.startYear, startMonth: $0.startMonth,
                         endYear: $0.endYear, endMonth: $0.endMonth)
            }
            .sorted {
                ($0.startYear, $0.startMonth, $0.id.uuidString) >
                ($1.startYear, $1.startMonth, $1.id.uuidString)
            }

        if let provider = provider?.trimmingCharacters(in: .whitespacesAndNewlines),
           !provider.isEmpty {
            if let exactMatch = applicable.first(where: {
                $0.provider.localizedCaseInsensitiveCompare(provider) == .orderedSame
            }) {
                return exactMatch
            }
            return applicable.first { $0.provider.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        }

        if let generalRate = applicable.first(where: {
            $0.provider.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }) {
            return generalRate
        }
        return applicable.count == 1 ? applicable.first : nil
    }

    private static func contains(
        year: Int,
        month: Int,
        startYear: Int,
        startMonth: Int,
        endYear: Int?,
        endMonth: Int?
    ) -> Bool {
        let period = year * 12 + month
        let start = startYear * 12 + startMonth
        let end = endYear.map { $0 * 12 + (endMonth ?? 12) } ?? Int.max
        return period >= start && period <= end
    }
}
