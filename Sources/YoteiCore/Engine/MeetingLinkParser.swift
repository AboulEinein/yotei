import Foundation

/// Pure parser that detects video conferencing join links from an event's URL, location, and notes.
public enum MeetingLinkParser {
    /// Inspects `url`, then `location`, then `notes` in priority order and returns the first recognized meeting link.
    public static func detect(url: URL?, location: String?, notes: String?) -> MeetingLink? {
        if let url, let link = classify(url: url) {
            return link
        }
        if let location, let link = detect(in: location) {
            return link
        }
        if let notes, let link = detect(in: notes) {
            return link
        }
        return nil
    }

    /// Scans freeform text for URLs and returns the first recognized meeting link.
    public static func detect(in text: String) -> MeetingLink? {
        guard !text.isEmpty else { return nil }

        for candidate in extractURLCandidates(from: text) {
            let cleaned = stripTrailingPunctuation(from: candidate)
            guard let url = URL(string: cleaned), let link = classify(url: url) else {
                continue
            }
            return link
        }
        return nil
    }

    /// Classifies a single URL into a known meeting provider, or returns `nil` for non-meeting URLs.
    public static func classify(url: URL) -> MeetingLink? {
        let scheme = url.scheme?.lowercased() ?? ""

        if scheme == "facetime" || scheme == "facetime-audio" {
            return MeetingLink(url: url, provider: .facetime)
        }

        guard scheme == "https" || scheme == "http" else {
            return nil
        }

        guard let rawHost = url.host?.lowercased(), !rawHost.isEmpty else {
            return nil
        }

        let path = url.path
        let lowerPath = path.lowercased()
        let trimmedPath = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))

        // Zoom: zoom.us/j/..., *.zoom.us/j/..., *.zoom.us/my/..., *.zoom.us/w/..., *.zoomgov.com/...
        if isZoomHost(rawHost) {
            let validPrefixes = ["/j/", "/my/", "/w/", "/s/", "/wc/"]
            if validPrefixes.contains(where: { lowerPath.hasPrefix($0) && lowerPath.count > $0.count }) {
                return MeetingLink(url: url, provider: .zoom)
            }
            return nil
        }

        // Google Meet: meet.google.com/<code-or-lookup>
        if rawHost == "meet.google.com" {
            if !trimmedPath.isEmpty && !trimmedPath.lowercased().hasPrefix("landing") {
                return MeetingLink(url: url, provider: .googleMeet)
            }
            return nil
        }

        // Microsoft Teams: teams.microsoft.com/l/meetup-join/..., teams.microsoft.com/meet/..., teams.live.com/meet/...
        if rawHost == "teams.microsoft.com" {
            if lowerPath.hasPrefix("/l/meetup-join/") && lowerPath.count > "/l/meetup-join/".count {
                return MeetingLink(url: url, provider: .teams)
            }
            if lowerPath.hasPrefix("/meet/") && lowerPath.count > "/meet/".count {
                return MeetingLink(url: url, provider: .teams)
            }
            return nil
        }

        if rawHost == "teams.live.com" {
            if lowerPath.hasPrefix("/meet/") && lowerPath.count > "/meet/".count {
                return MeetingLink(url: url, provider: .teams)
            }
            return nil
        }

        // Webex: *.webex.com/...
        if rawHost == "webex.com" || rawHost.hasSuffix(".webex.com") {
            let isRootMarketingHost = rawHost == "webex.com" || rawHost == "www.webex.com"
            if isRootMarketingHost {
                let validPrefixes = ["/meet/", "/join/", "/wbxmjs/", "/e/", "/m/"]
                if validPrefixes.contains(where: { lowerPath.hasPrefix($0) && lowerPath.count > $0.count }) {
                    return MeetingLink(url: url, provider: .webex)
                }
                return nil
            } else if !trimmedPath.isEmpty {
                return MeetingLink(url: url, provider: .webex)
            }
            return nil
        }

        // FaceTime: facetime.apple.com/...
        if rawHost == "facetime.apple.com" {
            if !trimmedPath.isEmpty {
                return MeetingLink(url: url, provider: .facetime)
            }
            return nil
        }

        return nil
    }

    // MARK: - Helpers

    private static func isZoomHost(_ host: String) -> Bool {
        host == "zoom.us"
            || host.hasSuffix(".zoom.us")
            || host == "zoomgov.com"
            || host.hasSuffix(".zoomgov.com")
    }

    private static func extractURLCandidates(from text: String) -> [String] {
        let pattern = #"(?:https?|facetime(?:-audio)?)://[^\s<>"']+"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return []
        }
        let nsText = text as NSString
        let range = NSRange(location: 0, length: nsText.length)
        return regex.matches(in: text, options: [], range: range).map { match in
            nsText.substring(with: match.range)
        }
    }

    static func stripTrailingPunctuation(from raw: String) -> String {
        var result = raw
        let unconditionalTrailing = Set<Character>([".", ",", ";", ":", "!", "?", "'", "\"", ">"])
        let bracketPairs: [Character: Character] = [")": "(", "]": "[", "}": "{"]

        while let last = result.last {
            if unconditionalTrailing.contains(last) {
                result.removeLast()
            } else if let opener = bracketPairs[last] {
                let openCount = result.filter { $0 == opener }.count
                let closeCount = result.filter { $0 == last }.count
                if closeCount > openCount {
                    result.removeLast()
                } else {
                    break
                }
            } else {
                break
            }
        }
        return result
    }
}
