import SwiftUI
import AppKit
import CommunalCore

struct MainWindow: View {
    @EnvironmentObject private var model: AppModel
    @State private var hoveredSection: AppSection?

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Group {
                switch model.section ?? .records {
                case .records: RecordsScreen()
                case .tariffs: TariffsScreen()
                case .accounts: AccountsScreen()
                case .summary: SummaryScreen()
                case .exchange: ExchangeScreen()
                case .settings: SettingsScreen()
            }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .preferredColorScheme(model.appearance == "Светлая" ? .light : (model.appearance == "Тёмная" ? .dark : nil))
        .alert("Коммунальные расчёты", isPresented: Binding(
            get: { model.message != nil }, set: { if !$0 { model.message = nil } }
        )) {
            Button("Закрыть", role: .cancel) { model.message = nil }
        } message: {
            Text(model.message ?? "")
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                if let iconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
                   let icon = NSImage(contentsOf: iconURL) {
                    Image(nsImage: icon)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 36, height: 36)
                } else {
                    Image(systemName: "house.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 36, height: 36)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text("КОММУНАЛЬНЫЕ")
                    Text("РАСЧЁТЫ")
                }
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.primary)
            }
            .padding(.horizontal, 10)
            .padding(.top, 20)
            .padding(.bottom, 22)

            Divider().padding(.horizontal, 10)

            VStack(spacing: 3) {
                ForEach(AppSection.allCases) { item in
                    let isSelected = model.section == item
                    Button {
                        model.section = item
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: item.symbol)
                                .font(.system(size: 14, weight: isSelected ? .semibold : .regular))
                                .frame(width: 18)
                            Text(item.rawValue)
                                .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(isSelected ? Color.accentColor : Color.primary.opacity(0.72))
                        .padding(.horizontal, 11)
                        .frame(height: 38)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.accentColor.opacity(0.16))
                            } else if hoveredSection == item {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.primary.opacity(0.055))
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.rawValue)
                    .help(item.rawValue)
                    .onHover { isHovered in
                        hoveredSection = isHovered ? item : nil
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 16)

            Spacer(minLength: 16)

            VStack(alignment: .leading, spacing: 5) {
                Label("Данные на этом Mac", systemImage: "externaldrive")
                    .font(.system(size: 10, weight: .medium))
                Text("Локальная база · без облака")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.bottom, 16)
        }
        .frame(width: 220)
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay(alignment: .trailing) {
            Rectangle().fill(Color(nsColor: .separatorColor)).frame(width: 1)
        }
    }
}

