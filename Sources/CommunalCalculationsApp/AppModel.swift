import Foundation
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import CommunalCore

enum AppSection: String, CaseIterable, Identifiable, Hashable {
    case records = "Записи"
    case tariffs = "Тарифы"
    case accounts = "Поставщики и счета"
    case summary = "Сводная"
    case exchange = "Импорт / Экспорт"
    case settings = "Настройки"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .records: return "list.bullet.rectangle"
        case .tariffs: return "chart.bar.xaxis"
        case .accounts: return "person.text.rectangle"
        case .summary: return "tablecells"
        case .exchange: return "arrow.left.arrow.right"
        case .settings: return "gearshape"
        }
    }
}

@MainActor
final class AppModel: ObservableObject {
    @Published var database = AppDatabase()
    @Published var section: AppSection? = .records
    @Published var utility: Utility = .electricity
    @Published var search = ""
    @Published var message: String?
    @Published var selectedRecordIDs: Set<UUID> = []
    @Published var appearance = UserDefaults.standard.string(forKey: "appearance") ?? "Системная" {
        didSet { UserDefaults.standard.set(appearance, forKey: "appearance") }
    }
    private var repository: SQLiteRepository?
    private var recentRecordEdits: [UUID: Date] = [:]

    init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CommunalCalculations", isDirectory: true)
        do {
            let store = try SQLiteRepository(url: support.appendingPathComponent("communal.sqlite"))
            repository = store
            database = try store.load()
            seedReferenceDataIfNeeded()
        } catch {
            repository = nil
            message = "Не удалось открыть локальную базу: \(error.localizedDescription)"
        }
    }

    var filteredRecords: [UtilityRecord] {
        database.records.filter { record in
            record.utility == utility &&
            (search.isEmpty || "\(record.year) \(RussianMonth.names[safe: record.month - 1] ?? "") \(record.status.rawValue) \(record.note) \(record.provider) \(record.accountNumber)"
                .localizedCaseInsensitiveContains(search))
        }.sorted { ($0.year, $0.month) > ($1.year, $1.month) }
    }

    var selected: UtilityRecord? {
        guard selectedRecordIDs.count == 1, let id = selectedRecordIDs.first else { return nil }
        return database.records.first { $0.id == id }
    }

    func newRecord(utility: Utility, year: Int, month: Int, previousReading: Double? = nil) -> UtilityRecord {
        ReferenceDataResolver.makeRecord(
            utility: utility,
            year: year,
            month: month,
            previousReading: previousReading,
            database: database
        )
    }

    func addRecord() {
        let calendar = Calendar.current
        let now = Date()
        addRecord(newRecord(
            utility: utility,
            year: calendar.component(.year, from: now),
            month: calendar.component(.month, from: now)
        ))
    }

    func addRecord(_ record: UtilityRecord) {
        let previousDatabase = database
        let previousSelection = selectedRecordIDs
        database.records.append(record)
        selectedRecordIDs = [record.id]
        appendJournal(action: "Добавлена запись", details: recordName(record))
        if !save() {
            database = previousDatabase
            selectedRecordIDs = previousSelection
        }
    }

    func updateRecord(_ updatedRecord: UtilityRecord, action: String = "Изменена запись") {
        guard let index = database.records.firstIndex(where: { $0.id == updatedRecord.id }) else { return }
        var updated = updatedRecord
        let current = database.records[index]
        updated.invalidateCalculationOverrides(ifInputsChangedFrom: current)
        guard database.records[index] != updated else { return }
        let previousDatabase = database
        database.records[index] = updated
        let name = recordName(updated)
        let now = Date()
        if action == "Изменена запись",
           let lastEdit = recentRecordEdits[updated.id],
           now.timeIntervalSince(lastEdit) < 15,
           let entryIndex = database.journal.lastIndex(where: {
               $0.action == action && $0.details == name
           }) {
            database.journal[entryIndex].timestamp = now
        } else {
            appendJournal(action: action, details: name)
        }
        recentRecordEdits[updated.id] = now
        if !save() { database = previousDatabase }
    }

    func markSelectedPaid() {
        guard var record = selected else { return }
        record.status = .paid
        updateRecord(record, action: "Изменён статус")
    }

    func deleteRecords(ids: Set<UUID>) {
        let removed = database.records.filter { ids.contains($0.id) }
        guard !removed.isEmpty else { return }
        let previousDatabase = database
        database.records.removeAll { ids.contains($0.id) }
        for record in removed {
            appendJournal(action: "Удалена запись", details: recordName(record))
        }
        if save() {
            selectedRecordIDs.subtract(ids)
        } else {
            database = previousDatabase
        }
    }

    func saveTariff(_ tariff: TariffPeriod) -> Bool {
        let previousDatabase = database
        let action: String
        if let index = database.tariffs.firstIndex(where: { $0.id == tariff.id }) {
            guard database.tariffs[index] != tariff else { return true }
            database.tariffs[index] = tariff
            action = "Изменён тариф"
        } else {
            database.tariffs.append(tariff)
            action = "Добавлен тариф"
        }
        appendJournal(action: action, details: tariffName(tariff))
        guard save() else {
            database = previousDatabase
            return false
        }
        return true
    }

    func deleteTariffs(ids: Set<UUID>) {
        let removed = database.tariffs.filter { ids.contains($0.id) }
        guard !removed.isEmpty else { return }
        let previousDatabase = database
        database.tariffs.removeAll { ids.contains($0.id) }
        for tariff in removed {
            appendJournal(action: "Удалён тариф", details: tariffName(tariff))
        }
        if !save() { database = previousDatabase }
    }

    func saveAccount(_ account: ProviderAccount) -> Bool {
        let previousDatabase = database
        let action: String
        if let index = database.accounts.firstIndex(where: { $0.id == account.id }) {
            guard database.accounts[index] != account else { return true }
            database.accounts[index] = account
            action = "Изменён поставщик / счёт"
        } else {
            database.accounts.append(account)
            action = "Добавлен поставщик / счёт"
        }
        appendJournal(action: action, details: accountName(account))
        guard save() else {
            database = previousDatabase
            return false
        }
        return true
    }

    func deleteAccounts(ids: Set<UUID>) {
        let removed = database.accounts.filter { ids.contains($0.id) }
        guard !removed.isEmpty else { return }
        let previousDatabase = database
        database.accounts.removeAll { ids.contains($0.id) }
        for account in removed {
            appendJournal(action: "Удалён поставщик / счёт", details: accountName(account))
        }
        if !save() { database = previousDatabase }
    }

    func clearDatabase() {
        guard let repository else {
            message = "Локальная база данных недоступна."
            return
        }
        var emptyDatabase = AppDatabase(referenceDataSeeded: true)
        emptyDatabase.schemaVersion = database.schemaVersion
        do {
            try repository.save(emptyDatabase)
            database = emptyDatabase
            selectedRecordIDs = []
            recentRecordEdits.removeAll()
            message = "База данных очищена."
        } catch {
            message = "Не удалось очистить базу данных: \(error.localizedDescription)"
        }
    }

    func importWorkbook() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.init(filenameExtension: "xlsx")!]
        panel.allowsMultipleSelection = false
        panel.message = "Выберите исходную книгу с шестью листами"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let duplicatePolicy: DuplicatePolicy
            if database.records.isEmpty {
                duplicatePolicy = .replace
            } else {
                let alert = NSAlert()
                alert.messageText = "Как обработать совпадающие месяцы?"
                alert.informativeText = "При совпадении услуги и месяца выберите действие. Несовпадающие записи будут добавлены."
                alert.addButton(withTitle: "Заменить")
                alert.addButton(withTitle: "Пропустить")
                alert.addButton(withTitle: "Объединить")
                alert.addButton(withTitle: "Отмена")
                switch alert.runModal() {
                case .alertFirstButtonReturn: duplicatePolicy = .replace
                case .alertSecondButtonReturn: duplicatePolicy = .skip
                case .alertThirdButtonReturn: duplicatePolicy = .merge
                default: return
                }
            }
            var updated = database
            let report = try WorkbookService.importWorkbook(at: url, into: &updated,
                                                            duplicatePolicy: duplicatePolicy)
            updated.journal.append(JournalEntry(
                action: "Импорт книги",
                details: "XLSX: добавлено \(report.added), обновлено \(report.updated), пропущено \(report.skipped)"
            ))
            database = updated
            guard save() else { return }
            var details = ["Импорт завершён: добавлено \(report.added), обновлено \(report.updated), пропущено \(report.skipped)."]
            if !report.errors.isEmpty { details.append("Ошибки:\n" + report.errors.joined(separator: "\n")) }
            if !report.warnings.isEmpty { details.append("Предупреждения:\n" + report.warnings.joined(separator: "\n")) }
            message = details.joined(separator: "\n\n")
        } catch { message = "Ошибка импорта: \(error.localizedDescription)" }
    }

    func exportWorkbook() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.init(filenameExtension: "xlsx")!]
        panel.nameFieldStringValue = "Коммунальные расчёты.xlsx"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try WorkbookService.exportWorkbook(database: database, to: url)
            message = "Книга сохранена: \(url.lastPathComponent)"
        } catch { message = "Ошибка экспорта: \(error.localizedDescription)" }
    }

    func backup() {
        guard let repository else {
            message = "Локальная база данных недоступна."
            return
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "Коммунальные расчёты — резервная копия.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try repository.exportBackup(to: url, database: database)
            message = "Резервная копия сохранена."
        } catch { message = "Ошибка резервного копирования: \(error.localizedDescription)" }
    }

    func restore() {
        guard let repository else {
            message = "Локальная база данных недоступна."
            return
        }
        let alert = NSAlert()
        alert.messageText = "Заменить текущие данные?"
        alert.informativeText = "Текущая база будет заменена выбранной резервной копией."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Продолжить")
        alert.addButton(withTitle: "Отмена")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            database = try repository.restoreBackup(from: url)
            selectedRecordIDs = []
            recentRecordEdits.removeAll()
            message = "Резервная копия восстановлена."
        } catch { message = "Не удалось восстановить резервную копию: \(error.localizedDescription)" }
    }

    @discardableResult
    func save() -> Bool {
        guard let repository else {
            message = "Локальная база данных недоступна."
            return false
        }
        do {
            try repository.save(database)
            return true
        } catch {
            message = "Ошибка сохранения: \(error.localizedDescription)"
            return false
        }
    }

    private func seedReferenceDataIfNeeded() {
        guard !database.referenceDataSeeded else { return }
        database.tariffs = Self.defaultTariffs()
        database.referenceDataSeeded = true
        save()
    }

    private func appendJournal(action: String, details: String) {
        database.journal.append(JournalEntry(action: action, details: details))
    }

    private func recordName(_ record: UtilityRecord) -> String {
        let month = RussianMonth.names.indices.contains(record.month - 1)
            ? RussianMonth.names[record.month - 1]
            : "\(record.month)"
        return "\(record.utility.title), \(month) \(record.year)"
    }

    private func tariffName(_ tariff: TariffPeriod) -> String {
        let start = RussianMonth.names.indices.contains(tariff.startMonth - 1)
            ? RussianMonth.names[tariff.startMonth - 1]
            : "\(tariff.startMonth)"
        let provider = tariff.provider.isEmpty ? "" : ", \(tariff.provider)"
        return "\(tariff.utility.title), \(start) \(tariff.startYear)\(provider)"
    }

    private func accountName(_ account: ProviderAccount) -> String {
        "\(account.utility.title), \(account.provider), счёт \(account.accountNumber)"
    }

    private static func defaultTariffs() -> [TariffPeriod] {
        func electric(_ y: Int, _ m: Int, _ threshold: Double, _ low: Double, _ high: Double, _ endY: Int?, _ endM: Int?) -> TariffPeriod {
            TariffPeriod(utility: .electricity, startYear: y, startMonth: m, endYear: endY, endMonth: endM,
                         ranges: [TariffRange(lowerBound: 0, upperBound: threshold, rate: low),
                                  TariffRange(lowerBound: threshold, upperBound: nil, rate: high)])
        }
        func rate(_ utility: Utility, _ y: Int, _ m: Int, _ value: Double, _ endY: Int?, _ endM: Int?) -> TariffPeriod {
            TariffPeriod(utility: utility, startYear: y, startMonth: m, endYear: endY, endMonth: endM, rate: value)
        }
        return [
            electric(2022, 4, 150, 1.56, 2.12, 2022, 12), electric(2023, 1, 150, 1.83, 2.49, 2023, 9),
            electric(2023, 10, 70, 0.82, 1.88, 2023, 12), electric(2024, 1, 70, 1.08, 2.48, 2024, 6),
            electric(2024, 7, 70, 1.26, 2.89, 2025, 5), electric(2025, 6, 100, 1.88, 4.33, 2025, 9),
            electric(2025, 10, 100, 1.91, 4.40, 2026, 9), electric(2026, 10, 150, 2.86, 6.55, 2027, 12),
            rate(.gas, 2022, 4, 3.22, 2022, 12), rate(.gas, 2023, 1, 4.45, 2023, 9),
            rate(.gas, 2023, 10, 3.79, 2024, 6), rate(.gas, 2024, 7, 5.12, 2025, 5),
            rate(.gas, 2025, 6, 6.10, 2025, 12), rate(.gas, 2026, 1, 6.20, 2026, 9), rate(.gas, 2026, 10, 7.39, nil, nil),
            rate(.water, 2022, 4, 54.04, 2022, 12), rate(.water, 2023, 1, 63.55, 2024, 6),
            rate(.water, 2024, 7, 68.54, 2025, 5), rate(.water, 2025, 6, 78.38, 2025, 12),
            rate(.water, 2026, 1, 79.70, 2026, 9), rate(.water, 2026, 10, 88.40, nil, nil),
            rate(.rent, 2022, 4, 280, 2022, 12), rate(.rent, 2023, 1, 380, 2023, 1),
            rate(.rent, 2023, 2, 280, 2024, 3), rate(.rent, 2024, 4, 306, 2024, 6),
            rate(.rent, 2024, 7, 350, 2024, 12), rate(.rent, 2025, 1, 1, 2025, 1),
            rate(.rent, 2025, 2, 350, 2025, 6), rate(.rent, 2025, 7, 385, 2025, 9),
            rate(.rent, 2025, 10, 860, 2025, 12), rate(.rent, 2026, 1, 942, nil, nil),
            rate(.trash, 2022, 4, 150, 2022, 12), rate(.trash, 2023, 1, 250, 2023, 1),
            rate(.trash, 2023, 2, 150, 2024, 3), rate(.trash, 2024, 4, 37, 2024, 6),
            rate(.trash, 2024, 7, 42, 2024, 12), rate(.trash, 2025, 1, 1, 2025, 1),
            rate(.trash, 2025, 2, 42, 2025, 6), rate(.trash, 2025, 7, 77.31, 2025, 12),
            rate(.trash, 2026, 1, 89, 2026, 9), rate(.trash, 2026, 10, 118, nil, nil)
        ]
    }
}

private extension Array {
    subscript(safe index: Index) -> Element? { indices.contains(index) ? self[index] : nil }
}
