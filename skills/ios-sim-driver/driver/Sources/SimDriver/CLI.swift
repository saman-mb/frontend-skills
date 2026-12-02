import AppKit
import Darwin
import Foundation

// Gestures and typing go through the XCUI runner inside the simulator.
// A HID home-button packet was accepted by SimDeviceLegacyHIDClient and did not
// change iPhone 18 Pro, so it is not the gesture path. Host CGEvent and cursor
// warps are not used: they take the Mac pointer and keyboard away from the user.

public enum SimDriverCLI {
    public static func main() {
        do {
            try run(Array(CommandLine.arguments.dropFirst()))
        } catch {
            let text = String(describing: error)
            if text.hasPrefix("sim_driver:") {
                fputs(text + "\n", stderr)
            } else {
                fputs("sim_driver: \(text)\n", stderr)
            }
            exit(1)
        }
    }

    static func run(_ args: [String]) throws {
        let command = try Command.parse(args)
        let simctl = Simctl(runner: ProcessCommandRunner())
        var focus = FocusGuard(current: { NSWorkspace.shared.frontmostApplication?.bundleIdentifier })
        focus.note()
        try perform(command, simctl: simctl, focus: &focus)
        focus.restore { bundle in
            NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first?
                .activate(options: [.activateAllWindows])
        }
    }
}

func perform(_ command: Command, simctl: Simctl, focus: inout FocusGuard) throws {
    switch command {
    case let .preflight(udid):
        try printPreflight(udid: udid, simctl: simctl)
    case .devices:
        for device in try simctl.list() {
            let state = device.booted ? "Booted" : "Shutdown"
            print("\(device.udid)\t\(device.name)\t\(state)")
        }
    case let .launch(bundle, udid):
        let device = try resolve(udid, simctl: simctl)
        try simctl.launch(udid: device.udid, bundle: bundle)
    case let .terminate(bundle, udid):
        let device = try resolve(udid, simctl: simctl)
        try simctl.terminate(udid: device.udid, bundle: bundle)
    case let .screenshot(path, udid):
        let device = try resolve(udid, simctl: simctl)
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try simctl.screenshot(udid: device.udid, path: path)
    case let .sessionUp(udid):
        let device = try resolve(udid, simctl: simctl)
        _ = try bringUpSession(udid: device.udid, simctl: simctl, focus: &focus)
        print("session: up")
    case .sessionDown:
        try stopSession()
        print("session: down")
    case .sessionStatus:
        print("session: \(sessionIsUp() ? "up" : "down")")
    case let .tree(bundle, udid):
        let device = try resolve(udid, simctl: simctl)
        let response = try guest(Request(op: "tree", bundle: bundle ?? frontBundle(udid: device.udid, simctl: simctl)), udid: device.udid, simctl: simctl, focus: &focus)
        let tree = TreeResult(screen: response.screen ?? ScreenSize(w: 0, h: 0), elements: response.elements ?? [])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(tree)
        FileHandle.standardOutput.write(data)
        FileHandle.standardOutput.write(Data("\n".utf8))
    case let .tap(nx, ny, udid):
        try send(Request(op: "tap", nx: nx, ny: ny), udid: udid, simctl: simctl, focus: &focus)
    case let .tapID(query, udid):
        try send(Request(op: "tap", id: query), udid: udid, simctl: simctl, focus: &focus)
    case let .type(text, element, udid):
        try send(Request(op: "type", id: element, text: text), udid: udid, simctl: simctl, focus: &focus)
    case let .key(name, udid):
        try send(Request(op: "key", name: name.rawValue), udid: udid, simctl: simctl, focus: &focus)
    case let .drag(nx0, ny0, nx1, ny1, udid):
        try send(Request(op: "drag", nx0: nx0, ny0: ny0, nx1: nx1, ny1: ny1), udid: udid, simctl: simctl, focus: &focus)
    case let .swipe(direction, udid):
        try send(Request(op: "swipe", direction: direction.rawValue), udid: udid, simctl: simctl, focus: &focus)
    case let .button(name, udid):
        try send(Request(op: "button", name: name.rawValue), udid: udid, simctl: simctl, focus: &focus)
    }
}