private struct RecordsScreen: View {
    @EnvironmentObject private var model: AppModel
    @State private var showingDeleteConfirmation = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Записи")
                        .font(.system(size: 28, weight: .bold))
                    Text("Помесячные показания, начисления и статусы")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button { model.addRecord() } label: {
                    Label("Добавить запись", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.08, green: 0.36, blue: 0.74))
                .keyboardShortcut("n", modifiers: .command)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 18)

            HStack(spacing: 10) {
                Picker("Услуга", selection: $model.utility) {
                    ForEach(Utility.allCases) { utility in Text(utility.title).tag(utility) }
                }
                .pickerStyle(.menu)
                .frame(width: 170)

                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Поиск", text: $model.search)
                        .textFieldStyle(.plain)
                }
                .padding(.horizontal, 10)
                .frame(width: 290, height: 32)
                .background(Color(nsColor: .textBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color(nsColor: .separatorColor)))

                Spacer()
                Text("\(model.filteredRecords.count) записей")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)

            HStack(spacing: 0) {
                Table(model.filteredRecords, selection: $model.selectedRecordIDs) {
                    TableColumn("Период") { row in
                        Text(verbatim: "\(RussianMonth.names[safe: row.month - 1] ?? "") \(String(row.year))")
                    }.width(min: 128)
                    TableColumn("Показания") { row in
                        Text(recordBase(row)).monospacedDigit()
                    }.width(min: 150)
                    TableColumn("Потребление") { row in
                        Text(row.consumption.map { "\(format($0)) \(row.utility.unit)" } ?? "—")
                    }.width(min: 118)
                    TableColumn("Начислено") { row in
                        Text(row.calculatedAmount.map { "\(format($0)) ₽" } ?? "—")
                    }.width(min: 105)
                    TableColumn("Статус") { row in
                        HStack(spacing: 5) {
                            Image(systemName: row.anomaly ? "exclamationmark.triangle.fill" : "circle.fill")
                                .foregroundStyle(row.anomaly ? Color.orange : Color.secondary)
                            Text(row.status.rawValue)
                                .foregroundStyle(statusColor(row.status))
                        }
                    }.width(min: 142)
                    TableColumn("Поставщик / счёт") { row in
                        Text([row.provider, row.accountNumber].filter { !$0.isEmpty }.joined(separator: " · "))
                    }
                }
                .frame(minWidth: 650)
                Rectangle().fill(Color(nsColor: .separatorColor)).frame(width: 1)
                RecordInspector()
                    .frame(width: 300)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack(spacing: 8) {
                Button(role: .destructive) {
                    showingDeleteConfirmation = true
                } label: {
                    Label("Удалить", systemImage: "trash")
                }
                .disabled(model.selectedRecordIDs.isEmpty)
                Spacer()
                Button("Продолжить показание") { continueFromPrevious() }
                    .disabled(model.selected == nil)
                Button("Отметить оплаченным") { model.markSelectedPaid() }
                    .disabled(model.selected == nil)
                    .buttonStyle(.borderedProminent)
                    .tint(Color(red: 0.08, green: 0.36, blue: 0.74))
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 10)
        }
        .onChange(of: model.utility) { _ in model.selectedRecordIDs = [] }
        .onChange(of: model.search) { _ in model.selectedRecordIDs = [] }
        .alert("Удалить выбранные записи?", isPresented: $showingDeleteConfirmation) {
            Button("Удалить", role: .destructive) {
                model.deleteRecords(ids: model.selectedRecordIDs)
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Будет удалено записей: \(model.selectedRecordIDs.count).")
        }
    }

    private func continueFromPrevious() {
        guard let selected = model.selected else { return }
        let nextYear = selected.month == 12 ? selected.year + 1 : selected.year
        let nextMonth = selected.month == 12 ? 1 : selected.month + 1
        let newRecord = model.newRecord(
            utility: selected.utility,
            year: nextYear,
            month: nextMonth,
            previousReading: selected.currentReading
        )
        model.addRecord(newRecord)
    }

    private func statusColor(_ status: ChargeStatus) -> Color {
        switch status {
        case .paid: return .green
        case .unpaid: return .red
        case .draft, .noConsumption: return .secondary
        }
    }
}

