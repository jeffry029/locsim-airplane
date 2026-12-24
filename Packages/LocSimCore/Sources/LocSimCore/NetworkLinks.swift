/// Which networks the device is on, as far as the pairing service cares. iOS refuses connections to
/// it while cellular is the only network. With Wi-Fi, and also with no network at all (Airplane
/// Mode), it accepts them; measured on iOS 27.3.
public struct NetworkLinks: Equatable, Sendable {
    public let wifi: Bool
    public let cellular: Bool

    public init(wifi: Bool, cellular: Bool) {
        self.wifi = wifi
        self.cellular = cellular
    }

    /// The state in which no new connection can be made.
    public var cellularOnly: Bool { cellular && !wifi }
    public var offline: Bool { !cellular && !wifi }

    /// A connection refused on cellular is worth another try: Airplane Mode or Wi-Fi came on.
    public static func allowsRetry(from old: NetworkLinks, to new: NetworkLinks) -> Bool {
        old.cellularOnly && !new.cellularOnly
    }
}
