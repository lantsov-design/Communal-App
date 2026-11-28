# Project Plan

**Status**: Approved
**Created**: 2026-11-26
**Mode**: NEW

---

## 1. Project Overview

**Goal**: Создать нативное русскоязычное macOS-приложение «Коммунальные расчёты» для одного локального пользователя. Оно заменит расчётную книгу, сохраняя помесячные начисления, исторические справочники, workbook-калиброванную математику, шестилистный обмен XLSX, сводки, резервное копирование и журнал изменений. Каждый доменный модуль должен быть независимо тестируемым.

**App Type**: Native macOS app (frontend-only, local)

**API Login**: No

**Mode**: NEW

**Deployment Plan**: No deployment plan found

---

## 2. Коммунальные расчёты — macOS — frontend

| Component | Technology |
|-----------|-----------|
| **Language** | Swift |
| **Runtime** | Swift |
| **Framework** | SwiftUI (AppKit where needed) |
| **Package Manager** | Swift Package Manager |
| **Test Runner** | XCTest |
| **Mocking Library** | XCTest doubles / protocol-based fakes |
| **Test Command** | `swift test` (unit and package-level tests; UI tests run with Xcode) |
| **Orchestration** | — (native local application; no containers) |

> One local macOS frontend service only. There is no HTTP API, hosted backend, sign-in flow, or cloud dependency. Target macOS 12 Monterey and later; build universal Apple Silicon + Intel binaries. Use SwiftUI/MVVM with Domain, Data, Presentation, and Services boundaries; Core Data for local persistence and versioned migrations; AppKit only where table/column behavior requires it. Package XLSX reading with CoreXLSX (or a compatible reader) and writing with libxlsxwriter (or a compatible writer), validating licenses and macOS compatibility before adoption.

---

## 3. Services Required

| Azure Service | Role in App | Environment Variable | Default Value (Local) | Classification |
|---------------|------------|---------------------|----------------------|----------------|
| None | No Azure services; the app runs locally and stores records in its local Core Data store | — | — | N/A |

> Local persistence is required, but no Azure-managed datastore or other Azure service is part of this project.

---

## 4. Prerequisites

### Run

| Tool | Service(s) | Installed | Version |
|------|------------|-----------|---------|
| Swift toolchain | communal-calculations-macos | ✅ | Swift 6.4.2 (arm64 macOS toolchain detected) |
| Swift Package Manager | communal-calculations-macos | ✅ | Swift Package Manager 6.4.2 |
| Xcode + macOS SDK | communal-calculations-macos | ❓ | `xcode-select` points to Command Line Tools; `xcodebuild` cannot run and Xcode was not confirmed at `/Applications/Xcode.app` |

### Debug

| Tool | Service(s) | Installed | Version |
|------|------------|-----------|---------|
| Xcode / LLDB native app debugging and UI-test runner | communal-calculations-macos | ❓ | Full Xcode installation and its macOS SDK/UI-test tooling were not confirmed |

> Recheck the ❓ prerequisites before building, signing, notarizing, or running UI tests. Swift and Swift Package Manager were positively detected; the current developer directory is `/Library/Developer/CommandLineTools`.

---

## 5. Design System & UI

**Component Library**: SwiftUI native macOS controls, following Apple Human Interface Guidelines; AppKit table/column integration only where needed

**Style Direction**: Native, information-dense utility for careful monthly data entry: a persistent macOS sidebar, searchable sortable tables, compact inspectors, restrained system surfaces, clear selection and anomaly states, and confirmations for destructive changes. Prefer standard SwiftUI controls and familiar macOS spacing over web-style cards.

**Typography**: SF Pro / macOS system font

### Color Palette

| Token | Hex | Usage |
|-------|-----|-------|
| `primary` | `#0A84FF` | macOS system-blue primary actions, selected sidebar item and focused controls |
| `accent` | `#30B0C7` | Secondary emphasis for usage and tariff-period indicators |
| `surface` | `#F5F5F7` | Light appearance window and table background; use semantic system colors in the native app |
| `text` | `#1D1D1F` | Primary record values, labels and totals |
| `muted` | `#6E6E73` | Secondary descriptions, timestamps and contextual notes |
| `border` | `#D2D2D7` | Subtle table separators, field outlines and panel boundaries |

### Pages

| Page | Route | Purpose | Layout |
|------|-------|---------|--------|
| Записи | `/records` | Browse and edit monthly meter readings and fixed charges by utility, year and status; continue prior readings and mark charges paid | `header + sidebar + tabs + table + split(form+actions)` |
| Тарифы | `/tariffs` | Edit effective-dated provider tariffs and arbitrary progressive electricity ranges; preview calculations and detect overlapping periods | `header + sidebar + table + split(form+main)` |
| Поставщики и счета | `/accounts` | Review provider and account-number history by utility, including effective dates and archived periods | `header + sidebar + table + split(form+main)` |
| Сводная | `/summary` | Filter month/year and utility statuses; inspect per-service consumption, costs and annual/monthly totals; export the selection | `header + sidebar + actions + table + footer` |
| Импорт / Экспорт | `/import-export` | Guide six-sheet XLSX mapping, validation, duplicate resolution, import report and scoped export | `header + sidebar + tabs + split(form+main) + actions` |
| Настройки, копия и журнал | `/settings` | Choose appearance and calculation defaults; create/restore local backups; inspect the change journal and confirmation/error states | `header + sidebar + tabs + split(form+table)` |