private struct RecordInspector: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Карточка записи").font(.headline)
            if let record = model.selected {
                Text(verbatim: "\(record.utility.title) · \(RussianMonth.names[safe: record.month - 1] ?? "") \(String(record.year))")
                    .font(.subheadline).foregroundStyle(.secondary)
                if record.utility == .rent || record.utility == .trash {
                    numberField("Начисление, ₽", value: record.fixedAmount, keyPath: \.fixedAmount, record: record)
                } else {
                    numberField("Предыдущее показание", value: record.previousReading, keyPath: \.previousReading, record: record)
                    numberField("Текущее показание", value: record.currentReading, keyPath: \.currentReading, record: record)
                    if record.utility == .electricity {
                        numberField("Порог, кВт·ч", value: record.threshold, keyPath: \.threshold, record: record)
                        numberField("Тариф низкий", value: record.lowTariff, keyPath: \.lowTariff, record: record)
                        numberField("Тариф высокий", value: record.highTariff, keyPath: \.highTariff, record: record)
                    } else {
                        numberField("Тариф", value: record.tariff, keyPath: \.tariff, record: record)
                    }
                }
                Picker("Статус", selection: statusBinding(record)) {
                    ForEach(ChargeStatus.allCases) { Text($0.rawValue).tag($0) }
                }
                TextField("Поставщик", text: textBinding(record, \.provider))
                TextField("Лицевой счёт", text: textBinding(record, \.accountNumber))
                Text("Примечание").font(.caption).foregroundStyle(.secondary)
                TextEditor(text: textBinding(record, \.note))
                    .font(.body).frame(minHeight: 75).overlay(RoundedRectangle(cornerRadius: 5).stroke(.quaternary))
                HStack {
                    Text("Потребление").foregroundStyle(.secondary)
                    Spacer()
                    Text(record.consumption.map { "\(format($0)) \(record.utility.unit)" } ?? "Черновик")
                }
                HStack {
                    Text("Итого").foregroundStyle(.secondary)
                    Spacer()
                    Text(record.calculatedAmount.map { "\(format($0)) ₽" } ?? "—").bold()
                }
                if record.anomaly {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Проверить исходное значение", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                        Button("Снять предупреждение") {
                            var updated = record
                            updated.anomaly = false
                            model.updateRecord(updated, action: "Снято предупреждение")
                        }
                    }
                }
                Spacer()
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "list.bullet.rectangle").font(.largeTitle).foregroundStyle(.secondary)
                    Text("Запись не выбрана").font(.headline)
                    Text("Выберите строку в таблице или создайте новую запись.")
                        .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
                Spacer()
            }
        }
        .padding(14)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private func numberField(_ title: String, value: Double?, keyPath: WritableKeyPath<UtilityRecord, Double?>, record: UtilityRecord) -> some View {
        HStack {
            Text(title).frame(maxWidth: .infinity, alignment: .leading)
            TextField("—", text: Binding(
                get: { value.map { String($0) } ?? "" },
                set: { text in var updated = record; updated[keyPath: keyPath] = Double(text.replacingOccurrences(of: ",", with: ".")); model.updateRecord(updated) }
            )).textFieldStyle(.roundedBorder).frame(width: 105)
        }
    }
    private func textBinding(_ record: UtilityRecord, _ keyPath: WritableKeyPath<UtilityRecord, String>) -> Binding<String> {
        Binding(get: { model.selected?[keyPath: keyPath] ?? "" },
                set: { text in var updated = record; updated[keyPath: keyPath] = text; model.updateRecord(updated) })
    }
    private func statusBinding(_ record: UtilityRecord) -> Binding<ChargeStatus> {
        Binding(get: { model.selected?.status ?? record.status },
                set: { status in var updated = record; updated.status = status; model.updateRecord(updated) })
    }
}

private struct TariffsScreen: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var state = TariffsScreenState()

    private var tariffs: [TariffPeriod] {
        model.database.tariffs.filter { $0.utility == model.utility }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Тарифы")
                        .font(.system(size: 28, weight: .bold))
                    Text("История ставок по услугам и поставщикам")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    state.editingID = nil
                    state.showingEditor = true
                } label: {
                    Label("Добавить период", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.08, green: 0.36, blue: 0.74))
                Button {
                    state.editingID = state.selectedIDs.first
                    state.showingEditor = true
                } label: {
                    Label("Изменить", systemImage: "pencil")
                }
                .disabled(state.selectedIDs.count != 1)
                Button(role: .destructive) {
                    state.showingDeleteConfirmation = true
                } label: {
                    Label("Удалить", systemImage: "trash")
                }
                .disabled(state.selectedIDs.isEmpty)
            }.padding(.horizontal, 24).padding(.top, 18)

            Picker("Услуга", selection: $model.utility) {
                ForEach(Utility.allCases) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented).padding(.horizontal, 24)

            Table(tariffs, selection: $state.selectedIDs) {
                TableColumn("Действует с") { Text(verbatim: "\(monthTitle($0.startMonth)) \(String($0.startYear))") }
                TableColumn("Действует по") { t in
                    Text(verbatim: t.endYear.map { "\(monthTitle(t.endMonth ?? 12)) \(String($0))" } ?? "по настоящее время")
                }
                TableColumn("Поставщик") { Text($0.provider.isEmpty ? "—" : $0.provider) }
                TableColumn("Ставка / диапазоны") { t in
                        if let rate = t.rate {
                            Text("\(format(rate)) ₽ / \(t.utility.unit)")
                        } else {
                            Text(t.ranges.map {
                                "\($0.lowerBound)–\($0.upperBound.map { String($0) } ?? "∞"): \(format($0.rate)) ₽"
                            }.joined(separator: " · "))
                        }
                }
            }.padding(.horizontal, 24)
            if !CalculationEngine.validateNoTariffOverlap(model.database.tariffs).isEmpty {
                Label("Есть периоды тарифов с пересечением дат", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange).padding()
            }
            Text("Исторические значения загружаются вместе с приложением; расчёт записи хранит применённые ставки отдельно.")
                .font(.caption).foregroundStyle(.secondary).padding()
            Spacer()
        }
        .onChange(of: model.utility) { _ in
            state.selectedIDs = []
            state.editingID = nil
        }
        .sheet(isPresented: $state.showingEditor) {
            if let tariff = state.editingID.flatMap({ id in model.database.tariffs.first { $0.id == id } }) {
                TariffEditor(utility: tariff.utility, existingTariff: tariff)
            } else {
                TariffEditor(utility: model.utility)
            }
        }
        .alert("Удалить выбранные тарифы?", isPresented: $state.showingDeleteConfirmation) {
            Button("Удалить", role: .destructive) {
                model.deleteTariffs(ids: state.selectedIDs)
                state.selectedIDs = []
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Будет удалено тарифов: \(state.selectedIDs.count). Уже созданные записи сохранят применённые ставки.")
        }
    }
}

