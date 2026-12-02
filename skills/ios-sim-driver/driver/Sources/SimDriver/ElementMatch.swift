import Foundation

public enum MatchError: Error, Equatable {
    case none
    case ambiguous([Element])
}

public func match(query: String, in elements: [Element]) throws -> Element {
    let byID = elements.filter { $0.identifier == query }
    if byID.count == 1 { return byID[0] }
    if byID.count > 1 { throw MatchError.ambiguous(byID) }
    let byLabel = elements.filter { $0.label == query }
    if byLabel.count == 1 { return byLabel[0] }
    if byLabel.count > 1 { throw MatchError.ambiguous(byLabel) }
    throw MatchError.none
}

public func describe(matchError: MatchError, query: String) -> String {
    switch matchError {
    case .none:
        return "no element matches \(query)"
    case let .ambiguous(elements):
        let lines = elements.map { element in
            let frame = element.frame
            return "\(element.type) label=\(element.label) id=\(element.identifier) frame=\(frame.x),\(frame.y),\(frame.w),\(frame.h)"
        }
        return (["ambiguous match for \(query)"] + lines).joined(separator: "\n")
    }
}
