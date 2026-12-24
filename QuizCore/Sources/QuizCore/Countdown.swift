import Foundation

public enum TimeMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case normal, mehrZeit, ohneLimit

    public var id: String { rawValue }

    public var seconds: TimeInterval? {
        switch self {
        case .normal: 20
        case .mehrZeit: 60
        case .ohneLimit: nil
        }
    }
}

/// Uhr einer Frage. Gegen den Computer pausiert sie, sobald die App verlassen wird.
public struct Countdown: Codable, Equatable, Sendable {
    public let total: TimeInterval
    private var remainingAtStart: TimeInterval
    private var startedAt: Date?

    /// `remaining` nur angeben, wenn schon Zeit vergangen ist.
    public init(total: TimeInterval, remaining: TimeInterval? = nil) {
        self.total = total
        remainingAtStart = min(total, remaining ?? total)
    }

    public var isRunning: Bool { startedAt != nil }

    public func remaining(at now: Date) -> TimeInterval {
        guard let startedAt else { return remainingAtStart }
        return min(remainingAtStart, max(0, remainingAtStart - now.timeIntervalSince(startedAt)))
    }

    public mutating func resume(at now: Date) {
        if startedAt == nil { startedAt = now }
    }

    public mutating func pause(at now: Date) {
        remainingAtStart = remaining(at: now)
        startedAt = nil
    }
}
