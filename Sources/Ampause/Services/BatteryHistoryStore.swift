import Foundation
import SQLite3

/// One connection on a serial executor. Times use Unix seconds. All measurements use integer units.
actor BatteryHistoryStore {
    // Legacy log entries must not extend All Time or contribute to a chart.
    private static let sources = ChargeRecord.Source.allCases.map { String($0.rawValue) }.joined(separator: ",")
    private let file: URL?
    private var connection: HistoryConnection?

    init(file: URL? = nil) { self.file = file }

    static func local() -> BatteryHistoryStore {
        BatteryHistoryStore(file: URL.applicationSupportDirectory.appending(path: "Ampause/BatteryHistory.sqlite"))
    }

    private func open() throws -> HistoryConnection {
        if let connection { return connection }
        let db = try HistoryConnection(file: file)
        try db.run("PRAGMA journal_mode=WAL")
        try db.run("PRAGMA synchronous=NORMAL")
        try db.transaction {
            // Earlier databases used whole seconds as the primary key. Keep Unix
            // seconds, but order coincident events by SQLite's insertion rowid.
            var legacy = false
            var hasSystemPower = false
            try db.run("SELECT cid FROM pragma_table_info('charge') WHERE name = 'time' AND pk = 1") { _ in
                legacy = true
            }
            if legacy {
                try db.run("SELECT cid FROM pragma_table_info('charge') WHERE name = 'systemMW'") { _ in
                    hasSystemPower = true
                }
                try db.run("ALTER TABLE charge RENAME TO old_charge")
            }
            try db.run(
                """
                CREATE TABLE IF NOT EXISTS charge(
                    time REAL NOT NULL, level INTEGER NOT NULL, source INTEGER NOT NULL,
                    power INTEGER, ceiling INTEGER, interrupted INTEGER NOT NULL, systemMW INTEGER)
                """)
            if legacy {
                let system = hasSystemPower ? "systemMW" : "NULL"
                try db.run(
                    """
                    INSERT INTO charge(time,level,source,power,ceiling,interrupted,systemMW)
                    SELECT time,level,source,power,ceiling,interrupted,\(system) FROM old_charge ORDER BY time
                    """)
                try db.run("DROP TABLE old_charge")
            }
            try db.run("CREATE INDEX IF NOT EXISTS charge_time ON charge(time)")
        }
        try db.run(
            """
            CREATE TABLE IF NOT EXISTS health(
                time INTEGER PRIMARY KEY, capacity INTEGER, cycles INTEGER, condition INTEGER)
            """)
        connection = db
        return db
    }

    func lastHealthDate() throws -> Date? {
        var date: Date?
        try open().run("SELECT MAX(time) FROM health") { date = $0.date }
        return date
    }

    func save(_ point: ChargeRecord) throws {
        try open().run(
            "INSERT INTO charge(time,level,source,power,ceiling,interrupted,systemMW) VALUES(?,?,?,?,?,?,?)",
            [
                point.level, point.source.rawValue, point.milliwatts, point.limit, point.startsSegment ? 1 : 0,
                point.systemMW,
            ],
            timestamp: point.time)
    }

    func save(_ value: HealthRecord, calendar: Calendar = .current) throws {
        let report = value.report
        guard let day = calendar.dateInterval(of: .day, for: value.time) else { return }
        // Keep the first report of the local day. A later report may fill in
        // missing fields, even after the app has restarted.
        try open().run(
            """
            INSERT INTO health(time,capacity,cycles,condition)
            VALUES(COALESCE((SELECT MIN(time) FROM health WHERE time >= ? AND time < ?), ?), ?, ?, ?)
            ON CONFLICT(time) DO UPDATE SET
                capacity = COALESCE(health.capacity, excluded.capacity),
                cycles = COALESCE(health.cycles, excluded.cycles),
                condition = COALESCE(health.condition, excluded.condition)
            WHERE (health.capacity IS NULL AND excluded.capacity IS NOT NULL)
               OR (health.cycles IS NULL AND excluded.cycles IS NOT NULL)
               OR (health.condition IS NULL AND excluded.condition IS NOT NULL)
            """,
            [
                day.start.seconds, day.end.seconds, value.time.seconds, report.capacity, report.cycles,
                report.condition?.rawValue,
            ])
    }

    func clear() throws {
        let db = try open()
        try db.transaction {
            try db.run("DELETE FROM charge")
            try db.run("DELETE FROM health")
        }
        // The deletion has committed. A busy checkpoint must not offer to
        // repeat deletion and remove newer records.
        try? db.run("PRAGMA wal_checkpoint(TRUNCATE)")
    }

    func history(_ query: HistoryQuery, now: Date, calendar: Calendar = .current) throws -> BatteryHistory {
        try Task.checkCancellation()
        let db = try open()
        var first: Date?
        var firstHealth: Date?
        if query.period == .all || query.healthPeriod == .all {
            try db.run("SELECT MIN(time) FROM charge WHERE source IN (\(Self.sources))") { first = $0.date }
            try db.run("SELECT MIN(time) FROM health") { firstHealth = $0.date }
        }
        let interval = query.period.interval(
            now: now, first: [first, firstHealth].compactMap { $0 }.min(),
            days: query.days, calendar: calendar)
        let healthInterval = query.healthPeriod.interval(
            selected: interval, now: now, first: firstHealth,
            calendar: calendar)
        var result = BatteryHistory(interval: interval, healthInterval: healthInterval)
        // Read a neighbor on each side so usage can be clipped at midnight.
        let margin = Int(ChargeRecord.maxGap)
        try db.run(
            """
            SELECT time,level,source,power,ceiling,interrupted,systemMW FROM charge
            WHERE time BETWEEN ? AND ? AND source IN (\(Self.sources)) ORDER BY time, rowid
            """,
            [interval.start.seconds - margin, min(now.seconds + 1, interval.end.seconds + margin)]
        ) { row in
            guard let time = row.date, time <= now, let level = row[1], let raw = row[2],
                let source = ChargeRecord.Source(rawValue: raw)
            else { return }
            result.add(
                ChargeRecord(
                    time: time, level: level, source: source, milliwatts: row[3], systemMW: row[6],
                    limit: row[4], startsSegment: row[5] == 1))
        }
        result.flush()
        try db.run(
            "SELECT * FROM health WHERE time BETWEEN ? AND ? ORDER BY time",
            [healthInterval.start.seconds, min(now.seconds, healthInterval.end.seconds)]
        ) { row in
            guard let time = row.date, time >= healthInterval.start, time < healthInterval.end else { return }
            let report = HealthReport(
                capacity: row[1], cycles: row[2],
                condition: row[3].flatMap(HealthReport.Condition.init))
            result.health.append(HealthRecord(time: time, report: report))
        }
        return result
    }
}