private struct TariffEditor: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let utility: Utility
    let existingTariff: TariffPeriod?
    @StateObject private var state: TariffEditorState

    init(utility: Utility, existingTariff: TariffPeriod? = nil) {
        self.utility = utility
        self.existingTariff = existingTariff
        _state = StateObject(wrappedValue: TariffEditorState(tariff: existingTariff))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("\(existingTariff == nil ? "Новый период тарифа" : "Редактирование тарифа") — \(utility.title)")
                .font(.title2.bold())
            VStack(alignment: .leading, spacing: 12) {
                editorField("Год начала") {
                    TextField("", value: $state.year, format: .number.grouping(.never))
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 220)
                }
                editorField("Месяц начала") {
                    Picker("", selection: $state.month) {
                        ForEach(1...12, id: \.self) { Text(monthTitle($0)).tag($0) }
                    }.labelsHidden().frame(width: 220)
                }
                Toggle("Ограничить период датой окончания", isOn: $state.hasEndDate)
                    .padding(.vertical, 2)
                if state.hasEndDate {
                    editorField("Год окончания") {
                        TextField("", value: $state.endYear, format: .number.grouping(.never))
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 220)
                    }
                    editorField("Месяц окончания") {
                        Picker("", selection: $state.endMonth) {
                            ForEach(1...12, id: \.self) { Text(monthTitle($0)).tag($0) }
                        }.labelsHidden().frame(width: 220)
                    }
                }
                editorField("Поставщик") {
                    TextField("Необязательно", text: $state.provider)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 220)
                }
                if utility == .electricity {
                    editorField("Порог, кВт·ч") {
                        TextField("", value: $state.threshold, format: .number)
                            .textFieldStyle(.roundedBorder).frame(width: 220)
                    }
                    editorField("Ставка до порога, ₽") {
                        TextField("", value: $state.lowRate, format: .number)
                            .textFieldStyle(.roundedBorder).frame(width: 220)
                    }
                    editorField("Ставка свыше порога, ₽") {
                        TextField("", value: $state.highRate, format: .number)
                            .textFieldStyle(.roundedBorder).frame(width: 220)
                    }
                } else {
                    editorField("Ставка, ₽ / \(utility.unit)") {
                        TextField("", value: $state.rate, format: .number)
                            .textFieldStyle(.roundedBorder).frame(width: 220)
                    }
                }
            }
            HStack(spacing: 10) {
                Spacer()
                Button("Отмена") { dismiss() }
                Button("Сохранить") {
                    let oldRanges = existingTariff?.ranges.sorted { $0.lowerBound < $1.lowerBound } ?? []
                    let ranges = utility == .electricity
                        ? [
                            TariffRange(id: oldRanges.first?.id ?? UUID(), lowerBound: 0,
                                        upperBound: state.threshold, rate: state.lowRate),
                            TariffRange(id: oldRanges.dropFirst().first?.id ?? UUID(), lowerBound: state.threshold,
                                        upperBound: nil, rate: state.highRate)
                        ] : []
                    let item = TariffPeriod(
                        id: existingTariff?.id ?? UUID(),
                        utility: utility,
                        startYear: state.year,
                        startMonth: state.month,
                        endYear: state.hasEndDate ? state.endYear : nil,
                        endMonth: state.hasEndDate ? state.endMonth : nil,
                        provider: state.provider,
                        rate: utility == .electricity ? nil : state.rate,
                        ranges: ranges
                    )
                    if model.saveTariff(item) { dismiss() }
                }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 540)
    }
}

