import Foundation

public enum DuplicatePolicy {
    case replace, skip, merge
}

public struct WorkbookImportReport {
    public var added = 0
    public var updated = 0
    public var skipped = 0
    public var warnings: [String] = []
    public var errors: [String] = []
    public init() {}
}

public enum WorkbookError: Error, LocalizedError {
    case notAnXLSX
    case invalidWorkbook(String)
    case archiveToolUnavailable
    public var errorDescription: String? {
        switch self {
        case .notAnXLSX: return "Выберите файл .xlsx"
        case .invalidWorkbook(let text): return text
        case .archiveToolUnavailable: return "Для работы с XLSX нужна системная утилита zip/unzip"
        }
    }
}

/// Six-sheet XLSX adapter. Imported cached numbers and formulas are retained in rawValues for reconciliation.
public enum WorkbookService {
    private static let sheetNames = ["Свет", "Газ", "Вода", "Квартира", "Мусор", "Сводная"]
    private static let utilitySheets: [(String, Utility)] = [
        ("Свет", .electricity), ("Газ", .gas), ("Вода", .water),
        ("Квартира", .rent), ("Мусор", .trash)
    ]

    public static func importWorkbook(at url: URL, into database: inout AppDatabase,
                                      duplicatePolicy: DuplicatePolicy = .replace) throws -> WorkbookImportReport {
        guard url.pathExtension.lowercased() == "xlsx" else { throw WorkbookError.notAnXLSX }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("communal-import-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try run("/usr/bin/unzip", ["-q", url.path, "-d", directory.path])

        let shared = try parseSharedStrings(directory.appendingPathComponent("xl/sharedStrings.xml"))
        var report = WorkbookImportReport()
        var imported: [UtilityRecord] = []
        for (index, pair) in utilitySheets.enumerated() {
            let sheetFile = directory.appendingPathComponent("xl/worksheets/sheet\(index + 1).xml")
            guard FileManager.default.fileExists(atPath: sheetFile.path) else {
                report.errors.append("Не найден лист «\(pair.0)»")
                continue
            }
            let rows = try parseWorksheet(sheetFile, sharedStrings: shared)
            imported += parseRecords(rows: rows, utility: pair.1, sheet: pair.0, report: &report)
        }

        for record in imported {
            if let existingIndex = database.records.firstIndex(where: {
                $0.utility == record.utility && $0.year == record.year && $0.month == record.month
            }) {
                switch duplicatePolicy {
                case .skip:
                    report.skipped += 1
                case .replace:
                    database.records[existingIndex] = record
                    report.updated += 1
                case .merge:
                    var merged = database.records[existingIndex]
                    merged.previousReading = record.previousReading ?? merged.previousReading
                    merged.currentReading = record.currentReading ?? merged.currentReading
                    merged.fixedAmount = record.fixedAmount ?? merged.fixedAmount
                    merged.tariff = record.tariff ?? merged.tariff
                    merged.lowTariff = record.lowTariff ?? merged.lowTariff
                    merged.highTariff = record.highTariff ?? merged.highTariff
                    merged.threshold = record.threshold ?? merged.threshold
                    merged.amountOverride = record.amountOverride ?? merged.amountOverride
                    if !record.note.isEmpty { merged.note = record.note }
                    merged.rawValues.merge(record.rawValues) { _, latest in latest }
                    database.records[existingIndex] = merged
                    report.updated += 1
                }
            } else {
                database.records.append(record)
                report.added += 1
            }
        }
        database.records.sort { ($0.year, $0.month, $0.utility.rawValue) < ($1.year, $1.month, $1.utility.rawValue) }
        database.journal.append(JournalEntry(action: "Импорт XLSX",
            details: "\(url.lastPathComponent): добавлено \(report.added), обновлено \(report.updated), пропущено \(report.skipped)"))
        return report
    }

    public static func exportWorkbook(database: AppDatabase, to url: URL) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("communal-export-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory.appendingPathComponent("xl/worksheets"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let packageFiles: [(String, String)] = [
            ("[Content_Types].xml", contentTypes),
            ("_rels/.rels", rootRelationships),
            ("xl/workbook.xml", workbookXML),
            ("xl/_rels/workbook.xml.rels", workbookRelationships)
        ]
        for (path, text) in packageFiles {
            let destination = directory.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: destination)
        }
        let rowsBySheet = exportRows(database: database)
        for (index, rows) in rowsBySheet.enumerated() {
            let xml = worksheetXML(rows)
            try Data(xml.utf8).write(to: directory.appendingPathComponent("xl/worksheets/sheet\(index + 1).xml"))
        }
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        try run("/usr/bin/zip", ["-q", "-r", url.path, "."], currentDirectory: directory)
    }

    private static func parseRecords(rows: [[Int: CellValue]], utility: Utility, sheet: String,
                                     report: inout WorkbookImportReport) -> [UtilityRecord] {
        var records: [UtilityRecord] = []
        var account = ""
        var provider = ""
        var currentElectricityThreshold: Double?
        for (zeroIndex, cells) in rows.enumerated() {
            let rowNumber = zeroIndex + 1
            let textA = cells[1]?.value ?? ""
            if utility == .rent || utility == .trash {
                if textA.lowercased().contains("р/с") {
                    account = textA.replacingOccurrences(of: "р/с", with: "", options: .caseInsensitive)
                        .trimmingCharacters(in: .whitespaces)
                    if let p = cells[6]?.value, !p.isEmpty { provider = p }
                    continue
                }
                if let p = cells[6]?.value, !p.isEmpty { provider = p }
                guard let month = integer(cells[3]?.value), let year = integer(cells[4]?.value),
                      let amount = number(cells[1]?.value) else { continue }
                let statusText = cells[5]?.value
                var record = UtilityRecord(utility: utility, year: year, month: month,
                    fixedAmount: amount, status: .imported(statusText), accountNumber: account,
                    provider: provider, note: cells[6]?.value ?? "", rawValues: raw(cells))
                if isKnownFixedAnomaly(utility: utility, year: year, month: month, amount: amount) {
                    record.anomaly = true
                    report.warnings.append("\(sheet), строка \(rowNumber): подозрительное начисление \(format(amount)) ₽; исходное значение сохранено")
                }
                records.append(record)
                continue
            }

            let monthColumn = utility == .electricity ? 10 : 6
            let yearColumn = utility == .electricity ? 11 : 8
            let accountColumn = utility == .electricity ? 13 : 10
            let providerColumn = utility == .electricity ? 14 : 11
            if let value = cells[accountColumn]?.value, !value.isEmpty { account = value }
            let providerAndNote = splitProviderNote(cells[providerColumn]?.value)
            if !providerAndNote.provider.isEmpty { provider = providerAndNote.provider }
            guard let month = integer(cells[monthColumn]?.value), (1...12).contains(month),
                  let year = integer(cells[yearColumn]?.value) else { continue }
            let previous = number(cells[1]?.value)
            let current = number(cells[2]?.value)
            let cachedAmount = number(cells[utility == .electricity ? 8 : 5]?.value)
            let status = ChargeStatus.imported(cells[utility == .electricity ? 12 : 9]?.value)
            var rawValues = raw(cells)
            if utility == .electricity, let formulaThreshold = thresholdFromFormula(cells) {
                currentElectricityThreshold = formulaThreshold
            }
            let threshold = utility == .electricity ? (currentElectricityThreshold ?? 150) : nil
            if let threshold { rawValues["threshold_formula"] = String(threshold) }
            let record = UtilityRecord(
                utility: utility, year: year, month: month, previousReading: previous,
                currentReading: current, tariff: utility == .electricity ? nil : number(cells[4]?.value),
                lowTariff: utility == .electricity ? number(cells[4]?.value) : nil,
                highTariff: utility == .electricity ? number(cells[5]?.value) : nil,
                threshold: threshold, amountOverride: current == nil ? nil : cachedAmount,
                status: status, accountNumber: account, provider: provider,
                note: providerAndNote.note,
                rawValues: rawValues
            )
            var recordWithWarnings = record
            if current == nil, let cachedAmount, cachedAmount != 0 {
                report.warnings.append("\(sheet), строка \(rowNumber): текущие показания отсутствуют, исходная сумма \(format(cachedAmount)) ₽ сохранена только в данных ячеек и не включена в расчёт")
                recordWithWarnings.anomaly = true
            }
            if utility == .electricity,
               let consumption = record.consumption, let threshold,
               let low = record.lowTariff, let high = record.highTariff,
               let cached = cachedAmount {
                let calculated = CalculationEngine.progressive(consumption: consumption, threshold: threshold, low: low, high: high)
                if abs(calculated - cached) > 0.02 {
                    report.warnings.append("\(sheet), строка \(rowNumber): формула/кэш Excel расходится с расчетом (\(format(calculated)) ₽ против \(format(cached)) ₽)")
                    recordWithWarnings.anomaly = true
                }
            }
            if utility == .water, let consumption = record.consumption, consumption == 0,
               status == .noConsumption { /* Explicitly preserve the workbook's no-consumption state. */ }
            records.append(recordWithWarnings)
        }
        return records
    }

    private static func raw(_ cells: [Int: CellValue]) -> [String: String] {
        Dictionary(uniqueKeysWithValues: cells.map { index, cell in
            let key = columnName(index)
            return (key, cell.formula.map { "=\($0) [\(cell.value)]" } ?? cell.value)
        })
    }

    private static func thresholdFromFormula(_ cells: [Int: CellValue]) -> Double? {
        for cell in cells.values {
            guard let formula = cell.formula else { continue }
            if let match = formula.range(of: #">\s*(\d+(?:\.\d+)?)"#, options: .regularExpression) {
                let text = formula[match].replacingOccurrences(of: ">", with: "").trimmingCharacters(in: .whitespaces)
                return Double(text)
            }
        }
        return nil
    }

    private struct CellValue { var value: String; var formula: String? }

    private static func parseSharedStrings(_ url: URL) throws -> [String] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        let delegate = WorksheetParser(sharedStrings: [])
        let parser = XMLParser(contentsOf: url)
        parser?.delegate = delegate
        guard parser?.parse() == true else { throw WorkbookError.invalidWorkbook("Не удалось прочитать sharedStrings.xml") }
        return delegate.sharedStringValues
    }

    private static func parseWorksheet(_ url: URL, sharedStrings: [String]) throws -> [[Int: CellValue]] {
        let delegate = WorksheetParser(sharedStrings: sharedStrings)
        let parser = XMLParser(contentsOf: url)
        parser?.delegate = delegate
        guard parser?.parse() == true else { throw WorkbookError.invalidWorkbook("Поврежден лист \(url.lastPathComponent)") }
        return delegate.rows
    }

    private static func integer(_ value: String?) -> Int? {
        guard let value else { return nil }
        if let n = Int(value.trimmingCharacters(in: .whitespaces)) { return n }
        if let n = number(value), n.rounded() == n { return Int(n) }
        return RussianMonth.index(value)
    }
    private static func number(_ value: String?) -> Double? {
        guard let value else { return nil }
        let normalized = value.replacingOccurrences(of: "\u{00a0}", with: "")
            .replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ",", with: ".")
        return Double(normalized)
    }
    private static func format(_ value: Double) -> String { String(format: "%.2f", value) }
    private static func providerNoteCell(_ provider: String, _ note: String) -> String {
        note.isEmpty ? provider : "\(provider)\nПримечание: \(note)"
    }
    private static func splitProviderNote(_ value: String?) -> (provider: String, note: String) {
        guard let value else { return ("", "") }
        let marker = "\nПримечание: "
        guard let range = value.range(of: marker) else { return (value, "") }
        return (String(value[..<range.lowerBound]), String(value[range.upperBound...]))
    }
    private static func isKnownFixedAnomaly(utility: Utility, year: Int, month: Int, amount: Double) -> Bool {
        guard utility == .rent || utility == .trash else { return false }
        if year == 2025 && month == 1 && amount == 1 { return true }
        if utility == .rent {
            return (year == 2023 && month == 1 && amount == 380) ||
                (year == 2024 && (4...6).contains(month) && amount == 306) ||
                (year == 2025 && (7...9).contains(month) && amount == 385)
        }
        return (year == 2023 && month == 1 && amount == 250) ||
            (year == 2024 && (4...6).contains(month) && amount == 37)
    }

    private static func exportRows(database: AppDatabase) -> [[[String?]]] {
        let rows = Dictionary(grouping: database.records, by: \.utility)
        func sorted(_ utility: Utility) -> [UtilityRecord] {
            (rows[utility] ?? []).sorted { ($0.year, $0.month) < ($1.year, $1.month) }
        }
        let electricityHeader = ["Показания пред. месяца", "Показания текущего месяца", "Потребление за месяц, КВат",
            "Тариф до порога", "Тариф свыше порога", "К оплате до порога", "К оплате свыше порога",
            "К оплате (Сумма)", "За месяц", "Числ. индекс", "Год", "Статус", "р/с", "Поставщик / примечание"]
        var electric: [[String?]] = [electricityHeader.map(Optional.some)]
        for r in sorted(.electricity) {
            let c = r.consumption ?? 0
            let low = r.lowTariff ?? 0, high = r.highTariff ?? 0, threshold = r.threshold ?? 150
            electric.append([fmt(r.previousReading), fmt(r.currentReading), fmt(r.consumption),
                fmt(r.lowTariff), fmt(r.highTariff), fmt(min(c, threshold) * low),
                fmt(max(c - threshold, 0) * high), fmt(r.calculatedAmount), monthName(r.month),
                "\(r.month)", "\(r.year)", r.status == .draft ? "" : r.status.rawValue,
                r.accountNumber, providerNoteCell(r.provider, r.note)])
        }
        func meterRows(_ utility: Utility, name: String) -> [[String?]] {
            var result: [[String?]] = [["Показания пред. месяца", "Показания текущего месяца", "Потребление за месяц",
                "Тариф за 1 м³ (руб.)", "К оплате", "За месяц", "Числ. индекс", "Год", "Статус", "р/с", "Поставщик"]]
            for r in sorted(utility) {
                result.append([fmt(r.previousReading), fmt(r.currentReading), fmt(r.consumption), fmt(r.tariff),
                    fmt(r.calculatedAmount), monthName(r.month), "\(r.month)", "\(r.year)",
                    r.status == .draft ? "" : r.status.rawValue, r.accountNumber,
                    providerNoteCell(r.provider, r.note)])
            }
            return result
        }
        func fixedRows(_ utility: Utility) -> [[String?]] {
            var result: [[String?]] = []
            var previousAccount: String?
            var previousProvider: String?
            for r in sorted(utility) {
                if r.accountNumber != previousAccount || r.provider != previousProvider {
                    result.append(["р/с \(r.accountNumber)", nil, nil, nil, nil, r.provider])
                    result.append(["Сумма", "За месяц", "Индекс", "Год", "Статус", "Примечание"])
                    previousAccount = r.accountNumber
                    previousProvider = r.provider
                }
                result.append([fmt(r.fixedAmount), monthName(r.month), "\(r.month)", "\(r.year)",
                    r.status == .draft ? "" : r.status.rawValue, r.note])
            }
            return result
        }
        var summary: [[String?]] = [
            ["Год", "Месяц", "Числ. индекс", "Свет · потребление", "Свет · стоимость", "Газ · потребление", "Газ · стоимость",
             "Вода · потребление", "Вода · стоимость", "Квартплата", "ТБО", "Итого", "Итого за год"]
        ]
        let summaries = CalculationEngine.summary(records: database.records)
        let yearly = Dictionary(grouping: summaries, by: \.year).mapValues { $0.reduce(0) { $0 + $1.total }.roundedCurrency }
        for s in summaries {
            summary.append(["\(s.year)", monthName(s.month), "\(s.month)", fmt(s.consumption[.electricity]),
                fmt(s.amount[.electricity]), fmt(s.consumption[.gas]), fmt(s.amount[.gas]),
                fmt(s.consumption[.water]), fmt(s.amount[.water]), fmt(s.amount[.rent]), fmt(s.amount[.trash]),
                fmt(s.total), s.month == 1 ? fmt(yearly[s.year]) : nil])
        }
        return [electric, meterRows(.gas, name: "Газ"), meterRows(.water, name: "Вода"),
                fixedRows(.rent), fixedRows(.trash), summary]
    }

    private static func fmt(_ number: Double?) -> String? {
        guard let number else { return nil }
        return String(format: "%.2f", number)
    }
    private static func monthName(_ month: Int) -> String { (1...12).contains(month) ? RussianMonth.names[month - 1] : "" }
    private static func columnName(_ index: Int) -> String {
        var n = index, result = ""
        while n > 0 { n -= 1; result = String(UnicodeScalar(65 + n % 26)!) + result; n /= 26 }
        return result
    }

    private static func worksheetXML(_ rows: [[String?]]) -> String {
        var xml = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>"#
        for (rowIndex, row) in rows.enumerated() {
            xml += "<row r=\"\(rowIndex + 1)\">"
            for (columnIndex, value) in row.enumerated() {
                guard let value else { continue }
                let ref = "\(columnName(columnIndex + 1))\(rowIndex + 1)"
                let escaped = xmlEscape(value)
                if let number = Double(value), number.isFinite {
                    xml += "<c r=\"\(ref)\"><v>\(number)</v></c>"
                } else {
                    xml += "<c r=\"\(ref)\" t=\"inlineStr\"><is><t xml:space=\"preserve\">\(escaped)</t></is></c>"
                }
            }
            xml += "</row>"
        }
        return xml + "</sheetData></worksheet>"
    }

    private static func xmlEscape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    private static let contentTypes = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
      <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
      <Default Extension="xml" ContentType="application/xml"/>
      <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
      <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
      <Override PartName="/xl/worksheets/sheet2.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
      <Override PartName="/xl/worksheets/sheet3.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
      <Override PartName="/xl/worksheets/sheet4.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
      <Override PartName="/xl/worksheets/sheet5.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
      <Override PartName="/xl/worksheets/sheet6.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
    </Types>
    """
    private static let rootRelationships = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
      <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
    </Relationships>
    """
    private static var workbookXML: String {
        let sheets = zip(sheetNames, 1...6).map { name, id in
            "<sheet name=\"\(xmlEscape(name))\" sheetId=\"\(id)\" r:id=\"rId\(id)\"/>"
        }.joined()
        return #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>\#(sheets)</sheets></workbook>"#
    }
    private static let workbookRelationships = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
      <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
      <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet2.xml"/>
      <Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet3.xml"/>
      <Relationship Id="rId4" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet4.xml"/>
      <Relationship Id="rId5" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet5.xml"/>
      <Relationship Id="rId6" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet6.xml"/>
    </Relationships>
    """

    private static func run(_ executable: String, _ arguments: [String], currentDirectory: URL? = nil) throws {
        guard FileManager.default.isExecutableFile(atPath: executable) else { throw WorkbookError.archiveToolUnavailable }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.currentDirectoryURL = currentDirectory
        let output = Pipe()
        process.standardError = output
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let message = String(data: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw WorkbookError.invalidWorkbook(message.isEmpty ? "Не удалось обработать XLSX" : message)
        }
    }

    private final class WorksheetParser: NSObject, XMLParserDelegate {
        let sharedStrings: [String]
        var sharedStringValues: [String] = []
        var rows: [[Int: CellValue]] = []
        private var currentRow = 0
        private var currentColumn = 0
        private var cellType = ""
        private var value = ""
        private var formula: String?
        private var text = ""
        private var inSharedString = false
        private var sharedText = ""
        private var inValue = false
        private var inFormula = false
        private var inText = false

        init(sharedStrings: [String]) { self.sharedStrings = sharedStrings }
        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName qName: String?, attributes: [String : String] = [:]) {
            switch name {
            case "si": inSharedString = true; sharedText = ""
            case "row":
                if let row = attributes["r"].flatMap(Int.init) { currentRow = row }
            case "c":
                currentColumn = Self.columnIndex(attributes["r"] ?? "")
                cellType = attributes["t"] ?? ""; value = ""; formula = nil
                if rows.count < currentRow { rows += Array(repeating: [:], count: currentRow - rows.count) }
            case "v": inValue = true; text = ""
            case "f": inFormula = true; text = ""
            case "t": inText = true; text = ""
            default: break
            }
        }
        func parser(_ parser: XMLParser, foundCharacters string: String) {
            if inValue || inFormula || inText { text += string }
            if inSharedString && inText { sharedText += string }
        }
        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName qName: String?) {
            switch name {
            case "v":
                value = text; inValue = false
            case "f":
                formula = text; inFormula = false
            case "t":
                if inSharedString { sharedText += "" }
                if cellType == "inlineStr" { value += text }
                inText = false
            case "c":
                if cellType == "s", let index = Int(value), sharedStrings.indices.contains(index) { value = sharedStrings[index] }
                if currentRow > 0, currentColumn > 0, rows.count >= currentRow {
                    rows[currentRow - 1][currentColumn] = CellValue(value: value, formula: formula)
                }
            case "si":
                sharedStringValues.append(sharedText)
                inSharedString = false
            default: break
            }
        }
        private static func columnIndex(_ reference: String) -> Int {
            let letters = reference.prefix { $0.isLetter }
            return letters.reduce(0) { $0 * 26 + Int($1.asciiValue! - 64) }
        }
    }
}
