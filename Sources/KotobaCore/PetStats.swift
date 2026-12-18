import Foundation

/// What one cat has done, for its profile. Counters only grow.
public struct PetStats: Codable, Equatable, Sendable {
    public enum Event: String, Codable, CaseIterable, Sendable {
        case fed, ateFromBowl, drank, correct, wrong, timedOut, kickedBall, rested, petted, playedWand, angered, climbed
    }

    public private(set) var counts: [String: Int] = [:]
    /// First recorded event.
    public private(set) var since: Date?

    public init() {}

    public func count(_ event: Event) -> Int { counts[event.rawValue] ?? 0 }

    public mutating func record(_ event: Event, now: Date) {
        counts[event.rawValue, default: 0] += 1
        if since == nil { since = now }
    }
}
