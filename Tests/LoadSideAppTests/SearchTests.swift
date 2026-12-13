import Foundation
import LoadSideCore
import XCTest

@testable import LoadSideApp

final class SearchTests: XCTestCase {
    func testHelpCoversEverySavedDisclosureAndMatchesQuestionsAndAnswers() {
        let all = HelpSection.matching("  ").flatMap(\.entries).map(\.id)
        XCTAssertEqual(Set(all), Set(DisclosureID.allCases.filter(\.isHelp)))
        XCTAssertEqual(all.count, Set(all).count)
        XCTAssertEqual(HelpSection.matching("  FAIRPLAY ").flatMap(\.entries).map(\.id), [.chooseIPA])
        XCTAssertEqual(HelpSection.matching("Which extensions").flatMap(\.entries).map(\.id), [.keepExtensions])
        XCTAssertTrue(HelpSection.matching("does not match any topic").isEmpty)
    }

    func testActivityMatchesAppStatusAndCodeWithoutSearchingPrivatePathsOrLogs() {
        let record = JobRecord(
            id: UUID(), startedAt: Date(), sourceName: "Example.ipa", status: .failed,
            output: URL(fileURLWithPath: "/private/fixture/output.ipa"),
            events: [SigningEvent(stage: .exporting, fraction: 0, message: "Diagnostic content")],
            errorCode: "profile.noMatch", entitlementPolicy: .strict, profileCount: 1, injectionNames: [])
        for term in [" eXAMple ", "output.ipa", "failed", "noMATCH", ""] { XCTAssertTrue(record.matches(term)) }
        for term in ["fixture", "Diagnostic", "completed"] { XCTAssertFalse(record.matches(term)) }
    }
}
