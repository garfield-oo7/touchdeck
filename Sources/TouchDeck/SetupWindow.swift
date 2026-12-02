import AppKit
import SwiftUI
import Observation
import TouchDeckCore

/// First-run setup: the Accessibility permission plus a live trackpad check.
final class SetupWindowController {
    private var window: NSWindow?
    private let permissions: Permissions
    private let tapRunning: () -> Bool

    init(permissions: Permissions, tapRunning: @escaping () -> Bool) {
        self.permissions = permissions
        self.tapRunning = tapRunning
    }

    func show() {
        if window == nil {
            let view = SetupView(permissions: permissions, tapRunning: tapRunning) { [weak self] in self?.close() }
            let w = NSWindow(contentViewController: NSHostingController(rootView: view))
            w.title = "TouchDeck Setup"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        // A menu bar app has to activate itself to bring a window forward. This is the
        // setup window, not the deck; the deck never takes focus.
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func close() {
        window?.close()
    }
}

private struct SetupView: View {
    let permissions: Permissions
    let tapRunning: () -> Bool
    let done: () -> Void

    private let live = Live()

    @Observable
    final class Live {
        var touchSeen = false
        var tapIsRunning = false
        var trigger = EventTap.triggerKey
    }
    private var touchSeen: Bool { live.touchSeen }
    private var tapIsRunning: Bool { live.tapIsRunning }
    private var trigger: TriggerKey { live.trigger }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Set Up TouchDeck").font(.title2.bold())
                Text("Hold \(trigger.name) anywhere and your trackpad becomes sliders and a numpad.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let note = trigger.setupNote {
                    Text(note)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            SetupRow(icon: "accessibility", title: "Accessibility",
                     detail: tapIsRunning ? "Watching the \(trigger.name) key." :
                        "Lets TouchDeck watch the \(trigger.name) key and other keys (so shortcuts with \(trigger.name) never open the deck), block the cursor while the deck is up, and type numpad keys.",
                     isDone: permissions.accessibility && tapIsRunning) {
                Button("Open Settings") { permissions.requestAccessibility() }
            }

            SetupRow(icon: "hand.point.up.left", title: "Trackpad",
                     detail: touchSeen ? "Touches are coming through." :
                        "Touch the trackpad to check that TouchDeck can read it.",
                     isDone: touchSeen) {
                Image(systemName: "hourglass").foregroundStyle(.secondary)
            }

            HStack {
                Button("Relaunch TouchDeck") { SingleInstance.relaunch() }
                Spacer()
                Button("Done", action: done)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!(permissions.allGranted && tapIsRunning && touchSeen))
            }
        }
        .padding(24)
        .frame(width: 480)
        .task {
            // Nothing notifies permission changes; poll while the window is open.
            while !Task.isCancelled {
                permissions.refresh()
                live.tapIsRunning = tapRunning()
                live.trigger = EventTap.triggerKey
                live.touchSeen = Multitouch.shared.touchSeen
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }
}

private struct SetupRow<Action: View>: View {
    let icon: String
    let title: String
    let detail: String
    let isDone: Bool
    @ViewBuilder let action: () -> Action

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title2)
                .frame(width: 32)
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if isDone {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.green)
                    .accessibilityLabel("Done")
            } else {
                action()
            }
        }
    }
}
