import Foundation
import Testing
@testable import YoteiCore

@Suite("MeetingLinkParser")
struct MeetingLinkParserTests {
    @Test("Detects Zoom standard, subdomain, and personal room links")
    func detectsZoomLinks() {
        let cases = [
            "https://zoom.us/j/12345678901",
            "https://acme.zoom.us/j/94827163542?pwd=secret",
            "https://us02web.zoom.us/my/alex",
            "https://company.zoom.us/w/987654321"
        ]
        for raw in cases {
            let link = MeetingLinkParser.detect(in: "Join here: \(raw)")
            #expect(link?.provider == .zoom)
            #expect(link?.displayLabel == "Zoom")
            #expect(link?.url.absoluteString == raw)
        }
    }

    @Test("Detects Google Meet links")
    func detectsGoogleMeetLinks() {
        let link = MeetingLinkParser.detect(in: "Video call: https://meet.google.com/abc-defg-hij")
        #expect(link?.provider == .googleMeet)
        #expect(link?.displayLabel == "Meet")
        #expect(link?.url.absoluteString == "https://meet.google.com/abc-defg-hij")
    }

    @Test("Detects Microsoft Teams links")
    func detectsTeamsLinks() {
        let meetup = MeetingLinkParser.detect(
            in: "Join: https://teams.microsoft.com/l/meetup-join/19%3ameeting_abc/0"
        )
        #expect(meetup?.provider == .teams)
        #expect(meetup?.displayLabel == "Teams")

        let live = MeetingLinkParser.detect(in: "https://teams.live.com/meet/93847291834")
        #expect(live?.provider == .teams)
    }

    @Test("Detects Webex and FaceTime links")
    func detectsWebexAndFaceTimeLinks() {
        let webex = MeetingLinkParser.detect(in: "https://acme.webex.com/meet/jdoe")
        #expect(webex?.provider == .webex)
        #expect(webex?.displayLabel == "Webex")

        let facetime = MeetingLinkParser.detect(in: "https://facetime.apple.com/join#v=1&p=abc123")
        #expect(facetime?.provider == .facetime)
        #expect(facetime?.displayLabel == "FaceTime")

        let facetimeScheme = MeetingLinkParser.detect(
            url: URL(string: "facetime://mom@example.com"),
            location: nil,
            notes: nil
        )
        #expect(facetimeScheme?.provider == .facetime)
    }

    @Test("Respects priority order: url > location > notes, skipping non-meeting URLs")
    func respectsPriorityOrder() {
        let zoomURL = URL(string: "https://zoom.us/j/111222333")!
        let docURL = URL(string: "https://docs.google.com/document/d/abc123")!

        // URL wins over location and notes when URL is a meeting link.
        let fromURL = MeetingLinkParser.detect(
            url: zoomURL,
            location: "https://meet.google.com/aaa-bbbb-ccc",
            notes: "https://teams.live.com/meet/12345"
        )
        #expect(fromURL?.provider == .zoom)

        // Non-meeting URL falls through to location.
        let fromLocation = MeetingLinkParser.detect(
            url: docURL,
            location: "https://meet.google.com/aaa-bbbb-ccc",
            notes: "https://zoom.us/j/999888777"
        )
        #expect(fromLocation?.provider == .googleMeet)

        // Non-meeting URL + physical location falls through to notes.
        let fromNotes = MeetingLinkParser.detect(
            url: docURL,
            location: "Conference Room 4B",
            notes: "Dial in at https://teams.live.com/meet/987654321."
        )
        #expect(fromNotes?.provider == .teams)
        #expect(fromNotes?.url.absoluteString == "https://teams.live.com/meet/987654321")
    }

    @Test("Strips trailing punctuation cleanly without breaking URLs")
    func stripsTrailingPunctuation() {
        let notes1 = "Please join (https://meet.google.com/kqp-mvwx-zrb)."
        let link1 = MeetingLinkParser.detect(in: notes1)
        #expect(link1?.url.absoluteString == "https://meet.google.com/kqp-mvwx-zrb")

        let notes2 = "Zoom link: <https://acme.zoom.us/j/94827163542?pwd=abc>; see you there!"
        let link2 = MeetingLinkParser.detect(in: notes2)
        #expect(link2?.url.absoluteString == "https://acme.zoom.us/j/94827163542?pwd=abc")
    }

    @Test("Ignores non-meeting URLs and bare provider homepages")
    func ignoresNonMeetingURLs() {
        let ignored = [
            "https://google.com",
            "https://github.com/apple/swift",
            "https://docs.google.com/presentation/d/123",
            "https://zoom.us/",
            "https://meet.google.com/",
            "https://www.webex.com/",
            "Conference Room A"
        ]
        for text in ignored {
            #expect(MeetingLinkParser.detect(in: text) == nil)
        }
    }
}
