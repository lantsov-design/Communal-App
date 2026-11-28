import Foundation

public enum CalculationError: Error, Equatable {
    case invalidRange
    case overlappingPeriods
}

public enum CalculationEngine {
    public static func progressive(consumption: Double, ranges: [TariffRange]) throws -> Double {
        guard consumption >= 0 else { return 0 }
        let sorted = ranges.sorted { $0.lowerBound < $1.lowerBound }
        for (index, range) in sorted.enumerated() {
            if range.lowerBound < 0 || range.rate < 0 { throw CalculationError.invalidRange }
            if let upper = range.upperBound, upper <= range.lowerBound { throw CalculationError.invalidRange }
            if index > 0 {
                let prev = sorted[index - 1]
                guard let prevUpper = prev.upperBound, prevUpper <= range.lowerBound else {
                    throw CalculationError.overlappingPeriods
                }
            }
        }
        return sorted.reduce(0) { result, range in
            let upper = range.upperBound ?? Double.greatestFiniteMagnitude
            let units = max(0, min(consumption, upper) - range.lowerBound)
            return result + units * range.rate
        }.roundedCurrency
    }

    public static func progressive(consumption: Double, threshold: Double, low: Double, high: Double) -> Double {
        let normalized = max(0, consumption)
        return (min(normalized, threshold) * low + max(normalized - threshold, 0) * high).roundedCurrency
    }

    public static func summary(records: [UtilityRecord]) -> [MonthlySummary] {
        let groups = Dictionary(grouping: records, by: { "\($0.year)-\($0.month)" })
        return groups.values.compactMap { rows in
            guard let first = rows.first else { return nil }
            var consumption: [Utility: Double] = [:]
            var amount: [Utility: Double] = [:]
            for row in rows {
                if let value = row.consumption { consumption[row.utility, default: 0] += value }
                if let value = row.calculatedAmount { amount[row.utility, default: 0] += value }
            }
            amount = amount.mapValues(\.roundedCurrency)
            return MonthlySummary(year: first.year, month: first.month, consumption: consumption, amount: amount)
        }.sorted { ($0.year, $0.month) < ($1.year, $1.month) }
    }

    public static func validateNoTariffOverlap(_ periods: [TariffPeriod]) -> [TariffPeriod] {
        let grouped = Dictionary(grouping: periods, by: { "\($0.utility.rawValue)|\($0.provider)" })
        return grouped.values.flatMap { values in
            values.sorted { ($0.startYear, $0.startMonth) < ($1.startYear, $1.startMonth) }.filter { period in
                guard let next = values.filter({ ($0.startYear, $0.startMonth) > (period.startYear, period.startMonth) })
                    .min(by: { ($0.startYear, $0.startMonth) < ($1.startYear, $1.startMonth) }) else { return false }
                let end = (period.endYear ?? Int.max, period.endMonth ?? 12)
                return end >= (next.startYear, next.startMonth)
            }
        }
    }
}
