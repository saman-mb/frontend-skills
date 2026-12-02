import Foundation

public struct SessionRecord: Codable, Equatable {
    public var port: Int
    public var udid: String
    public var pid: Int32?
    public init(port: Int, udid: String, pid: Int32? = nil) {
        self.port = port
        self.udid = udid
        self.pid = pid
    }
}

public struct SessionPaths: Equatable {
    public var root: String
    public init(root: String) { self.root = root }
    public var stateFile: String { (root as NSString).appendingPathComponent("session.json") }
    public var logFile: String { (root as NSString).appendingPathComponent("session.log") }
}

public func readSession(_ paths: SessionPaths) -> SessionRecord? {
    guard let data = FileManager.default.contents(atPath: paths.stateFile) else { return nil }
    return try? JSONDecoder().decode(SessionRecord.self, from: data)
}

public func writeSession(_ record: SessionRecord, paths: SessionPaths) throws {
    try FileManager.default.createDirectory(atPath: paths.root, withIntermediateDirectories: true)
    let data = try JSONEncoder().encode(record)
    try data.write(to: URL(fileURLWithPath: paths.stateFile))
}

public func ensureSession(
    paths: SessionPaths,
    udid: String,
    probe: (Int) -> Bool,
    start: () throws -> Void
) throws -> Int {
    if let record = readSession(paths), record.udid == udid, probe(record.port) {
        return record.port
    }
    for _ in 0..<2 {
        do {
            try start()
        } catch {
            continue
        }
        if let record = readSession(paths), record.udid == udid, probe(record.port) {
            return record.port
        }
    }
    throw DriverError("session failed, see \(paths.logFile)")
}