private func send(_ request: Request, udid: String?, simctl: Simctl, focus: inout FocusGuard) throws {
    let device = try resolve(udid, simctl: simctl)
    _ = try guest(request, udid: device.udid, simctl: simctl, focus: &focus)
}

private func guest(_ request: Request, udid: String, simctl: Simctl, focus: inout FocusGuard) throws -> Response {
    _ = try bringUpSession(udid: udid, simctl: simctl, focus: &focus)
    focus.note()
    let response = try RunnerClient(directory: Paths.ioDir, timeout: request.op == "tree" ? 60 : 30).call(request)
    focus.restore { bundle in
        NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first?
            .activate(options: [.activateAllWindows])
    }
    return response
}

private func resolve(_ udid: String?, simctl: Simctl) throws -> SimDevice {
    try resolveDevice(simctl.list(), udid: udid)
}

private func printPreflight(udid: String?, simctl: Simctl) throws {
    let version = try simctl.xcodeVersion()
    let device = try resolve(udid, simctl: simctl)
    print("xcode: \(version)")
    print("booted: \(device.udid) \(device.name)")
    print("gesture: xcui")
    print("session: \(sessionIsUp() ? "up" : "down")")
}

private func frontBundle(udid: String, simctl: Simctl) -> String? {
    guard let ps = try? simctl.processes(), let apps = try? simctl.listApps(udid: udid) else { return nil }
    let running = runningUserBundles(ps: ps, udid: udid, apps: apps)
    return running.count == 1 ? running[0] : nil
}

private func sessionPaths() -> SessionPaths {
    SessionPaths(root: Paths.cache.path)
}

private func sessionIsUp() -> Bool {
    FileManager.default.fileExists(atPath: Paths.ioDir.appendingPathComponent("ready").path)
        && RunnerClient(directory: Paths.ioDir, timeout: 2).ping()
}

@discardableResult
private func bringUpSession(udid: String, simctl: Simctl, focus: inout FocusGuard) throws -> Int {
    let paths = sessionPaths()
    return try ensureSession(paths: paths, udid: udid, probe: { _ in
        RunnerClient(directory: Paths.ioDir, timeout: 5).ping()
    }, start: {
        try startRunner(udid: udid, simctl: simctl, focus: &focus)
    })
}

