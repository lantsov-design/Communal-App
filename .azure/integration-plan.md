# Integration hand-off

- **Application type:** native SwiftUI macOS app; local-only single-user product. No web frontend, HTTP backend, sign-in, cloud, or API health endpoint.
- **Build/run:** `swift run CommunalCalculationsApp` from workspace root; package target `CommunalCalculationsApp`; deployment target macOS 12.
- **Frontend:** `Sources/CommunalCalculationsApp/`; SwiftUI navigation/screens in `MainWindow.swift`; state/actions in `AppModel.swift`; build command `swift build --target CommunalCalculationsApp`.
- **API routes:** none. Plan's `/records`, `/tariffs`, `/accounts`, `/summary`, `/import-export`, `/settings` are in-app screens only.
- **Data:** local SQLite at `~/Library/Application Support/CommunalCalculations/communal.sqlite`; `app_state` table contains versioned Codable state; schema version 1; version setup in `Sources/CommunalCore/SQLiteRepository.swift`. JSON backup/restore is user initiated. No external connection variables.
- **Workbook seam:** `Sources/CommunalCore/WorkbookService.swift`; six-sheet XLSX import/export, raw source cell/formula retention, duplicate policies and warning report. No external services.
- **Shared domain types:** `Sources/CommunalCore/Domain.swift`, imported as Swift package module `CommunalCore`.
- **Services:** `CalculationEngine`, `SQLiteRepository`, `WorkbookService`; all essential/local. No enhancement or Azure services.
- **Migrations/seeds:** no SQL/PostgreSQL migration work applies. SQLite schema bootstrap is local. Reference tariff/account history is loaded from the approved specification; user records are not seeded.
- **Validation:** `swift run CommunalCoreChecks` exercises the provided workbook, XLSX round trip and SQLite in this workspace. Full XCTest/UI validation requires full Xcode.

The usual backend integration hand-off is not applicable: the approved plan explicitly has no backend, and the frontend is a native macOS app rather than `services/web`.
