import Foundation

public struct Frame: Codable, Equatable {
    public var x: Double
    public var y: Double
    public var w: Double
    public var h: Double
    public init(x: Double, y: Double, w: Double, h: Double) {
        self.x = x
        self.y = y
        self.w = w
        self.h = h
    }
}

public struct Element: Codable, Equatable {
    public var identifier: String
    public var label: String
    public var type: String
    public var frame: Frame
    public var nx: Double
    public var ny: Double
    public var nw: Double
    public var nh: Double
    public var hittable: Bool
    public var enabled: Bool

    public init(
        identifier: String, label: String, type: String, frame: Frame,
        nx: Double, ny: Double, nw: Double, nh: Double, hittable: Bool, enabled: Bool
    ) {
        self.identifier = identifier
        self.label = label
        self.type = type
        self.frame = frame
        self.nx = nx
        self.ny = ny
        self.nw = nw
        self.nh = nh
        self.hittable = hittable
        self.enabled = enabled
    }
}

public struct ScreenSize: Codable, Equatable {
    public var w: Double
    public var h: Double
    public init(w: Double, h: Double) {
        self.w = w
        self.h = h
    }
}

public struct TreeResult: Codable, Equatable {
    public var screen: ScreenSize
    public var elements: [Element]
    public init(screen: ScreenSize, elements: [Element]) {
        self.screen = screen
        self.elements = elements
    }
}

public struct Request: Codable, Equatable {
    public var op: String
    public var bundle: String?
    public var id: String?
    public var text: String?
    public var nx: Double?
    public var ny: Double?
    public var nx0: Double?
    public var ny0: Double?
    public var nx1: Double?
    public var ny1: Double?
    public var direction: String?
    public var name: String?

    public init(
        op: String, bundle: String? = nil, id: String? = nil, text: String? = nil,
        nx: Double? = nil, ny: Double? = nil, nx0: Double? = nil, ny0: Double? = nil,
        nx1: Double? = nil, ny1: Double? = nil, direction: String? = nil, name: String? = nil
    ) {
        self.op = op
        self.bundle = bundle
        self.id = id
        self.text = text
        self.nx = nx
        self.ny = ny
        self.nx0 = nx0
        self.ny0 = ny0
        self.nx1 = nx1
        self.ny1 = ny1
        self.direction = direction
        self.name = name
    }
}

public struct Response: Codable, Equatable {
    public var ok: Bool
    public var error: String?
    public var screen: ScreenSize?
    public var elements: [Element]?
}

public func guestRequest(for command: Command) -> Request? {
    switch command {
    case let .tree(bundle, _):
        return Request(op: "tree", bundle: bundle)
    case let .tap(nx, ny, _):
        return Request(op: "tap", nx: nx, ny: ny)
    case let .tapID(query, _):
        return Request(op: "tap", id: query)
    case let .type(text, element, _):
        return Request(op: "type", id: element, text: text)
    case let .key(name, _):
        return Request(op: "key", name: name.rawValue)
    case let .drag(nx0, ny0, nx1, ny1, _):
        return Request(op: "drag", nx0: nx0, ny0: ny0, nx1: nx1, ny1: ny1)
    case let .swipe(direction, _):
        return Request(op: "swipe", direction: direction.rawValue)
    case let .button(name, _):
        return Request(op: "button", name: name.rawValue)
    case .preflight, .sessionUp, .sessionDown, .sessionStatus, .devices, .launch, .terminate, .screenshot:
        return nil
    }
}
