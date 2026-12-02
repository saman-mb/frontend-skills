import Foundation

public enum KeyName: String, Equatable {
    case `return`, delete, esc, tab, home, lock
}

public enum SwipeDirection: String, Equatable {
    case up, down, left, right
}

public enum ButtonName: String, Equatable {
    case home, lock, rotate
    case volumeUp = "volume-up"
    case volumeDown = "volume-down"
}

public enum Command: Equatable {
    case preflight(udid: String?)
    case sessionUp(udid: String?)
    case sessionDown
    case sessionStatus
    case devices
    case launch(bundle: String, udid: String?)
    case terminate(bundle: String, udid: String?)
    case screenshot(path: String, udid: String?)
    case tree(bundle: String?, udid: String?)
    case tap(nx: Double, ny: Double, udid: String?)
    case tapID(query: String, udid: String?)
    case type(text: String, element: String?, udid: String?)
    case key(name: KeyName, udid: String?)
    case drag(nx0: Double, ny0: Double, nx1: Double, ny1: Double, udid: String?)
    case swipe(direction: SwipeDirection, udid: String?)
    case button(name: ButtonName, udid: String?)

    public static func parse(_ args: [String]) throws -> Command {
        var udid: String?
        var elementID: String?
        var bundle: String?
        var positionals: [String] = []
        var index = 0
        while index < args.count {
            let arg = args[index]
            switch arg {
            case "--udid":
                index += 1
                guard index < args.count else { throw DriverError("--udid needs a value") }
                udid = args[index]
            case "--id":
                index += 1
                guard index < args.count else { throw DriverError("--id needs a value") }
                elementID = args[index]
            case "--bundle":
                index += 1
                guard index < args.count else { throw DriverError("--bundle needs a value") }
                bundle = args[index]
            default:
                if arg.hasPrefix("-") { throw DriverError("unknown flag \(arg)") }
                positionals.append(arg)
            }
            index += 1
        }
        guard let verb = positionals.first else { throw DriverError("missing command") }
        let rest = Array(positionals.dropFirst())
        switch verb {
        case "preflight":
            return .preflight(udid: udid)
        case "session":
            guard let sub = rest.first else { throw DriverError("session needs up, down, or status") }
            switch sub {
            case "up": return .sessionUp(udid: udid)
            case "down": return .sessionDown
            case "status": return .sessionStatus
            default: throw DriverError("unknown session command \(sub)")
            }
        case "devices":
            return .devices
        case "launch":
            guard let id = rest.first, !id.isEmpty else { throw DriverError("launch needs a bundle id") }
            return .launch(bundle: id, udid: udid)
        case "terminate":
            guard let id = rest.first, !id.isEmpty else { throw DriverError("terminate needs a bundle id") }
            return .terminate(bundle: id, udid: udid)
        case "screenshot":
            guard let path = rest.first, !path.isEmpty else { throw DriverError("screenshot needs a path") }
            return .screenshot(path: path, udid: udid)
        case "tree":
            return .tree(bundle: bundle, udid: udid)
        case "tap":
            guard rest.count == 2 else { throw DriverError("tap needs nx ny") }
            return .tap(nx: try unit(rest[0]), ny: try unit(rest[1]), udid: udid)
        case "tap-id":
            guard let query = rest.first, !query.isEmpty else { throw DriverError("tap-id needs a label or identifier") }
            return .tapID(query: query, udid: udid)
        case "type":
            guard let text = rest.first else { throw DriverError("type needs text") }
            if text.isEmpty { throw DriverError("type text is empty") }
            return .type(text: text, element: elementID, udid: udid)
        case "key":
            guard let raw = rest.first, let name = KeyName(rawValue: raw) else {
                throw DriverError("unknown key \(rest.first ?? "")")
            }
            return .key(name: name, udid: udid)
        case "drag":
            guard rest.count == 4 else { throw DriverError("drag needs nx0 ny0 nx1 ny1") }
            return .drag(
                nx0: try unit(rest[0]), ny0: try unit(rest[1]),
                nx1: try unit(rest[2]), ny1: try unit(rest[3]),
                udid: udid
            )
        case "swipe":
            guard let raw = rest.first, let direction = SwipeDirection(rawValue: raw) else {
                throw DriverError("unknown swipe \(rest.first ?? "")")
            }
            return .swipe(direction: direction, udid: udid)
        case "button":
            guard let raw = rest.first, let name = ButtonName(rawValue: raw) else {
                throw DriverError("unknown button \(rest.first ?? "")")
            }
            return .button(name: name, udid: udid)
        default:
            throw DriverError("unknown command \(verb)")
        }
    }
}

func unit(_ raw: String) throws -> Double {
    guard let value = Double(raw), (0...1).contains(value) else {
        throw DriverError("coordinate \(raw) is outside 0...1")
    }
    return value
}
