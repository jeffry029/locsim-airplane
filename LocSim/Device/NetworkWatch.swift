import Foundation
import LocSimCore
import Network

/// Follows whether Wi-Fi and cellular are usable. The loopback VPN counts as neither.
@MainActor
final class NetworkWatch {
    private(set) var links = NetworkLinks(wifi: false, cellular: false)
    var onChange: ((_ old: NetworkLinks, _ new: NetworkLinks) -> Void)?

    private let wifi = NWPathMonitor(requiredInterfaceType: .wifi)
    private let cellular = NWPathMonitor(requiredInterfaceType: .cellular)
    private var hasWifi: Bool?
    private var hasCellular: Bool?

    func start() {
        wifi.pathUpdateHandler = { [weak self] path in
            let up = path.status == .satisfied
            Task { @MainActor in
                self?.hasWifi = up
                self?.update()
            }
        }
        cellular.pathUpdateHandler = { [weak self] path in
            let up = path.status == .satisfied
            Task { @MainActor in
                self?.hasCellular = up
                self?.update()
            }
        }
        wifi.start(queue: .main)
        cellular.start(queue: .main)
    }

    private func update() {
        // Until both have reported, a missing one would look like cellular only or offline.
        guard let hasWifi, let hasCellular else { return }
        let new = NetworkLinks(wifi: hasWifi, cellular: hasCellular)
        guard new != links else { return }
        let old = links
        links = new
        onChange?(old, new)
    }
}
