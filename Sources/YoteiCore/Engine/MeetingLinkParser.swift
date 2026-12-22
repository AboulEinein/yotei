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
    /// Outlook SafeLinks and Google redirects are unwrapped first, so the returned link is the real join URL.
    public static func classify(url: URL) -> MeetingLink? {
        classifyDirect(url: unwrapRedirects(url))
    }

    private static func classifyDirect(url: URL) -> MeetingLink? {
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

        // Microsoft Teams: teams.microsoft.com, teams.cloud.microsoft, teams.live.com
        if ["teams.microsoft.com", "teams.cloud.microsoft", "teams.live.com"].contains(rawHost) {
            return isTeamsMeeting(url: url) ? MeetingLink(url: url, provider: .teams) : nil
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

        // Slack Huddles: app.slack.com/huddle/<team>/<channel>
        if rawHost == "app.slack.com" {
            if lowerPath.hasPrefix("/huddle/") && lowerPath.count > "/huddle/".count {
                return MeetingLink(url: url, provider: .slack)
            }
            return nil
        }

        let firstSegment = trimmedPath.lowercased().split(separator: "/").first.map(String.init) ?? ""

        // Whereby: whereby.com/<room>, <team>.whereby.com/<room>
        if rawHost == "whereby.com" || rawHost.hasSuffix(".whereby.com") {
            let sitePages: Set<String> = ["information", "user", "org", "blog"]
            if !firstSegment.isEmpty && !sitePages.contains(firstSegment) {
                return MeetingLink(url: url, provider: .whereby)
            }
            return nil
        }

        // Jitsi: meet.jit.si/<room>
        if rawHost == "meet.jit.si" {
            return firstSegment.isEmpty ? nil : MeetingLink(url: url, provider: .jitsi)
        }

        // Amazon Chime: chime.aws/<id>, app.chime.aws/meetings/<id>.
        // Invites also link chime.aws/dialinnumbers, which is not a join link.
        if rawHost == "chime.aws" {
            if !firstSegment.isEmpty && firstSegment != "dialinnumbers" {
                return MeetingLink(url: url, provider: .chime)
            }
            return nil
        }
        if rawHost == "app.chime.aws" {
            if lowerPath.hasPrefix("/meetings/") && lowerPath.count > "/meetings/".count {
                return MeetingLink(url: url, provider: .chime)
            }
            return nil
        }

        // GoToMeeting: meet.goto.com/<id>, global.gotomeeting.com/join/<id>.
        // Invites also link an /install page on both hosts, which is not a join link.
        if rawHost == "meet.goto.com" {
            if !firstSegment.isEmpty && firstSegment != "install" {
                return MeetingLink(url: url, provider: .goToMeeting)
            }
            return nil
        }
        if rawHost == "global.gotomeeting.com" {
            if lowerPath.hasPrefix("/join/") && lowerPath.count > "/join/".count {
                return MeetingLink(url: url, provider: .goToMeeting)
            }
            return nil
        }

        return nil
    }

    // MARK: - Helpers

    /// Follows Outlook SafeLinks and Google redirect wrappers (which can be nested) to the target URL.
    private static func unwrapRedirects(_ url: URL) -> URL {
        var current = url
        for _ in 0..<3 {
            guard let target = redirectTarget(of: current) else { break }
            current = target
        }
        return current
    }

    private static func redirectTarget(of url: URL) -> URL? {
        guard let host = url.host?.lowercased() else { return nil }

        let parameterNames: [String]
        if host.hasSuffix(".safelinks.protection.outlook.com") {
            parameterNames = ["url"]
        } else if (host == "google.com" || host == "www.google.com") && url.path == "/url" {
            parameterNames = ["q", "url"]
        } else {
            return nil
        }

        let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        for name in parameterNames {
            if let value = queryItems.first(where: { $0.name == name })?.value,
               let target = URL(string: value),
               target.scheme != nil {
                return target
            }
        }
        return nil
    }

    /// Matches `/l/meetup-join/<id>` and `/meet/<id>`, optionally under `/v2`. The v2 web client
    /// carries the meeting route in the URL fragment (`/v2/?meetingjoin=true#/l/meetup-join/<id>`).
    private static func isTeamsMeeting(url: URL) -> Bool {
        let meetingPrefixes = ["/l/meetup-join/", "/meetup-join/", "/meet/"]
        return [url.path, url.fragment ?? ""].contains { rawRoute in
            var route = rawRoute.lowercased()
            if route.hasPrefix("/v2/") {
                route.removeFirst("/v2".count)
            }
            return meetingPrefixes.contains { route.hasPrefix($0) && route.count > $0.count }
        }
    }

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
