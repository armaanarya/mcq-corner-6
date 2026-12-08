import Carbon
import CoreGraphics
import Foundation

struct ShortcutGesture {
    let required: CGEventFlags
    private var other: CGEventFlags { ShortcutBinding.all.subtracting(required) }

    init(required: CGEventFlags) { self.required = required }

    private var held: CGEventFlags = []
    private var activityAtStart: [UInt32] = []
    private var formedChord = false
    private var cancelled = false

    var isTracking: Bool { !held.isEmpty }

    mutating func observe(_ flags: CGEventFlags, activity: [UInt32]) -> Bool {
        let previous = held
        held = flags.intersection(required)
        if !held.isEmpty {
            if previous.isEmpty {
                activityAtStart = activity
                formedChord = false
                cancelled = false
            }
            if !flags.intersection(other).isEmpty || activity != activityAtStart {
                cancelled = true
            }
            if held == required { formedChord = true }
            return false
        }
        let fire = !previous.isEmpty && formedChord && !cancelled &&
            flags.intersection(other).isEmpty && activity == activityAtStart
        formedChord = false
        cancelled = false
        activityAtStart.removeAll(keepingCapacity: true)
        return fire
    }

    mutating func interrupt() {
        if isTracking { cancelled = true }
    }

    mutating func synchronize(_ flags: CGEventFlags) {
        held = flags.intersection(required)
        formedChord = false
        cancelled = !held.isEmpty
    }
}

final class ShortcutListener {
    private static let state = CGEventSourceStateID.combinedSessionState
    private static let activityTypes: [CGEventType] = [
        .keyDown, .keyUp, .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp,
        .otherMouseDown, .otherMouseUp, .scrollWheel
    ]

    private let binding: ShortcutBinding
    private var gesture: ShortcutGesture
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var timer: Timer?
    private var lastModifierEvent: UInt64 = 0
    private let action: @MainActor () -> Void

    init(binding: ShortcutBinding, action: @escaping @MainActor () -> Void) {
        self.binding = binding
        self.action = action
        gesture = ShortcutGesture(required: binding.modifiers)
    }

    var isRunning: Bool {
        if let tap, CGEvent.tapIsEnabled(tap: tap) { return true }
        return timer?.isValid == true
    }

    func start() -> Bool {
        guard CGPreflightListenEventAccess() else {
            stop()
            return false
        }
        if isRunning { return true }

        gesture.synchronize(CGEventSource.flagsState(Self.state))
        installListener()
        if binding.keyCode != nil { return isRunning }
        let sample = Timer(timeInterval: 0.02, repeats: true) { [weak self] _ in self?.poll() }
        RunLoop.main.add(sample, forMode: .common)
        timer = sample
        return true
    }

    func stop() {
        timer?.invalidate()
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        timer = nil
        source = nil
        tap = nil
        lastModifierEvent = 0
        gesture = ShortcutGesture(required: binding.modifiers)
    }

    private func installListener() {
        let types = [.flagsChanged] + Self.activityTypes
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
            eventsOfInterest: mask,
            callback: { _, type, event, context in
                if let context {
                    let listener = Unmanaged<ShortcutListener>.fromOpaque(context).takeUnretainedValue()
                    listener.receive(type, event: event)
                }
                return Unmanaged.passUnretained(event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ), let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        else { return }

        tap = port
        source = runLoopSource
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
    }

    private func receive(_ type: CGEventType, event: CGEvent) {
        if binding.keyCode != nil, type != .tapDisabledByTimeout, type != .tapDisabledByUserInput {
            guard type == .keyDown, !IsSecureEventInputEnabled(),
                  binding.matches(key: event.getIntegerValueField(.keyboardEventKeycode),
                                  flags: event.flags,
                                  repeatEvent: event.getIntegerValueField(.keyboardEventAutorepeat) != 0),
                  CGPreflightListenEventAccess() else { return }
            DispatchQueue.main.async { [action] in action() }
            return
        }

        switch type {
        case .flagsChanged:
            lastModifierEvent = DispatchTime.now().uptimeNanoseconds
            evaluate(event.flags)
        case .tapDisabledByUserInput, .tapDisabledByTimeout:
            gesture.synchronize(CGEventSource.flagsState(Self.state))
            if let tap, CGPreflightListenEventAccess() { CGEvent.tapEnable(tap: tap, enable: true) }
        default:
            gesture.interrupt()
        }
    }

    private func poll() {
        if DispatchTime.now().uptimeNanoseconds - lastModifierEvent > 40_000_000 {
            evaluate(CGEventSource.flagsState(Self.state))
        }
    }

    private func evaluate(_ flags: CGEventFlags) {
        if IsSecureEventInputEnabled() {
            gesture.synchronize(flags)
            return
        }
        guard gesture.isTracking || !flags.intersection(binding.modifiers).isEmpty else { return }
        // Only counts are needed to reject chords that include keys or mouse buttons.
        let counts = Self.activityTypes.map { CGEventSource.counterForEventType(Self.state, eventType: $0) }
        guard gesture.observe(flags, activity: counts), CGPreflightListenEventAccess() else { return }
        DispatchQueue.main.async { [action] in action() }
    }
}