private struct AccountsScreen: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var state = AccountsScreenState()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Поставщики и счета")
                        .font(.system(size: 28, weight: .bold))
                    Text("Лицевые счета и сроки их действия")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    state.editingID = nil
                    state.showingEditor = true
                } label: {
                    Label("Добавить период", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.08, green: 0.36, blue: 0.74))
                Button {
                    state.editingID = state.selectedIDs.first
                    state.showingEditor = true
                } label: {
                    Label("Изменить", systemImage: "pencil")
                }
                .disabled(state.selectedIDs.count != 1)
                Button(role: .destructive) {
                    state.showingDeleteConfirmation = true
                } label: {
                    Label("Удалить", systemImage: "trash")
                }
                .disabled(state.selectedIDs.isEmpty)
            }.padding(.horizontal, 24).padding(.top, 18)

            Table(model.database.accounts, selection: $state.selectedIDs) {
                TableColumn("Услуга") { Text($0.utility.title) }
                TableColumn("Поставщик") { Text($0.provider) }
                TableColumn("Лицевой счёт") { Text($0.accountNumber).monospacedDigit() }
                TableColumn("Начало") { Text(verbatim: "\(monthTitle($0.startMonth)) \(String($0.startYear))") }
                TableColumn("Окончание") { item in
                    Text(verbatim: item.endYear.map { "\(monthTitle(item.endMonth ?? 12)) \(String($0))" } ?? "Действует")
                }
            }.padding(.horizontal, 24)
            Text("Периоды сохраняются локально. При импорте сведения из строк книги остаются привязаны к записи.")
                .font(.caption).foregroundStyle(.secondary).padding(.horizontal)
            Spacer()
        }
        .sheet(isPresented: $state.showingEditor) {
            if let account = state.editingID.flatMap({ id in model.database.accounts.first { $0.id == id } }) {
                AccountEditor(existingAccount: account)
            } else {
                AccountEditor()
            }
        }
        .alert("Удалить выбранные счета?", isPresented: $state.showingDeleteConfirmation) {
            Button("Удалить", role: .destructive) {
                model.deleteAccounts(ids: state.selectedIDs)
                state.selectedIDs = []
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Будет удалено периодов: \(state.selectedIDs.count). Уже созданные записи сохранят поставщика и счёт.")
        }
    }
}

private struct AccountEditor: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let existingAccount: ProviderAccount?
    @StateObject private var state: AccountEditorState

    init(existingAccount: ProviderAccount? = nil) {
        self.existingAccount = existingAccount
        _state = StateObject(wrappedValue: AccountEditorState(account: existingAccount))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(existingAccount == nil ? "Новый поставщик / счёт" : "Редактирование поставщика / счёта")
                .font(.title2.bold())
            VStack(alignment: .leading, spacing: 12) {
                editorField("Услуга") {
                    Picker("", selection: $state.utility) {
                        ForEach(Utility.allCases) { Text($0.title).tag($0) }
                    }.labelsHidden().frame(width: 220)
                }
                editorField("Поставщик") {
                    TextField("", text: $state.provider).textFieldStyle(.roundedBorder).frame(width: 220)
                }
                editorField("Лицевой счёт") {
                    TextField("", text: $state.accountNumber).textFieldStyle(.roundedBorder).frame(width: 220)
                }
                editorField("Год начала") {
                    TextField("", value: $state.year, format: .number.grouping(.never))
                        .textFieldStyle(.roundedBorder).frame(width: 220)
                }
                editorField("Месяц начала") {
                    Picker("", selection: $state.month) {
                        ForEach(1...12, id: \.self) { Text(monthTitle($0)).tag($0) }
                    }.labelsHidden().frame(width: 220)
                }
                Toggle("Ограничить период датой окончания", isOn: $state.hasEndDate)
                if state.hasEndDate {
                    editorField("Год окончания") {
                        TextField("", value: $state.endYear, format: .number.grouping(.never))
                            .textFieldStyle(.roundedBorder).frame(width: 220)
                    }
                    editorField("Месяц окончания") {
                        Picker("", selection: $state.endMonth) {
                            ForEach(1...12, id: \.self) { Text(monthTitle($0)).tag($0) }
                        }.labelsHidden().frame(width: 220)
                    }
                }
            }
            HStack(spacing: 10) {
                Spacer()
                Button("Отмена") { dismiss() }
                Button("Сохранить") {
                    let item = ProviderAccount(
                        id: existingAccount?.id ?? UUID(),
                        utility: state.utility,
                        provider: state.provider,
                        accountNumber: state.accountNumber,
                        startYear: state.year,
                        startMonth: state.month,
                        endYear: state.hasEndDate ? state.endYear : nil,
                        endMonth: state.hasEndDate ? state.endMonth : nil
                    )
                    if model.saveAccount(item) { dismiss() }
                }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 540)
    }
}

