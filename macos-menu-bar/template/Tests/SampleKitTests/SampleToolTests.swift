import XCTest
@testable import SampleKit

final class SampleToolTests: XCTestCase {
    /// A domain of its own: a test never writes in the settings of the installed app.
    private let suite = "local.sample.tests"

    override func tearDown() { UserDefaults.standard.removePersistentDomain(forName: suite) }

    func testToggleIsKeptAndAnnounced() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let tool = SampleTool(defaults: defaults)
        var changes = 0
        tool.onChange = { changes += 1 }
        tool.toggle()
        XCTAssertTrue(tool.enabled)
        XCTAssertEqual(changes, 1)
        XCTAssertTrue(SampleTool(defaults: defaults).enabled)
    }
}
