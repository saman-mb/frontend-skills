import Foundation

public struct RunnerClient {
    public var directory: URL
    public var timeout: TimeInterval
    public init(directory: URL, timeout: TimeInterval = 30) {
        self.directory = directory
        self.timeout = timeout
    }

    public func call(_ request: Request) throws -> Response {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let responseURL = directory.appendingPathComponent("response.json")
        try? fileManager.removeItem(at: responseURL)
        let tmp = directory.appendingPathComponent("request.json.tmp")
        let dest = directory.appendingPathComponent("request.json")
        let encoder = JSONEncoder()
        try encoder.encode(request).write(to: tmp)
        try? fileManager.removeItem(at: dest)
        try fileManager.moveItem(at: tmp, to: dest)
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if fileManager.fileExists(atPath: responseURL.path) {
                let data = try Data(contentsOf: responseURL)
                try? fileManager.removeItem(at: responseURL)
                let decoded = try JSONDecoder().decode(Response.self, from: data)
                if decoded.ok == false {
                    throw DriverError(decoded.error ?? "runner failed")
                }
                return decoded
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        throw DriverError("session did not answer")
    }

    public func ping() -> Bool {
        (try? call(Request(op: "ping"))) != nil
    }
}
