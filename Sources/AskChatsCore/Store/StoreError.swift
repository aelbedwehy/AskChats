import Foundation

public enum StoreError: Error, Equatable, LocalizedError {
    case unknownRun(Int64)
    case unknownRemoval(Int64)

    public var errorDescription: String? {
        switch self {
        case .unknownRun(let id): "There is no backup run with number \(id)."
        case .unknownRemoval(let id): "Removal \(id) does not exist or can no longer be undone."
        }
    }
}
