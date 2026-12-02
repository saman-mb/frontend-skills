import Foundation

public enum Paths {
    public static let ioDir = URL(fileURLWithPath: "/tmp/mobile-skills-session", isDirectory: true)

    public static var cache: URL {
        let home = ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory()
        return URL(fileURLWithPath: home).appendingPathComponent(".cache/mobile-skills", isDirectory: true)
    }

    public static var skillRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    public static var runnerProject: URL {
        skillRoot.appendingPathComponent("runner/SimDriverRunner.xcodeproj")
    }

    public static var runnerDir: URL {
        skillRoot.appendingPathComponent("runner")
    }
}
