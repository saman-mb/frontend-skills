import Foundation

public struct SimDevice: Equatable {
    public var udid: String
    public var name: String
    public var booted: Bool
    public init(udid: String, name: String, booted: Bool) {
        self.udid = udid
        self.name = name
        self.booted = booted
    }
}

public func resolveDevice(_ listed: [SimDevice], udid: String?) throws -> SimDevice {
    if let udid {
        guard let device = listed.first(where: { $0.udid == udid }) else {
            throw DriverError("no simulator \(udid)")
        }
        return device
    }
    let booted = listed.filter(\.booted)
    if booted.isEmpty {
        throw DriverError("no booted simulator. Boot one with xcrun simctl boot <udid>")
    }
    if booted.count > 1 {
        let names = booted.map { "\($0.udid) \($0.name)" }.joined(separator: ", ")
        throw DriverError("multiple simulators are booted (\(names)). Pass --udid")
    }
    return booted[0]
}

public func parseDeviceList(json: Data) throws -> [SimDevice] {
    struct Envelope: Decodable { var devices: [String: [Raw]] }
    struct Raw: Decodable { var udid: String; var name: String; var state: String }
    let envelope = try JSONDecoder().decode(Envelope.self, from: json)
    return envelope.devices.values.flatMap { $0 }.map {
        SimDevice(udid: $0.udid, name: $0.name, booted: $0.state == "Booted")
    }
}

public func parseXcodeVersion(_ text: String) -> String? {
    for line in text.split(separator: "\n") {
        let parts = line.split(separator: " ")
        if parts.count >= 2, parts[0] == "Xcode" { return String(parts[1]) }
    }
    return nil
}

public func parseScreenSize(_ text: String) -> (w: Double, h: Double)? {
    var best: (w: Double, h: Double)?
    for block in text.components(separatedBy: "Port:") {
        var width: Double?
        var height: Double?
        for raw in block.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if let value = labeled(line, "Default width:") { width = value }
            if let value = labeled(line, "Default height:") { height = value }
        }
        if let width, let height, height > width {
            if best == nil || height > best!.h { best = (width, height) }
        }
    }
    return best
}

private func labeled(_ line: String, _ prefix: String) -> Double? {
    guard line.hasPrefix(prefix) else { return nil }
    return Double(line.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces))
}

public struct InstalledApp: Equatable {
    public var bundle: String
    public var path: String
    public init(bundle: String, path: String) {
        self.bundle = bundle
        self.path = path
    }
}

public let hostBundleID = "com.saman.mobileskills.simdriver.host"

public func parseListApps(_ text: String) -> [InstalledApp] {
    var apps: [InstalledApp] = []
    var bundle: String?
    var path: String?
    var depth = 0
    func flush() {
        if let bundle, let path { apps.append(InstalledApp(bundle: bundle, path: path)) }
        bundle = nil
        path = nil
    }
    for raw in text.split(separator: "\n", omittingEmptySubsequences: false) {
        let line = raw.trimmingCharacters(in: .whitespaces)
        let opens = line.filter { $0 == "{" }.count
        let closes = line.filter { $0 == "}" }.count
        // simctl listapps is a plist-like dictionary. The outer `{` is depth 1.
        // Each app dictionary is depth 2. GroupContainers is deeper, and its
        // closing brace must not drop the Path line that follows it.
        if depth == 2 {
            if let value = quotedValue(line, key: "CFBundleIdentifier =") { bundle = value }
            if let value = quotedValue(line, key: "Path =") { path = value }
        }
        let next = depth + opens - closes
        if depth == 2, next < 2 { flush() }
        depth = next
    }
    return apps
}

public func runningUserBundles(ps: String, udid: String, apps: [InstalledApp]) -> [String] {
    let marker = "/Devices/\(udid)/"
    let lines = ps.split(separator: "\n").map(String.init)
    return apps.compactMap { app in
        guard app.bundle != hostBundleID else { return nil }
        let hit = lines.contains { line in
            line.contains(marker) && line.contains(app.path)
        }
        return hit ? app.bundle : nil
    }
}

private func quotedValue(_ line: String, key: String) -> String? {
    guard let range = line.range(of: key) else { return nil }
    var rest = line[range.upperBound...].trimmingCharacters(in: .whitespaces)
    if rest.hasSuffix(";") { rest.removeLast() }
    rest = rest.trimmingCharacters(in: .whitespaces)
    guard rest.hasPrefix("\""), rest.hasSuffix("\""), rest.count >= 2 else { return nil }
    rest.removeFirst()
    rest.removeLast()
    return rest
}