private struct SummaryScreen: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var state = SummaryScreenState()
    private var filteredRecords: [UtilityRecord] {
        model.database.records.filter {
            (state.statusFilter == "Все статусы" || $0.status.rawValue == state.statusFilter) &&
            (state.monthFilter == "Все месяцы" || RussianMonth.names[safe: $0.month - 1] == state.monthFilter)
        }
    }
    private var allSummaries: [MonthlySummary] {
        CalculationEngine.summary(records: filteredRecords)
    }
    private var summaries: [MonthlySummary] {
        allSummaries.filter { state.yearFilter == "Все годы" || String($0.year) == state.yearFilter }
            .reversed()
    }
    private var years: [String] { ["Все годы"] + Array(Set(model.database.records.map { String($0.year) })).sorted(by: >) }
    private var yearlyTotals: [Int: Double] {
        Dictionary(grouping: allSummaries, by: \.year)
            .mapValues { $0.reduce(0) { $0 + $1.total }.roundedCurrency }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Сводная")
                        .font(.system(size: 28, weight: .bold))
                    Text("Начисления по месяцам и данным исходной книги")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button { model.exportWorkbook() } label: {
                    Label("Экспорт в Excel", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.08, green: 0.36, blue: 0.74))
            }.padding(.horizontal, 24).padding(.vertical, 18)

            HStack(spacing: 8) {
                Picker("Год", selection: $state.yearFilter) { ForEach(years, id: \.self) { Text($0).tag($0) } }.frame(width: 150)
                Picker("Месяц", selection: $state.monthFilter) {
                    Text("Все месяцы").tag("Все месяцы")
                    ForEach(RussianMonth.names, id: \.self) { Text($0).tag($0) }
                }.frame(width: 170)
                Picker("Статус", selection: $state.statusFilter) {
                    Text("Все статусы").tag("Все статусы")
                    ForEach(ChargeStatus.allCases) { Text($0.rawValue).tag($0.rawValue) }
                }.frame(width: 190)
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("За год")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("\(format(summaries.reduce(0) { $0 + $1.total })) ₽")
                        .font(.system(size: 22, weight: .bold))
                }
            }.padding(.horizontal, 24).padding(.bottom, 12)

            Table(summaries) {
                TableColumn("Период") { row in
                    Text(verbatim: "\(RussianMonth.names[safe: row.month - 1] ?? "") \(String(row.year))")
                }
                TableColumn("Свет · кВт·ч / ₽") {
                    Text("\(format($0.consumption[.electricity] ?? 0)) / \(money($0.amount[.electricity]))")
                }
                TableColumn("Газ · м³ / ₽") {
                    Text("\(format($0.consumption[.gas] ?? 0)) / \(money($0.amount[.gas]))")
                }
                TableColumn("Вода · м³ / ₽") {
                    Text("\(format($0.consumption[.water] ?? 0)) / \(money($0.amount[.water]))")
                }
                TableColumn("Квартплата, ₽") { Text(money($0.amount[.rent])) }
                TableColumn("ТБО, ₽") { Text(money($0.amount[.trash])) }
                TableColumn("Итого, ₽") { Text("\(format($0.total)) ₽").bold() }
                TableColumn("За год, ₽") { row in
                    Text(row.month == 1 ? money(yearlyTotals[row.year]) : "—")
                }
            }.padding(.horizontal, 24)

            let total = summaries.reduce(0) { $0 + $1.total }.roundedCurrency
            HStack {
                Text("Итого за выбранный период")
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(format(total)) ₽")
                    .font(.headline)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
    }
}

