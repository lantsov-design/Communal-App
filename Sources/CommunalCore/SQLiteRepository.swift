import Foundation
import CSQLite

public protocol StateRepository {
    func load() throws -> AppDatabase
    func save(_ database: AppDatabase) throws
}

public enum RepositoryError: LocalizedError {
    case openDatabase(String)
    case sqlite(String)
    case corruptBackup

    public var errorDescription: String? {
        switch self {
        case .openDatabase(let detail): return "Не удалось открыть локальную базу данных: \(detail)"
        case .sqlite(let detail): return "Ошибка локальной базы данных: \(detail)"
        case .corruptBackup: return "Резервная копия повреждена или имеет неподдерживаемый формат"
        }
    }
}

public final class SQLiteRepository: StateRepository {
    private var connection: OpaquePointer?
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private let lock = NSLock()

    public init(url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        guard sqlite3_open(url.path, &connection) == SQLITE_OK, let connection else {
            throw RepositoryError.openDatabase("Не удалось открыть локальную базу данных")
        }
        sqlite3_busy_timeout(connection, 3000)
        try execute("PRAGMA journal_mode=WAL")
        try migrate()
    }

    deinit { sqlite3_close(connection) }

    private func migrate() throws {
        let version = try scalarInt("PRAGMA user_version")
        if version < 1 {
            try execute("CREATE TABLE IF NOT EXISTS app_state (id INTEGER PRIMARY KEY CHECK(id = 1), payload BLOB NOT NULL)")
            try execute("PRAGMA user_version = 1")
        }
    }

    public func load() throws -> AppDatabase {
        lock.lock(); defer { lock.unlock() }
        guard let connection else { throw RepositoryError.sqlite("Нет соединения с базой") }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(connection, "SELECT payload FROM app_state WHERE id=1", -1, &statement, nil) == SQLITE_OK else {
            throw lastError()
        }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else { return AppDatabase() }
        guard let bytes = sqlite3_column_blob(statement, 0) else { throw RepositoryError.corruptBackup }
        let count = Int(sqlite3_column_bytes(statement, 0))
        return try decoder.decode(AppDatabase.self, from: Data(bytes: bytes, count: count))
    }

    public func save(_ database: AppDatabase) throws {
        let payload = try encoder.encode(database)
        lock.lock(); defer { lock.unlock() }
        guard let connection else { throw RepositoryError.sqlite("Нет соединения с базой") }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(connection, "INSERT INTO app_state(id,payload) VALUES(1,?) ON CONFLICT(id) DO UPDATE SET payload=excluded.payload", -1, &statement, nil) == SQLITE_OK else {
            throw lastError()
        }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        let result = payload.withUnsafeBytes { bytes in
            sqlite3_bind_blob(statement, 1, bytes.baseAddress, Int32(payload.count), transient)
        }
        guard result == SQLITE_OK, sqlite3_step(statement) == SQLITE_DONE else { throw lastError() }
    }

    public func exportBackup(to url: URL, database: AppDatabase) throws {
        let data = try JSONEncoder.withReadableFormatting.encode(database)
        try data.write(to: url, options: .atomic)
    }

    public func restoreBackup(from url: URL) throws -> AppDatabase {
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded: AppDatabase
        do {
            decoded = try decoder.decode(AppDatabase.self, from: data)
        } catch {
            throw RepositoryError.corruptBackup
        }
        try save(decoded)
        return decoded
    }

    private func execute(_ sql: String) throws {
        guard let connection else { throw RepositoryError.sqlite("Нет соединения с базой") }
        var message: UnsafeMutablePointer<CChar>?
        guard sqlite3_exec(connection, sql, nil, nil, &message) == SQLITE_OK else {
            let text = message.map { String(cString: $0) } ?? "Ошибка SQLite"
            sqlite3_free(message)
            throw RepositoryError.sqlite(text)
        }
    }

    private func scalarInt(_ sql: String) throws -> Int {
        guard let connection else { throw RepositoryError.sqlite("Нет соединения с базой") }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(connection, sql, -1, &statement, nil) == SQLITE_OK else { throw lastError() }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else { return 0 }
        return Int(sqlite3_column_int(statement, 0))
    }

    private func lastError() -> RepositoryError {
        RepositoryError.sqlite(connection.map { String(cString: sqlite3_errmsg($0)) } ?? "Ошибка SQLite")
    }
}

private extension JSONEncoder {
    static var withReadableFormatting: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}
