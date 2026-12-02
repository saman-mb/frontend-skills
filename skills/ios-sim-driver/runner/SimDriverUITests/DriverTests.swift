import XCTest

// Input is injected with XCUI inside the simulator. Nothing here moves the Mac pointer
// or posts a host mouse or keyboard event. The host and this process share /tmp.

final class DriverTests: XCTestCase {
    private let directory = URL(fileURLWithPath: "/tmp/mobile-skills-session", isDirectory: true)
    private let springboardID = "com.apple.springboard"

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
        executionTimeAllowance = 60 * 60 * 12
    }

    func testDrive() throws {
        let files = FileManager.default
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
        if let front = readFront(), !front.isEmpty {
            XCUIApplication(bundleIdentifier: front).activate()
        }
        files.createFile(atPath: directory.appendingPathComponent("ready").path, contents: Data())
        var idleDeadline = Date().addingTimeInterval(15 * 60)
        let requestURL = directory.appendingPathComponent("request.json")
        while Date() < idleDeadline {
            if files.fileExists(atPath: requestURL.path) {
                idleDeadline = Date().addingTimeInterval(15 * 60)
                let data = (try? Data(contentsOf: requestURL)) ?? Data()
                try? files.removeItem(at: requestURL)
                let outcome = handle(data)
                try? writeResponse(outcome.response)
                if outcome.stop { break }
            } else {
                RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            }
        }
        try? files.removeItem(at: directory.appendingPathComponent("ready"))
    }

    private struct Outcome {
        var response: GuestResponse
        var stop = false
    }

    private func handle(_ data: Data) -> Outcome {
        guard let request = try? JSONDecoder().decode(GuestRequest.self, from: data) else {
            return Outcome(response: GuestResponse(ok: false, error: "bad request"))
        }
        switch request.op {
        case "ping":
            return Outcome(response: GuestResponse(ok: true))
        case "stop":
            return Outcome(response: GuestResponse(ok: true), stop: true)
        case "tree":
            let app = target(request.bundle)
            do {
                let (screen, elements) = try collect(app)
                return Outcome(response: GuestResponse(ok: true, screen: screen, elements: elements))
            } catch {
                return Outcome(response: GuestResponse(ok: false, error: String(describing: error)))
            }
        case "tap":
            return tap(request)
        case "type":
            return type(request)
        case "drag":
            return drag(request)
        case "swipe":
            return swipe(request)
        case "button":
            return button(request.name ?? "")
        case "key":
            return key(request.name ?? "")
        default:
            return Outcome(response: GuestResponse(ok: false, error: "unknown op \(request.op)"))
        }
    }

    private func tap(_ request: GuestRequest) -> Outcome {
        let app = target(request.bundle)
        if let id = request.id, !id.isEmpty {
            switch resolve(id, in: app) {
            case let .failed(error):
                return Outcome(response: GuestResponse(ok: false, error: error))
            case let .found(node):
                tap(node, in: app)
                settle()
                return Outcome(response: GuestResponse(ok: true))
            }
        }
        guard let nx = request.nx, let ny = request.ny else {
            return Outcome(response: GuestResponse(ok: false, error: "tap needs nx ny or an id"))
        }
        guard (0...1).contains(nx), (0...1).contains(ny) else {
            return Outcome(response: GuestResponse(ok: false, error: "coordinate is outside 0...1"))
        }
        app.coordinate(withNormalizedOffset: CGVector(dx: nx, dy: ny)).tap()
        settle()
        return Outcome(response: GuestResponse(ok: true))
    }

    private func type(_ request: GuestRequest) -> Outcome {
        guard let text = request.text, !text.isEmpty else {
            return Outcome(response: GuestResponse(ok: false, error: "type text is empty"))
        }
        let app = target(request.bundle)
        if let id = request.id, !id.isEmpty {
            switch resolve(id, in: app) {
            case let .failed(error):
                return Outcome(response: GuestResponse(ok: false, error: error))
            case let .found(node):
                tap(node, in: app)
                app.typeText(text)
            }
        } else {
            app.typeText(text)
        }
        settle()
        return Outcome(response: GuestResponse(ok: true))
    }

    private func drag(_ request: GuestRequest) -> Outcome {
        guard let nx0 = request.nx0, let ny0 = request.ny0, let nx1 = request.nx1, let ny1 = request.ny1 else {
            return Outcome(response: GuestResponse(ok: false, error: "drag needs four coordinates"))
        }
        guard (0...1).contains(nx0), (0...1).contains(ny0), (0...1).contains(nx1), (0...1).contains(ny1) else {
            return Outcome(response: GuestResponse(ok: false, error: "coordinate is outside 0...1"))
        }
        let app = target(request.bundle)
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: nx0, dy: ny0))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: nx1, dy: ny1))
        start.press(forDuration: 0.1, thenDragTo: end)
        settle()
        return Outcome(response: GuestResponse(ok: true))
    }

    private func swipe(_ request: GuestRequest) -> Outcome {
        let vector: (CGVector, CGVector)
        switch request.direction {
        case "up":
            vector = (CGVector(dx: 0.5, dy: 0.8), CGVector(dx: 0.5, dy: 0.2))
        case "down":
            vector = (CGVector(dx: 0.5, dy: 0.2), CGVector(dx: 0.5, dy: 0.8))
        case "left":
            vector = (CGVector(dx: 0.8, dy: 0.5), CGVector(dx: 0.2, dy: 0.5))
        case "right":
            vector = (CGVector(dx: 0.2, dy: 0.5), CGVector(dx: 0.8, dy: 0.5))
        default:
            return Outcome(response: GuestResponse(ok: false, error: "unknown swipe \(request.direction ?? "")"))
        }
        let app = target(request.bundle)
        let start = app.coordinate(withNormalizedOffset: vector.0)
        let end = app.coordinate(withNormalizedOffset: vector.1)
        start.press(forDuration: 0.05, thenDragTo: end)
        settle(0.5)
        return Outcome(response: GuestResponse(ok: true))
    }

    private func button(_ name: String) -> Outcome {
        switch name {
        case "home":
            goHome()
            return Outcome(response: GuestResponse(ok: true))
        case "rotate":
            let device = XCUIDevice.shared
            device.orientation = device.orientation == .portrait ? .landscapeLeft : .portrait
            settle(0.5)
            return Outcome(response: GuestResponse(ok: true))
        case "volume-up", "volume-down":
            return Outcome(response: GuestResponse(ok: false, error: "volume buttons are not available in the simulator"))
        case "lock":
            return Outcome(response: GuestResponse(ok: false, error: "lock is not available in the simulator"))
        default:
            return Outcome(response: GuestResponse(ok: false, error: "unknown button \(name)"))
        }
    }

    private func key(_ name: String) -> Outcome {
        switch name {
        case "home":
            goHome()
            return Outcome(response: GuestResponse(ok: true))
        case "lock":
            return Outcome(response: GuestResponse(ok: false, error: "lock is not available in the simulator"))
        case "return", "delete", "esc", "tab":
            guard let text = keyboardKey(name) else {
                return Outcome(response: GuestResponse(ok: false, error: "unknown key \(name)"))
            }
            target(nil).typeText(text)
            settle()
            return Outcome(response: GuestResponse(ok: true))
        default:
            return Outcome(response: GuestResponse(ok: false, error: "unknown key \(name)"))
        }
    }

    private func keyboardKey(_ name: String) -> String? {
        switch name {
        case "return": return XCUIKeyboardKey.return.rawValue
        case "delete": return XCUIKeyboardKey.delete.rawValue
        case "esc": return XCUIKeyboardKey.escape.rawValue
        case "tab": return XCUIKeyboardKey.tab.rawValue
        default: return nil
        }
    }

    private func goHome() {
        let previous = readFront()
        XCUIDevice.shared.press(.home)
        settle(0.5)
        let springboard = XCUIApplication(bundleIdentifier: springboardID)
        if springboard.state != .runningForeground, let previous, previous != springboardID {
            let app = XCUIApplication(bundleIdentifier: previous)
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.99))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.15, thenDragTo: end)
            settle(0.5)
        }
        writeFront(springboardID)
    }

    private func target(_ bundle: String?) -> XCUIApplication {
        let id = (bundle?.isEmpty == false ? bundle! : nil) ?? readFront() ?? springboardID
        let app = XCUIApplication(bundleIdentifier: id)
        if app.state != .runningForeground {
            app.activate()
        }
        writeFront(id)
        return app
    }

    private struct Node {
        var identifier: String
        var label: String
        var type: XCUIElement.ElementType
        var frame: CGRect
        var enabled: Bool
    }

    private enum Lookup {
        case found(Node)
        case failed(String)
    }

    private func resolve(_ query: String, in app: XCUIApplication) -> Lookup {
        guard let nodes = try? readNodes(app, limit: nil) else {
            return .failed("could not read the element tree")
        }
        let byID = nodes.filter { $0.identifier == query }
        if byID.count == 1 { return .found(byID[0]) }
        if byID.count > 1 { return .failed(describe(byID, query: query)) }
        let byLabel = nodes.filter { $0.label == query }
        if byLabel.count == 1 { return .found(byLabel[0]) }
        if byLabel.count > 1 { return .failed(describe(byLabel, query: query)) }
        return .failed("no element matches \(query)")
    }

    private func describe(_ nodes: [Node], query: String) -> String {
        let lines = nodes.map { node -> String in
            let frame = node.frame
            return "\(typeName(node.type)) label=\(node.label) id=\(node.identifier) frame=\(frame.origin.x),\(frame.origin.y),\(frame.size.width),\(frame.size.height)"
        }
        return (["ambiguous match for \(query)"] + lines).joined(separator: "\n")
    }

    private func tap(_ node: Node, in app: XCUIApplication) {
        let bounds = app.frame
        let width = bounds.width == 0 ? 1 : bounds.width
        let height = bounds.height == 0 ? 1 : bounds.height
        let nx = min(1, max(0, Double(node.frame.midX - bounds.minX) / Double(width)))
        let ny = min(1, max(0, Double(node.frame.midY - bounds.minY) / Double(height)))
        app.coordinate(withNormalizedOffset: CGVector(dx: nx, dy: ny)).tap()
    }

    private func collect(_ app: XCUIApplication) throws -> (GuestScreen, [GuestElement]) {
        let bounds = app.frame
        let screen = GuestScreen(w: Double(bounds.width), h: Double(bounds.height))
        let width = bounds.width == 0 ? 1 : bounds.width
        let height = bounds.height == 0 ? 1 : bounds.height
        let screenRect = bounds
        let nodes = try readNodes(app, limit: 400)
        let elements = nodes.map { node -> GuestElement in
            let frame = node.frame
            return GuestElement(
                identifier: node.identifier,
                label: node.label,
                type: typeName(node.type),
                frame: GuestFrame(
                    x: Double(frame.origin.x), y: Double(frame.origin.y),
                    w: Double(frame.size.width), h: Double(frame.size.height)
                ),
                nx: Double(frame.minX - bounds.minX) / Double(width),
                ny: Double(frame.minY - bounds.minY) / Double(height),
                nw: Double(frame.width) / Double(width),
                nh: Double(frame.height) / Double(height),
                hittable: node.enabled && screenRect.intersects(frame),
                enabled: node.enabled
            )
        }
        return (screen, elements)
    }

    private func readNodes(_ app: XCUIApplication, limit: Int?) throws -> [Node] {
        let snapshot = try app.snapshot()
        var nodes: [Node] = []
        flatten(snapshot, into: &nodes, limit: limit)
        return nodes
    }

    private func flatten(_ snapshot: any XCUIElementSnapshot, into nodes: inout [Node], limit: Int?) {
        if let limit, nodes.count >= limit { return }
        let frame = snapshot.frame
        if snapshot.elementType != .application, frame.width > 0, frame.height > 0,
           !snapshot.label.isEmpty || !snapshot.identifier.isEmpty {
            nodes.append(Node(
                identifier: snapshot.identifier,
                label: snapshot.label,
                type: snapshot.elementType,
                frame: frame,
                enabled: snapshot.isEnabled
            ))
            if let limit, nodes.count >= limit { return }
        }
        for child in snapshot.children {
            flatten(child, into: &nodes, limit: limit)
            if let limit, nodes.count >= limit { return }
        }
    }

    private func typeName(_ type: XCUIElement.ElementType) -> String {
        switch type {
        case .icon: return "Icon"
        case .button: return "Button"
        case .staticText: return "StaticText"
        case .textField: return "TextField"
        case .secureTextField: return "SecureTextField"
        case .textView: return "TextView"
        case .searchField: return "SearchField"
        case .switch: return "Switch"
        case .slider: return "Slider"
        case .cell: return "Cell"
        case .link: return "Link"
        case .image: return "Image"
        default: return "Element"
        }
    }

    private func settle(_ seconds: TimeInterval = 0.3) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    private func readFront() -> String? {
        let url = directory.appendingPathComponent("front")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func writeFront(_ bundle: String) {
        try? Data(bundle.utf8).write(to: directory.appendingPathComponent("front"))
    }

    private func writeResponse(_ response: GuestResponse) throws {
        let files = FileManager.default
        let tmp = directory.appendingPathComponent("response.json.tmp")
        let dest = directory.appendingPathComponent("response.json")
        try JSONEncoder().encode(response).write(to: tmp)
        try? files.removeItem(at: dest)
        try files.moveItem(at: tmp, to: dest)
    }
}

private struct GuestRequest: Decodable {
    var op: String
    var bundle: String?
    var id: String?
    var text: String?
    var nx: Double?
    var ny: Double?
    var nx0: Double?
    var ny0: Double?
    var nx1: Double?
    var ny1: Double?
    var direction: String?
    var name: String?
}

private struct GuestScreen: Codable {
    var w: Double
    var h: Double
}

private struct GuestFrame: Codable {
    var x: Double
    var y: Double
    var w: Double
    var h: Double
}

private struct GuestElement: Codable {
    var identifier: String
    var label: String
    var type: String
    var frame: GuestFrame
    var nx: Double
    var ny: Double
    var nw: Double
    var nh: Double
    var hittable: Bool
    var enabled: Bool
}

private struct GuestResponse: Codable {
    var ok: Bool
    var error: String? = nil
    var screen: GuestScreen? = nil
    var elements: [GuestElement]? = nil
}
