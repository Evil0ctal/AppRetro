import Foundation
import Network
import Combine
import os.log

/// Lightweight reachability monitor. Published `isReachable` reflects
/// whether we have any usable path to the internet — WiFi, cellular,
/// or wired. Views can observe this to disable network-triggering
/// actions when offline.
@MainActor
final class NetworkReachability: ObservableObject {
    @Published private(set) var isReachable: Bool = true
    @Published private(set) var isExpensive: Bool = false

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "org.evil0ctal.appretro.reachability")
    private let log = Logger(subsystem: "org.evil0ctal.appretro", category: "Reachability")

    init(startImmediately: Bool = true) {
        monitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let newReachable = path.status == .satisfied
                let newExpensive = path.isExpensive
                if newReachable != self.isReachable || newExpensive != self.isExpensive {
                    self.log.info("Path status \(String(describing: path.status), privacy: .public)")
                    self.isReachable = newReachable
                    self.isExpensive = newExpensive
                }
            }
        }
        if startImmediately {
            monitor.start(queue: queue)
        }
    }

    deinit {
        monitor.cancel()
    }
}