private func startRunner(udid: String, simctl: Simctl, focus: inout FocusGuard) throws {
    let fileManager = FileManager.default
    try fileManager.createDirectory(at: Paths.cache, withIntermediateDirectories: true)
    try fileManager.createDirectory(at: Paths.ioDir, withIntermediateDirectories: true)
    killStoredRunner()
    for name in ["ready", "request.json", "response.json"] {
        try? fileManager.removeItem(at: Paths.ioDir.appendingPathComponent(name))
    }
    if let front = frontBundle(udid: udid, simctl: simctl) {
        try Data(front.utf8).write(to: Paths.ioDir.appendingPathComponent("front"))
    } else {
        try? fileManager.removeItem(at: Paths.ioDir.appendingPathComponent("front"))
    }
    let project = Paths.runnerProject
    if !fileManager.fileExists(atPath: project.path) {
        let generated = try ProcessCommandRunner().run("/opt/homebrew/bin/xcodegen", ["generate", "--spec", Paths.runnerDir.appendingPathComponent("project.yml").path, "--project", Paths.runnerDir.path])
        guard generated.status == 0 else { throw DriverError("xcodegen failed\n\(generated.stderr)") }
    }
    let team = try developmentTeam()
    focus.note()
    let logURL = URL(fileURLWithPath: sessionPaths().logFile)
    fileManager.createFile(atPath: logURL.path, contents: nil)
    let command = ([
        "/usr/bin/xcodebuild",
        "test",
        "-project", project.path,
        "-scheme", "SimDriverHost",
        "-destination", "platform=iOS Simulator,id=\(udid)",
        "-only-testing:SimDriverUITests/DriverTests/testDrive",
        "-derivedDataPath", Paths.cache.appendingPathComponent("DerivedData").path,
        "-test-timeouts-enabled", "NO",
        "DEVELOPMENT_TEAM=\(team)",
        "CODE_SIGN_STYLE=Automatic",
    ]).map(shellQuote).joined(separator: " ")
    // nohup detaches xcodebuild so this process can exit without taking the runner down.
    // The runner never moves the Mac pointer. While it compiles, put the previous app
    // back at most a few times if Xcode or Device Hub comes forward.
    let launched = try ProcessCommandRunner().run("/bin/sh", ["-c", "nohup \(command) >> \(shellQuote(logURL.path)) 2>&1 & echo $!"])
    let pidText = launched.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    guard launched.status == 0, let pid = Int32(pidText), pid > 0 else {
        throw DriverError("could not start xcodebuild, see \(sessionPaths().logFile)")
    }
    try writeSession(SessionRecord(port: 1, udid: udid, pid: pid), paths: sessionPaths())
    let deadline = Date().addingTimeInterval(600)
    var restores = 0
    var nextRestore = Date.distantPast
    while Date() < deadline {
        if fileManager.fileExists(atPath: Paths.ioDir.appendingPathComponent("ready").path) {
            pumpFocus(&focus, restores: &restores, next: &nextRestore)
            return
        }
        if !isAlive(pid) {
            throw DriverError("runner exited, see \(sessionPaths().logFile)")
        }
        pumpFocus(&focus, restores: &restores, next: &nextRestore)
        Thread.sleep(forTimeInterval: 0.2)
    }
    throw DriverError("runner did not become ready, see \(sessionPaths().logFile)")
}

private func pumpFocus(_ focus: inout FocusGuard, restores: inout Int, next: inout Date) {
    focus.note()
    let now = Date()
    guard restores < 3, now >= next else { return }
    guard let last = focus.lastHuman, let front = focus.current(), FocusGuard.stealers.contains(front), front != last else { return }
    focus.restore { bundle in
        NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first?
            .activate(options: [.activateAllWindows])
    }
    restores += 1
    next = now.addingTimeInterval(1.5)
}

private func killStoredRunner() {
    guard let pid = readSession(sessionPaths())?.pid, pid > 0 else { return }
    let command = (try? ProcessCommandRunner().run("/bin/ps", ["-p", String(pid), "-o", "command="]))?.stdout ?? ""
    guard command.contains("xcodebuild") else { return }
    kill(pid, SIGINT)
}

private func isAlive(_ pid: Int32) -> Bool {
    kill(pid, 0) == 0
}

private func shellQuote(_ value: String) -> String {
    "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

private func stopSession() throws {
    if FileManager.default.fileExists(atPath: Paths.ioDir.appendingPathComponent("ready").path) {
        _ = try? RunnerClient(directory: Paths.ioDir, timeout: 10).call(Request(op: "stop"))
    }
    killStoredRunner()
    try? FileManager.default.removeItem(at: Paths.ioDir.appendingPathComponent("ready"))
}

private func developmentTeam() throws -> String {
    if let team = ProcessInfo.processInfo.environment["DEVELOPMENT_TEAM"], !team.isEmpty {
        return team
    }
    let parsed = try ProcessCommandRunner().run("/bin/sh", ["-c", "security find-certificate -c 'Apple Development' -p | openssl x509 -noout -subject"])
    guard parsed.status == 0 else {
        throw DriverError("could not read the development team. export DEVELOPMENT_TEAM=YOURTEAM and retry")
    }
    guard let range = parsed.stdout.range(of: "OU=") else {
        throw DriverError("certificate has no team id. export DEVELOPMENT_TEAM=YOURTEAM and retry")
    }
    let rest = parsed.stdout[range.upperBound...]
    let team = rest.prefix { $0.isLetter || $0.isNumber }
    guard !team.isEmpty else {
        throw DriverError("certificate has no team id. export DEVELOPMENT_TEAM=YOURTEAM and retry")
    }
    return String(team)
}