private struct ExchangeScreen: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Импорт / Экспорт")
                        .font(.system(size: 28, weight: .bold))
                    Text("Работа с Excel-книгами и резервными копиями")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }

                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 14) {
                        Label("Импорт данных", systemImage: "square.and.arrow.down")
                            .font(.headline)
                        Text("Поддерживается книга .xlsx с листами: Свет, Газ, Вода, Квартира, Мусор и Сводная.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("Повторяющиеся месяцы можно заменить, пропустить или объединить. Исходные ячейки сохраняются для сверки.")
                            .font(.caption)
                        Spacer(minLength: 8)
                        Button { model.importWorkbook() } label: {
                            Label("Выбрать файл Excel", systemImage: "doc.badge.plus")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color(red: 0.08, green: 0.36, blue: 0.74))
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, minHeight: 210, alignment: .topLeading)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(nsColor: .separatorColor)))

                    VStack(alignment: .leading, spacing: 14) {
                        Label("Экспорт в Excel", systemImage: "square.and.arrow.up")
                            .font(.headline)
                        Text("Экспортирует записи и сводку в совместимую шестилистную книгу.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 8)
                        Button { model.exportWorkbook() } label: {
                            Label("Сохранить книгу", systemImage: "tray.and.arrow.up")
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, minHeight: 210, alignment: .topLeading)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(nsColor: .separatorColor)))
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Последняя операция")
                        .font(.headline)
                    Text(model.message ?? "Операций пока не выполнялось")
                        .font(.caption)
                        .foregroundStyle(model.message == nil ? .secondary : .primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(16)
                .background(Color(nsColor: .controlBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .padding(24)
        }
    }
}

private struct SettingsScreen: View {
    @EnvironmentObject private var model: AppModel
    @State private var showingClearConfirmation = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Настройки")
                        .font(.system(size: 28, weight: .bold))
                    Text("Внешний вид, резервная копия и журнал изменений")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }

                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Внешний вид", systemImage: "paintbrush")
                            .font(.headline)
                        Picker("Оформление", selection: $model.appearance) {
                            Text("Системная").tag("Системная")
                            Text("Светлая").tag("Светлая")
                            Text("Тёмная").tag("Тёмная")
                        }
                        .pickerStyle(.segmented)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(nsColor: .separatorColor)))

                    VStack(alignment: .leading, spacing: 10) {
                        Label("Локальная база", systemImage: "externaldrive")
                            .font(.headline)
                        Text("Данные хранятся только на этом Mac (SQLite).")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        HStack {
                            Button { model.backup() } label: { Label("Резервная копия", systemImage: "archivebox") }
                            Button { model.restore() } label: { Label("Восстановить", systemImage: "arrow.counterclockwise") }
                        }
                        Button(role: .destructive) {
                            showingClearConfirmation = true
                        } label: {
                            Label("Очистить базу", systemImage: "trash")
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(nsColor: .separatorColor)))
                }

                VStack(alignment: .leading, spacing: 10) {
                    Label("Журнал изменений", systemImage: "clock.arrow.circlepath")
                        .font(.headline)
                if model.database.journal.isEmpty {
                    Text("Записей пока нет").foregroundStyle(.secondary).padding(6)
                } else {
                    VStack(spacing: 0) {
                        HStack(spacing: 8) {
                            Text("Дата").frame(width: 78, alignment: .leading)
                            Text("Время").frame(width: 54, alignment: .leading)
                            Text("Действие").frame(width: 170, alignment: .leading)
                            Text("Наименование").frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                        List(model.database.journal.sorted { $0.timestamp > $1.timestamp }) { entry in
                            HStack(spacing: 8) {
                                Text(entry.timestamp.formatted(date: .numeric, time: .omitted))
                                    .frame(width: 78, alignment: .leading)
                                Text(entry.timestamp.formatted(date: .omitted, time: .shortened))
                                    .frame(width: 54, alignment: .leading)
                                Text(entry.action)
                                    .frame(width: 170, alignment: .leading)
                                Text(entry.details)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .font(.system(size: 10))
                            .help("\(entry.action) — \(entry.details)")
                        }
                        .listStyle(.plain)
                    }.frame(minHeight: 220)
                }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(nsColor: .controlBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(nsColor: .separatorColor)))
            }
            .padding(24)
            .alert("Полностью очистить базу?", isPresented: $showingClearConfirmation) {
                Button("Очистить всё", role: .destructive) {
                    model.clearDatabase()
                }
                Button("Отмена", role: .cancel) {}
            } message: {
                Text("Будут удалены все записи, тарифы, счета поставщиков и журнал изменений. Для восстановления понадобится резервная копия.")
            }
        }
    }
}

