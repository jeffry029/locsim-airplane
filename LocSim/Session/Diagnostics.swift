import Foundation

/// Off unless LocSim is started from a Mac with LOCSIM_DIAG=1 (devicectl device process launch
/// --console): the log also goes to that console, and the pairing check runs at the start.
enum Diagnostics {
    static let isOn = ProcessInfo.processInfo.environment["LOCSIM_DIAG"] == "1"

    // Not the log of idevice: at the debug level it prints the private key of the pairing file.
    static func echo(_ line: @autoclosure () -> String) {
        guard isOn else { return }
let text = "[LocSim] \(Date().formatted(.iso8601.time(includingFractionalSeconds: true))) \(line())\n"
        // Not FileHandle: LocSim must go on when the Mac has closed the console.
        signal(SIGPIPE, SIG_IGN)
        _ = text.withCString { write(STDERR_FILENO, $0, strlen($0)) }
    }
}
