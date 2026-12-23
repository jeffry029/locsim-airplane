import CryptoKit
import Foundation
import LocSimCore

/// LocSim's end of a tunnel owned by the WireGuard app. A free signature may not create a VPN, but
/// it may answer one: this peer listens on 127.0.0.1 and sends LocSim's packets back with source
/// and destination swapped, as LocSimTunnel does in the full version.
enum WireGuardLoopback {
    private static let port: UInt16 = 51820
    // Fixed, so LocSim can open the handshake itself after it was closed and opened again.
    private static let clientPort: UInt16 = 51821

    /// Both ends live on this iPhone, so LocSim makes both keys.
    private struct Keys: Codable {
        var own: Data
        var client: Data
    }

    private static var folder: URL { URL.applicationSupportDirectory.appending(path: "WireGuard", directoryHint: .isDirectory) }

    // Kept: new keys would make the tunnel already imported into WireGuard useless.
    private static func keys() throws -> Keys {
        let file = folder.appending(path: "keys.json")
        if FileManager.default.fileExists(atPath: file.path) {
            // A file that cannot be read right now must not be replaced.
            return try JSONDecoder().decode(Keys.self, from: Data(contentsOf: file))
        }
        let keys = Keys(own: Curve25519.KeyAgreement.PrivateKey().rawRepresentation,
                        client: Curve25519.KeyAgreement.PrivateKey().rawRepresentation)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(keys).write(
            to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        return keys
    }

    private static func publicKey(_ key: Data) throws -> Data {
        try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: key).publicKey.rawRepresentation
    }

    /// The tunnel for the WireGuard app. Only the peer address is routed, so all other traffic of
    /// the iPhone stays outside.
    static func configuration() throws -> String {
        let keys = try keys()
        return """
        [Interface]
        PrivateKey = \(keys.client.base64EncodedString())
        Address = \(TunnelAddress.device)/32
        ListenPort = \(clientPort)
        MTU = 1280

        [Peer]
        PublicKey = \(try publicKey(keys.own).base64EncodedString())
        AllowedIPs = \(TunnelAddress.peer)/32
        Endpoint = 127.0.0.1:\(port)

        """
    }

    /// A file for the share sheet; WireGuard names the tunnel after it.
    static func configurationFile() throws -> URL {
        let file = FileManager.default.temporaryDirectory.appending(path: "LocSim.conf")
        try Data(configuration().utf8).write(to: file, options: [.atomic, .completeFileProtection])
        return file
    }

    static func start() throws {
        let keys = try keys()
        let client = try publicKey(keys.client)
        guard wgloopback_start(hex(keys.own), hex(client), port, clientPort) == 0 else {
            throw DeviceError(.localTunnel, "WireGuard peer: port \(port) not available")
        }
    }

    static func stop() { wgloopback_stop() }

    /// WireGuard has completed a handshake with the running peer.
    static var isConnected: Bool { wgloopback_connected() == 1 }
    static var packets: UInt64 { wgloopback_packets() }

    private static func hex(_ data: Data) -> String { data.map { String(format: "%02x", $0) }.joined() }
}
