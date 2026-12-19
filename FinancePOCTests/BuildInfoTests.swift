import Foundation
import Testing
@testable import FinancePOC

struct BuildInfoTests {
    @Test func formatsFullVersionText() {
        #expect(BuildInfo.versionText(marketing: "1.0", build: "2") == "1.0 (2)")
    }

    @Test func substitutesPlaceholderForMissingParts() {
        #expect(BuildInfo.versionText(marketing: nil, build: nil) == "неизвестно (неизвестно)")
        #expect(BuildInfo.versionText(marketing: "1.0", build: nil) == "1.0 (неизвестно)")
        #expect(BuildInfo.versionText(marketing: nil, build: "2") == "неизвестно (2)")
    }

    @Test func testHostProvidesVersionAndBuild() throws {
        guard let marketing = BuildInfo.marketingVersion, let build = BuildInfo.buildNumber else {
            Issue.record("Test host must provide CFBundleShortVersionString and CFBundleVersion")
            return
        }
        #expect(!marketing.isEmpty)
        #expect(!build.isEmpty)
        #expect(Int(build) != nil)
        #expect(BuildInfo.versionText == "\(marketing) (\(build))")
    }

    @Test func formatsLaunchResultTextWithVersion() {
        let text = BuildInfo.launchResultText(controlLabel: "L", expenseCount: 2, version: "1.0 (2)")
        #expect(text == "метка L, расходов: 2, сборка 1.0 (2)")
    }

    @Test func formatsLaunchResultTextWithoutVersion() {
        let text = BuildInfo.launchResultText(controlLabel: "L", expenseCount: 0, version: nil)
        #expect(text == "метка L, расходов: 0")
        #expect(!text.contains("сборка"))
    }
}