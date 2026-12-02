import CTouch
import Foundation
import os
import TouchDeckCore

/// Bridges MultitouchSupport.framework frames to the main thread.
///
/// The framework's callback has no context pointer and runs on its own thread, so this
/// is a singleton. Frames are only forwarded while `listening` is true.
final class Multitouch {
    static let shared = Multitouch()

    /// Called on the main thread with every frame while listening.
    var onFrame: (([TouchSample]) -> Void)?

    private let listeningLock = OSAllocatedUnfairLock(initialState: false)
    private let touchSeenLock = OSAllocatedUnfairLock(initialState: false)
    private let contactLock = OSAllocatedUnfairLock(initialState: TrackpadContact())
    fileprivate var devices: [MTDeviceRef] = []
    private var deviceList: CFMutableArray?  // keeps the devices alive

    var listening: Bool {
        get { listeningLock.withLock { $0 } }
        set { listeningLock.withLock { $0 = newValue } }
    }

    /// At least one touch has arrived since launch: proof that the framework delivers
    /// frames to this app (shown in the setup window).
    var touchSeen: Bool { touchSeenLock.withLock { $0 } }

    /// Kept up to date from every frame, listening or not, so the event tap can read it as
    /// each pointer event arrives, and it's right even when fingers rest as the deck opens.
    var contact: TrackpadContact { contactLock.withLock { $0 } }

    /// Returns the number of multitouch devices found.
    @discardableResult
    func start() -> Int {
        guard devices.isEmpty, let list = MTDeviceCreateList()?.takeRetainedValue() else { return devices.count }
        deviceList = list
        devices = (0..<CFArrayGetCount(list)).compactMap { i in
            CFArrayGetValueAtIndex(list, i).map { MTDeviceRef(mutating: $0) }
        }
        for d in devices {
            MTRegisterContactFrameCallback(d, contactCallback)
            MTDeviceStart(d, 0)
        }
        return devices.count
    }

    fileprivate func deliver(device: MTDeviceRef?, fingers: UnsafeMutablePointer<MTFinger>?, count: Int32) {
        if count > 0, !touchSeen {
            touchSeenLock.withLock { $0 = true }
            Log.touch.notice("first touch frame received")
        }
        let deviceIndex = devices.firstIndex { $0 == device } ?? 0
        let now = ProcessInfo.processInfo.systemUptime
        contactLock.withLock { $0.frame(device: deviceIndex, fingers: Int(count), at: now) }
        guard listening else { return }
        // Fingers on different trackpads can share identifiers.
        var samples: [TouchSample] = []
        if let fingers, count > 0 {
            samples.reserveCapacity(Int(count))
            for i in 0..<Int(count) {
                let f = fingers[i]
                samples.append(TouchSample(id: deviceIndex * 10_000 + Int(f.identifier),
                                           x: Double(f.normalized.pos.x), y: Double(f.normalized.pos.y),
                                           state: Int(f.state)))
            }
        }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.listening else { return }
            self.onFrame?(samples)
        }
    }
}

private func contactCallback(device: MTDeviceRef?, fingers: UnsafeMutablePointer<MTFinger>?,
                             count: Int32, timestamp: Double, frame: Int32) -> Int32 {
    Multitouch.shared.deliver(device: device, fingers: fingers, count: count)
    return 0
}