### Sample Content

Демонстрационные записи с фактическими показаниями и начислениями не включаются в план или исходный код.

Тарифы — периоды действия:
| Услуга / период | Диапазон | Ставка | Примечание |
|-----------------|----------|--------|------------|
| Свет · 2025-06—2025-09 | [0, 100), [100, ∞) | 1,88 ₽ / 4,33 ₽ | Порог 100 кВт·ч |
| Свет · 2026-10—2027-12 | [0, 150), [150, ∞) | 2,86 ₽ / 6,55 ₽ | Новый исторический период |
| Газ · 2026-10 и далее | Единый тариф | 7,39 ₽/м³ | Привязан к поставщику |

Поставщики и лицевые счета не включаются в исходный код или демонстрационные данные. Пользователь добавляет их в приложении.

Сводная отображает только данные, введённые пользователем; реальные итоги и показания в репозитории не хранятся.

Импорт / Экспорт — исходная книга и отчёт:
| Лист / этап | Сопоставление или результат | Проверка |
|-------------|-----------------------------|----------|
| Свет | Показания, диапазонные тарифы, статус, счёт и примечание | Неоднозначные формулы и пороги попадают в предупреждения |
| Газ | Показания, единый тариф, начисление, статус и лицевой счёт | Повторный импорт предлагает пропустить / заменить / объединить |
| Сводная | Год, месяц, потребление, стоимость и итоги | Экспорт сохраняет исходные шесть листов и русские заголовки |

Настройки, копия и журнал:
| Поле / событие | Значение |
|----------------|----------|
| Интерфейс | Русский; тема системы по умолчанию |
| Резервная копия | Локальный файл базы / JSON; восстановление только после подтверждения |
| История тарифа | Свет · 2026-10 · 150 кВт·ч · 2,86 / 6,55 ₽ |

> Workbook acceptance is authoritative where a source value and a recomputed example differ. Preserve imported raw values and formulas for reconciliation; specifically investigate the 2023-10—2025-05 electricity header/formula threshold discrepancy before treating either the heading or a cached amount as canonical. Report formula/value discrepancies instead of silently rewriting source facts.

> User decision: for future tariff defaults, follow the written specification's 1.91 / 4.40 ₽ electricity tariff starting 2025-10. Imported October–December 2025 records retain their actual workbook rates (1.88 / 4.33 ₽) and amounts.

---

## 6. Project Structure

```text
КоммунальныеРасчёты/
├── .azure/
│   └── project-plan.md
├── Package.swift
├── Sources/
│   ├── CommunalCalculationsApp/
│   │   ├── App/
│   │   └── Presentation/
│   │       ├── Navigation/
│   │       ├── Records/
│   │       ├── Tariffs/
│   │       ├── Accounts/
│   │       ├── Summary/
│   │       ├── ImportExport/
│   │       └── Settings/
│   ├── Domain/
│   │   ├── Models/
│   │   ├── Calculation/
│   │   └── Validation/
│   ├── Data/
│   │   ├── Persistence/
│   │   └── Migrations/
│   └── Services/
│       ├── WorkbookImport/
│       ├── WorkbookExport/
│       ├── BackupRestore/
│       └── ChangeJournal/
└── Tests/
    ├── DomainTests/
    ├── WorkbookImportExportTests/
    └── UIAutomationTests/
```

---

## 7. Route Definitions

This is a native single-user desktop app; the paths below are conceptual in-app navigation destinations, not HTTP endpoints. No API or health endpoint is planned.

| # | Method | Path | Description | Request Body | Response Body | Status Codes |
|---|--------|------|-------------|-------------|--------------|--------------|
| 1 | VIEW | `/records` | Records table and selected-record inspector | Selected utility, period and filters | Monthly meter/fixed-charge records | N/A — native view |
| 2 | VIEW | `/tariffs` | Effective-dated tariff editor and calculation preview | Utility, provider and tariff ranges | Tariff history and validation messages | N/A — native view |
| 3 | VIEW | `/accounts` | Provider and account history | Utility and effective-period selection | Provider/account periods | N/A — native view |
| 4 | VIEW | `/summary` | Filterable monthly and yearly roll-up | Year/month range and status filters | Per-service totals and grand totals | N/A — native view |
| 5 | VIEW | `/import-export` | XLSX import wizard and export options | Workbook selection, mapping and conflict choice | Validation/import report or exported workbook | N/A — native view |
| 6 | VIEW | `/settings` | Appearance, backups, restore and journal | Setting changes or confirmed backup action | Updated local settings, backup result and journal entries | N/A — native view |

---

## 8. Next Steps

1. Scaffold the native SwiftUI application from this approved plan; preserve local-only persistence and do not introduce a web frontend or cloud backend.
2. Validate historical calculations and the six-sheet XLSX round trip against the supplied workbook, retaining source facts and producing discrepancy reports.
3. Run unit, import/export and UI-automation tests on macOS 12+; verify universal Apple Silicon + Intel builds, code signing, notarization and user documentation.
