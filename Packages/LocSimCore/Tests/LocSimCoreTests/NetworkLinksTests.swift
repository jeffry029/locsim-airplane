import XCTest
@testable import LocSimCore

final class NetworkLinksTests: XCTestCase {
    private let cellular = NetworkLinks(wifi: false, cellular: true)
    private let airplane = NetworkLinks(wifi: false, cellular: false)
    private let wifi = NetworkLinks(wifi: true, cellular: false)
    private let both = NetworkLinks(wifi: true, cellular: true)

    func testOnlyCellularAloneBlocks() {
        XCTAssertTrue(cellular.cellularOnly)
        for links in [airplane, wifi, both] { XCTAssertFalse(links.cellularOnly) }
        XCTAssertTrue(airplane.offline)
        for links in [cellular, wifi, both] { XCTAssertFalse(links.offline) }
    }

    func testRetryWhenCellularIsNoLongerAlone() {
        for links in [airplane, wifi, both] {
            XCTAssertTrue(NetworkLinks.allowsRetry(from: cellular, to: links))
        }
    }

    func testNoRetryOtherwise() {
        // Airplane Mode off again: the open connection stays, a new one would be refused.
        XCTAssertFalse(NetworkLinks.allowsRetry(from: airplane, to: cellular))
        XCTAssertFalse(NetworkLinks.allowsRetry(from: cellular, to: cellular))
        XCTAssertFalse(NetworkLinks.allowsRetry(from: both, to: airplane))
    }
}
