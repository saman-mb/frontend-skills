import Foundation

public struct DriverError: Error, CustomStringConvertible, Equatable {
    public var description: String
    public init(_ description: String) {
        self.description = description
    }
}
