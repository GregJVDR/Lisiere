import Foundation

/// Exécute les écritures lentes (Bluetooth, DDC) hors de la file tactile en ne gardant que la
/// dernière valeur demandée : le curseur ne prend jamais de retard sur le doigt.
final class LatestValueWriter {
    private let queue: DispatchQueue
    private let lock = NSLock()
    private var pending: (() -> Void)?
    private var isScheduled = false

    init(queue: DispatchQueue) { self.queue = queue }

    func submit(_ write: @escaping () -> Void) {
        lock.lock()
        pending = write
        let mustSchedule = !isScheduled
        isScheduled = true
        lock.unlock()
        if mustSchedule { queue.async { self.drain() } }
    }

    private func drain() {
        while true {
            lock.lock()
            guard let write = pending else {
                isScheduled = false
                lock.unlock()
                return
            }
            pending = nil
            lock.unlock()
            write()
        }
    }
}
