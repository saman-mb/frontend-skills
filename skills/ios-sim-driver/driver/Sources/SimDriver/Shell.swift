import Foundation

public struct ShellResult: Equatable {
    public var status: Int32
    public var stdout: String
    public var stderr: String
    public init(status: Int32, stdout: String, stderr: String) {
        self.status = status
        self.stdout = stdout
        self.stderr = stderr
    }
}

public protocol CommandRunning {
    func run(_ executable: String, _ args: [String]) throws -> ShellResult
}

public struct ProcessCommandRunner: CommandRunning {
    public init() {}

    public func run(_ executable: String, _ args: [String]) throws -> ShellResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = args
        let out = Pipe()
        let err = Pipe()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = out
        process.standardError = err
        try process.run()
        let outHandle = out.fileHandleForReading
        let errHandle = err.fileHandleForReading
        let group = DispatchGroup()
        let lock = NSLock()
        var stdoutData = Data()
        var stderrData = Data()
        group.enter()
        DispatchQueue.global().async {
            let data = outHandle.readDataToEndOfFile()
            lock.lock()
            stdoutData = data
            lock.unlock()
            group.leave()
        }
        group.enter()
        DispatchQueue.global().async {
            let data = errHandle.readDataToEndOfFile()
            lock.lock()
            stderrData = data
            lock.unlock()
            group.leave()
        }
        process.waitUntilExit()
        group.wait()
        lock.lock()
        let stdout = stdoutData
        let stderr = stderrData
        lock.unlock()
        return ShellResult(
            status: process.terminationStatus,
            stdout: String(data: stdout, encoding: .utf8) ?? "",
            stderr: String(data: stderr, encoding: .utf8) ?? ""
        )
    }
}

public struct Simctl {
    public var runner: CommandRunning
    public init(runner: CommandRunning) { self.runner = runner }

    public func list() throws -> [SimDevice] {
        let result = try simctl(["list", "devices", "-j"])
        return try parseDeviceList(json: Data(result.stdout.utf8))
    }

    public func launch(udid: String, bundle: String) throws {
        _ = try simctl(["launch", udid, bundle])
    }

    public func terminate(udid: String, bundle: String) throws {
        _ = try simctl(["terminate", udid, bundle])
    }

    public func screenshot(udid: String, path: String) throws {
        _ = try simctl(["io", udid, "screenshot", path])
    }

    public func screenSize(udid: String) throws -> (w: Double, h: Double) {
        let result = try simctl(["io", udid, "enumerate"])
        guard let size = parseScreenSize(result.stdout + result.stderr) else {
            throw DriverError("could not read the simulator screen size")
        }
        return size
    }

    public func listApps(udid: String) throws -> [InstalledApp] {
        let result = try simctl(["listapps", udid])
        return parseListApps(result.stdout)
    }

    public func xcodeVersion() throws -> String {
        let result = try runner.run("/usr/bin/xcodebuild", ["-version"])
        guard result.status == 0, let version = parseXcodeVersion(result.stdout) else {
            throw DriverError("xcodebuild -version failed")
        }
        return version
    }

    public func processes() throws -> String {
        let result = try runner.run("/bin/ps", ["-ax", "-o", "command="])
        guard result.status == 0 else { throw DriverError("ps failed") }
        return result.stdout
    }

    private func simctl(_ args: [String]) throws -> ShellResult {
        let result = try runner.run("/usr/bin/xcrun", ["simctl"] + args)
        guard result.status == 0 else {
            let detail = (result.stderr.isEmpty ? result.stdout : result.stderr)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            throw DriverError(detail.isEmpty ? "simctl \(args.joined(separator: " ")) failed" : detail)
        }
        return result
    }
}
