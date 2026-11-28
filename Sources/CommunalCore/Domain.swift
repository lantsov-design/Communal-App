import Foundation

public enum Utility: String, Codable, CaseIterable, Identifiable {
    case electricity, gas, water, rent, trash
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .electricity: return "Свет"
        case .gas: return "Газ"
        case .water: return "Вода"
        case .rent: return "Квартплата"
        case .trash: return "ТБО"
        }
    }
    public var unit: String {
        switch self {
        case .electricity: return "кВт·ч"
        case .gas, .water: return "м³"
        case .rent, .trash: return "₽"
        }
    }
}

public enum ChargeStatus: String, Codable, CaseIterable, Identifiable {
    case paid = "Оплачено"
    case unpaid = "Не оплачено"
    case noConsumption = "Отсутствует потребление"
    case draft = "Черновик"
    public var id: String { rawValue }

    public static func imported(_ value: String?) -> ChargeStatus {
        let text = (value ?? "").lowercased()
        if text.contains("не оплач") { return .unpaid }
        if text.contains("отсутств") || text.contains("отсутсв") { return .noConsumption }
        if text.contains("оплачено") { return .paid }
        return .draft
    }
}

public struct UtilityRecord: Codable, Identifiable, Equatable {
    public var id: UUID
    public var utility: Utility
    public var year: Int
    public var month: Int
    public var previousReading: Double?
    public var currentReading: Double?
    public var fixedAmount: Double?
    public var tariff: Double?
    public var lowTariff: Double?
    public var highTariff: Double?
    public var threshold: Double?
    public var consumptionOverride: Double?
    public var amountOverride: Double?
    public var status: ChargeStatus
    public var accountNumber: String
    public var provider: String
    public var note: String
    public var rawValues: [String: String]
    public var anomaly: Bool

    public init(id: UUID = UUID(), utility: Utility, year: Int, month: Int,
                previousReading: Double? = nil, currentReading: Double? = nil,
                fixedAmount: Double? = nil, tariff: Double? = nil,
                lowTariff: Double? = nil, highTariff: Double? = nil, threshold: Double? = nil,
                consumptionOverride: Double? = nil, amountOverride: Double? = nil,
                status: ChargeStatus = .draft, accountNumber: String = "", provider: String = "",
                note: String = "", rawValues: [String: String] = [:], anomaly: Bool = false) {
        self.id = id; self.utility = utility; self.year = year; self.month = month
        self.previousReading = previousReading; self.currentReading = currentReading
        self.fixedAmount = fixedAmount; self.tariff = tariff
        self.lowTariff = lowTariff; self.highTariff = highTariff; self.threshold = threshold
        self.consumptionOverride = consumptionOverride; self.amountOverride = amountOverride
        self.status = status; self.accountNumber = accountNumber; self.provider = provider
        self.note = note; self.rawValues = rawValues; self.anomaly = anomaly
    }

    public var consumption: Double? {
        if let consumptionOverride { return consumptionOverride }
        guard let previousReading, let currentReading else { return nil }
        let delta = currentReading - previousReading
        return utility == .water && delta < 0 ? 0 : delta
    }

    public var calculatedAmount: Double? {
        if utility != .rent && utility != .trash && currentReading == nil { return nil }
        if let amountOverride { return amountOverride }
        if utility == .rent || utility == .trash { return fixedAmount }
        guard let consumption else { return nil }
        if utility == .electricity {
            guard let lowTariff, let highTariff, let threshold else { return nil }
            let lowUnits = min(max(consumption, 0), threshold)
            let highUnits = max(consumption - threshold, 0)
            return (lowUnits * lowTariff + highUnits * highTariff).roundedCurrency
        }
        guard let tariff else { return nil }
        return (max(consumption, 0) * tariff).roundedCurrency
    }

    public mutating func invalidateCalculationOverrides(ifInputsChangedFrom original: UtilityRecord) {
        let readingsChanged = previousReading != original.previousReading ||
            currentReading != original.currentReading
        let calculationInputsChanged = readingsChanged ||
            fixedAmount != original.fixedAmount ||
            tariff != original.tariff ||
            lowTariff != original.lowTariff ||
            highTariff != original.highTariff ||
            threshold != original.threshold ||
            consumptionOverride != original.consumptionOverride
        if calculationInputsChanged { amountOverride = nil }
        if readingsChanged { consumptionOverride = nil }
    }

