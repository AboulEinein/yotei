import Foundation

/// Underlying source account type backing a group of calendars.
public enum AccountType: String, Sendable, Hashable, Codable, CaseIterable {
    case local
    case calDAV
    case exchange
    case subscribed
    case birthdays
    case other

    public var displayName: String {
        switch self {
        case .local: "On My Mac"
        case .calDAV: "CalDAV"
        case .exchange: "Exchange"
        case .subscribed: "Subscribed"
        case .birthdays: "Birthdays"
        case .other: "Other"
        }
    }
}

/// Represents a calendar account (maps from `EKSource`).
public struct CalendarAccount: Identifiable, Sendable, Hashable, Codable {
    public let id: String
    public let title: String
    public let type: AccountType

    public init(id: String, title: String, type: AccountType) {
        self.id = id
        self.title = title
        self.type = type
    }
}

/// Represents a single calendar within an account (maps from `EKCalendar`).
public struct YoteiCalendar: Identifiable, Sendable, Hashable, Codable {
    public let id: String
    public let title: String
    public let accountID: String
    public let accountTitle: String
    public let color: CalendarColor
    public let isSubscribed: Bool
    public let isImmutable: Bool

    public init(
        id: String,
        title: String,
        accountID: String,
        accountTitle: String,
        color: CalendarColor,
        isSubscribed: Bool = false,
        isImmutable: Bool = false
    ) {
        self.id = id
        self.title = title
        self.accountID = accountID
        self.accountTitle = accountTitle
        self.color = color
        self.isSubscribed = isSubscribed
        self.isImmutable = isImmutable
    }
}
