import AppKit
import SwiftUI

struct KeyboardEventMonitor: NSViewRepresentable {
    let handleEvent: (KeyboardEvent) -> Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(handleEvent: handleEvent)
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        context.coordinator.installMonitor()
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.handleEvent = handleEvent
        context.coordinator.installMonitor()
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.removeMonitor()
    }

    final class Coordinator {
        var handleEvent: (KeyboardEvent) -> Bool
        private var monitor: Any?

        init(handleEvent: @escaping (KeyboardEvent) -> Bool) {
            self.handleEvent = handleEvent
        }

        func installMonitor() {
            guard monitor == nil else {
                return
            }

            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self else {
                    return event
                }

                return self.handleEvent(KeyboardEvent(nsEvent: event)) ? nil : event
            }
        }

        func removeMonitor() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }

        deinit {
            removeMonitor()
        }
    }
}
