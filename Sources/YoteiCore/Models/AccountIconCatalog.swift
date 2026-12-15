import Foundation

/// A curated SF Symbol option representing a calendar account.
public struct AccountIconOption: Identifiable, Sendable, Hashable {
    public var id: String { symbolName }
    public let symbolName: String
    public let label: String

    public init(symbolName: String, label: String) {
        self.symbolName = symbolName
        self.label = label
    }
}

/// Catalog of curated SF Symbols and smart default resolution for calendar accounts.
public enum AccountIconCatalog {
    public static let choices: [AccountIconOption] = [
        AccountIconOption(symbolName: "house.fill", label: "Home"),
        AccountIconOption(symbolName: "person.fill", label: "Personal"),
        AccountIconOption(symbolName: "briefcase.fill", label: "Work"),
        AccountIconOption(symbolName: "building.2.fill", label: "Company"),
        AccountIconOption(symbolName: "laptopcomputer", label: "Tech"),
        AccountIconOption(symbolName: "globe", label: "Shared / Web"),
        AccountIconOption(symbolName: "envelope.fill", label: "Mail"),
        AccountIconOption(symbolName: "star.fill", label: "Star"),
        AccountIconOption(symbolName: "heart.fill", label: "Family"),
        AccountIconOption(symbolName: "graduationcap.fill", label: "Education"),
        AccountIconOption(symbolName: "airplane", label: "Travel"),
        AccountIconOption(symbolName: "figure.run", label: "Health"),
        AccountIconOption(symbolName: "leaf.fill", label: "Wellness"),
        AccountIconOption(symbolName: "person.2.fill", label: "Shared"),
        AccountIconOption(symbolName: "gift.fill", label: "Birthdays"),
        AccountIconOption(symbolName: "calendar", label: "Calendar")
    ]

    /// Returns the human-readable label for a symbol name, falling back to the symbol name itself.
    public static func label(for symbolName: String) -> String {
        choices.first(where: { $0.symbolName == symbolName })?.label ?? symbolName
    }

    /// Computes a smart default SF Symbol for an account based on its type and title.
    public static func defaultSymbol(accountTitle: String, accountType: AccountType?) -> String {
        switch accountType {
        case .birthdays:
            return "gift.fill"
        case .subscribed:
            return "globe"
        case .exchange:
            return "briefcase.fill"
        case .local, .calDAV, .other, nil:
            break
        }

        let lower = accountTitle.lowercased()

        let workKeywords = ["work", "office", "corp", "company", "team", "enterprise"]
        if workKeywords.contains(where: { lower.contains($0) }) {
            return "briefcase.fill"
        }

        let homeKeywords = ["icloud", "home"]
        if homeKeywords.contains(where: { lower.contains($0) }) {
            return "house.fill"
        }

        let personalKeywords = ["gmail", "google", "personal", "me.com", "outlook", "yahoo"]
        if personalKeywords.contains(where: { lower.contains($0) }) {
            return "person.fill"
        }

        if lower.contains("family") {
            return "heart.fill"
        }

        let educationKeywords = ["school", "uni", "edu"]
        if educationKeywords.contains(where: { lower.contains($0) }) {
            return "graduationcap.fill"
        }

        return "calendar"
    }

    /// Resolves the final SF Symbol for an account, respecting user overrides:
    /// - Missing override -> `defaultSymbol(accountTitle:accountType:)`
    /// - Empty string (`""`) -> `nil` (explicitly hidden / "None")
    /// - Non-empty string -> that custom SF Symbol name
    public static func resolvedSymbol(
        accountID: String,
        accountTitle: String,
        accountType: AccountType?,
        overrides: [String: String]
    ) -> String? {
        if let override = overrides[accountID] {
            return override.isEmpty ? nil : override
        }
        return defaultSymbol(accountTitle: accountTitle, accountType: accountType)
    }
}
