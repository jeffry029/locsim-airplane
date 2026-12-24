import CoreLocation
import Foundation

/// The real position of the iPhone, for the time after a Clear. iOS then goes on reporting the last
/// place it was sent until it finds a new position, which without Wi-Fi and indoors can take
/// minutes. So the position from before the simulation is remembered, only in memory, and sent last.
/// Only distances reach the log, never a position.
@MainActor
final class RealLocation: NSObject, @preconcurrency CLLocationManagerDelegate {
    private static let limit: Duration = .seconds(60)
    /// Good enough to stop asking, in meters.
    private static let precise: CLLocationAccuracy = 30

    private let manager = CLLocationManager()
    private var place: CLLocation?
    private var startedAt = Date()
    private var timeout: Task<Void, Never>?
    /// The last position that was not simulated, since LocSim was started.
    private(set) var last: CLLocationCoordinate2D?
    /// After a Clear, until iOS reports a position that is not simulated.
    private(set) var isWaiting = false {
        didSet { if isWaiting != oldValue { waitingChanged?(isWaiting) } }
    }
    var waitingChanged: ((Bool) -> Void)?
    /// A position that is not simulated arrived.
    var found: ((CLLocationCoordinate2D) -> Void)?
    var log: ((String) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    /// The simulation of `place`, a GPS position, was cleared.
    func cleared(_ place: CLLocationCoordinate2D) {
        self.place = CLLocation(latitude: place.latitude, longitude: place.longitude)
        guard find() else { return }
        isWaiting = true
    }

    /// Asks iOS for the position for a while; never for the permission.
    @discardableResult
    func find() -> Bool {
        guard [.authorizedWhenInUse, .authorizedAlways].contains(manager.authorizationStatus) else { return false }
        pause()
        startedAt = Date()
        manager.startUpdatingLocation()
        timeout = Task { [weak self] in
            try? await Task.sleep(for: Self.limit)
            guard !Task.isCancelled, let self else { return }
            if isWaiting { log?("real location: none found in time") }
            pause()
        }
        return true
    }

    /// A new simulation begins.
    func stop() {
        pause()
        place = nil
        isWaiting = false
    }

    private func pause() {
        timeout?.cancel()
        timeout = nil
        manager.stopUpdatingLocation()
    }

    static func describe(_ fix: CLLocation, from place: CLLocation?) -> String {
        let simulated = fix.sourceInformation.map { $0.isSimulatedBySoftware ? "yes" : "no" } ?? "unknown"
        let distance = place.map { "\(Int(fix.distance(from: $0))) m from the simulated place, " } ?? ""
        return "simulated \(simulated), \(distance)"
            + "accuracy \(Int(fix.horizontalAccuracy)) m, age \(Int(-fix.timestamp.timeIntervalSinceNow)) s"
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // Late delivery after a Set or the time limit.
        guard timeout != nil, let fix = locations.last else { return }
        log?("real location: " + Self.describe(fix, from: place))
        guard fix.horizontalAccuracy >= 0, fix.sourceInformation?.isSimulatedBySoftware != true else { return }
        last = fix.coordinate
        if isWaiting { log?("real location: back after \(Int(Date().timeIntervalSince(startedAt))) s") }
        isWaiting = false
        place = nil
        // A first rough fix is often a hundred meters off; better ones follow.
        if fix.horizontalAccuracy <= Self.precise { pause() }
        found?(fix.coordinate)
    }

    // iOS has no position right now; updates go on.
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}