    public var periodKey: String { "\(year)-\(String(format: "%02d", month))" }
}

public struct TariffPeriod: Codable, Identifiable, Equatable {
    public var id: UUID
    public var utility: Utility
    public var startYear: Int
    public var startMonth: Int
    public var endYear: Int?
    public var endMonth: Int?
    public var provider: String
    public var rate: Double?
    public var ranges: [TariffRange]
    public init(id: UUID = UUID(), utility: Utility, startYear: Int, startMonth: Int,
                endYear: Int? = nil, endMonth: Int? = nil, provider: String = "",
                rate: Double? = nil, ranges: [TariffRange] = []) {
        self.id = id; self.utility = utility; self.startYear = startYear; self.startMonth = startMonth
        self.endYear = endYear; self.endMonth = endMonth; self.provider = provider
        self.rate = rate; self.ranges = ranges
    }
}

public struct TariffRange: Codable, Identifiable, Equatable {
    public var id: UUID
    public var lowerBound: Double
    public var upperBound: Double?
    public var rate: Double
    public init(id: UUID = UUID(), lowerBound: Double, upperBound: Double?, rate: Double) {
        self.id = id; self.lowerBound = lowerBound; self.upperBound = upperBound; self.rate = rate
    }
}

public struct ProviderAccount: Codable, Identifiable, Equatable {
    public var id: UUID
    public var utility: Utility
    public var provider: String
    public var accountNumber: String
    public var startYear: Int
    public var startMonth: Int
    public var endYear: Int?
    public var endMonth: Int?
    public init(id: UUID = UUID(), utility: Utility, provider: String, accountNumber: String,
                startYear: Int, startMonth: Int, endYear: Int? = nil, endMonth: Int? = nil) {
        self.id = id; self.utility = utility; self.provider = provider; self.accountNumber = accountNumber
        self.startYear = startYear; self.startMonth = startMonth; self.endYear = endYear; self.endMonth = endMonth
    }
}

public struct JournalEntry: Codable, Identifiable, Equatable {
    public var id: UUID
    public var timestamp: Date
    public var action: String
    public var details: String
    public init(id: UUID = UUID(), timestamp: Date = Date(), action: String, details: String) {
        self.id = id; self.timestamp = timestamp; self.action = action; self.details = details
    }
}

public struct AppDatabase: Codable {
    public var schemaVersion = 1
    public var records: [UtilityRecord] = []
    public var tariffs: [TariffPeriod] = []
    public var accounts: [ProviderAccount] = []
    public var journal: [JournalEntry] = []
    public var referenceDataSeeded: Bool

    public init(referenceDataSeeded: Bool = false) {
        self.referenceDataSeeded = referenceDataSeeded
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, records, tariffs, accounts, journal, referenceDataSeeded
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        records = try container.decodeIfPresent([UtilityRecord].self, forKey: .records) ?? []
        tariffs = try container.decodeIfPresent([TariffPeriod].self, forKey: .tariffs) ?? []
        accounts = try container.decodeIfPresent([ProviderAccount].self, forKey: .accounts) ?? []
        journal = try container.decodeIfPresent([JournalEntry].self, forKey: .journal) ?? []
        referenceDataSeeded = try container.decodeIfPresent(Bool.self, forKey: .referenceDataSeeded)
            ?? (!tariffs.isEmpty || !accounts.isEmpty)
    }
}

public struct MonthlySummary: Identifiable, Equatable {
    public var id: String { "\(year)-\(month)" }
    public var year: Int
    public var month: Int
    public var consumption: [Utility: Double]
    public var amount: [Utility: Double]
    public var total: Double { amount.values.reduce(0, +).roundedCurrency }
}

public extension Double {
    var roundedCurrency: Double { (self * 100).rounded() / 100 }
}

public enum RussianMonth {
    public static let names = ["Январь", "Февраль", "Март", "Апрель", "Май", "Июнь",
                               "Июль", "Август", "Сентябрь", "Октябрь", "Ноябрь", "Декабрь"]
    public static func index(_ text: String) -> Int? {
        names.firstIndex { $0.caseInsensitiveCompare(text.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame }
            .map { $0 + 1 }
    }
}