private func format(_ value: Double) -> String { String(format: "%.2f", value) }
private func money(_ value: Double?) -> String { value.map { "\(format($0)) ₽" } ?? "—" }
private func monthTitle(_ number: Int) -> String { RussianMonth.names[safe: number - 1] ?? "\(number)" }
private func selectableTableCell<Content: View>(
    _ id: UUID,
    selectedIDs: Binding<Set<UUID>>,
    @ViewBuilder content: () -> Content
) -> some View {
    Button {
        selectedIDs.wrappedValue = [id]
    } label: {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
}
private func recordBase(_ row: UtilityRecord) -> String {
    if row.utility == .rent || row.utility == .trash { return row.fixedAmount.map { "\(format($0)) ₽" } ?? "—" }
    return "\(row.previousReading.map(format) ?? "—") → \(row.currentReading.map(format) ?? "—")"
}

private func editorField<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
    HStack(alignment: .center, spacing: 12) {
        Text(title)
            .frame(width: 230, alignment: .trailing)
            .foregroundStyle(.secondary)
        content()
        Spacer(minLength: 0)
    }
}
private extension Array {
    subscript(safe index: Index) -> Element? { indices.contains(index) ? self[index] : nil }
}

private final class TariffsScreenState: ObservableObject {
    @Published var showingEditor = false
    @Published var showingDeleteConfirmation = false
    @Published var selectedIDs: Set<UUID> = []
    @Published var editingID: UUID?
}

private final class TariffEditorState: ObservableObject {
    @Published var year: Int
    @Published var month: Int
    @Published var hasEndDate: Bool
    @Published var endYear: Int
    @Published var endMonth: Int
    @Published var provider: String
    @Published var rate: Double
    @Published var threshold: Double
    @Published var lowRate: Double
    @Published var highRate: Double

    init(tariff: TariffPeriod?) {
        let currentDate = Date()
        let ranges = tariff?.ranges.sorted { $0.lowerBound < $1.lowerBound } ?? []
        year = tariff?.startYear ?? Calendar.current.component(.year, from: currentDate)
        month = tariff?.startMonth ?? Calendar.current.component(.month, from: currentDate)
        hasEndDate = tariff?.endYear != nil
        endYear = tariff?.endYear ?? Calendar.current.component(.year, from: currentDate)
        endMonth = tariff?.endMonth ?? Calendar.current.component(.month, from: currentDate)
        provider = tariff?.provider ?? ""
        rate = tariff?.rate ?? 0
        threshold = ranges.first?.upperBound ?? ranges.dropFirst().first?.lowerBound ?? 150
        lowRate = ranges.first?.rate ?? 0
        highRate = ranges.dropFirst().first?.rate ?? ranges.first?.rate ?? 0
    }
}

private final class SummaryScreenState: ObservableObject {
    @Published var yearFilter = "Все годы"
    @Published var monthFilter = "Все месяцы"
    @Published var statusFilter = "Все статусы"
}

private final class AccountsScreenState: ObservableObject {
    @Published var showingEditor = false
    @Published var showingDeleteConfirmation = false
    @Published var selectedIDs: Set<UUID> = []
    @Published var editingID: UUID?
}

private final class AccountEditorState: ObservableObject {
    @Published var utility: Utility
    @Published var provider: String
    @Published var accountNumber: String
    @Published var year: Int
    @Published var month: Int
    @Published var hasEndDate: Bool
    @Published var endYear: Int
    @Published var endMonth: Int

    init(account: ProviderAccount?) {
        let currentDate = Date()
        utility = account?.utility ?? .electricity
        provider = account?.provider ?? ""
        accountNumber = account?.accountNumber ?? ""
        year = account?.startYear ?? Calendar.current.component(.year, from: currentDate)
        month = account?.startMonth ?? Calendar.current.component(.month, from: currentDate)
        hasEndDate = account?.endYear != nil
        endYear = account?.endYear ?? Calendar.current.component(.year, from: currentDate)
        endMonth = account?.endMonth ?? Calendar.current.component(.month, from: currentDate)
    }
}