extension Date {
    fileprivate var seconds: Int { Int(timeIntervalSince1970.rounded(.down)) }
}

private final class HistoryConnection {
    private let handle: OpaquePointer
    private enum Failure: Error { case database }

    init(file: URL?) throws {
        if let file {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        var db: OpaquePointer?
        guard sqlite3_open(file?.path ?? ":memory:", &db) == SQLITE_OK, let db else {
            sqlite3_close(db)
            throw Failure.database
        }
        handle = db
        sqlite3_busy_timeout(handle, 1000)
    }

    deinit { sqlite3_close(handle) }

    struct Row {
        let statement: OpaquePointer
        subscript(_ column: Int32) -> Int? {
            guard sqlite3_column_type(statement, column) != SQLITE_NULL else { return nil }
            return Int(sqlite3_column_int64(statement, column))
        }
        var date: Date? {
            guard sqlite3_column_type(statement, 0) != SQLITE_NULL else { return nil }
            return Date(timeIntervalSince1970: sqlite3_column_double(statement, 0))
        }
    }

    func run(_ sql: String, _ values: [Int?] = [], timestamp: Date? = nil, row: (Row) -> Void = { _ in }) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw Failure.database
        }
        defer { sqlite3_finalize(statement) }
        if let timestamp {
            guard sqlite3_bind_double(statement, 1, timestamp.timeIntervalSince1970) == SQLITE_OK else {
                throw Failure.database
            }
        }
        let offset = timestamp == nil ? 1 : 2
        for (index, value) in values.enumerated() {
            if let value {
                guard sqlite3_bind_int64(statement, Int32(index + offset), Int64(value)) == SQLITE_OK else {
                    throw Failure.database
                }
            }
        }
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW:
                try Task.checkCancellation()
                row(Row(statement: statement))
            case SQLITE_DONE: return
            default: throw Failure.database
            }
        }
    }

    func transaction(_ work: () throws -> Void) throws {
        try run("BEGIN IMMEDIATE")
        do {
            try work()
            try run("COMMIT")
        } catch {
            try? run("ROLLBACK")
            throw error
        }
    }
}
