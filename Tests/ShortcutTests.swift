import Carbon
import CoreGraphics

@main
enum ShortcutTests {
    static func main() {
        let standard = ShortcutBinding.parse("Control + Shift")!
        var gesture = ShortcutGesture(required: standard.modifiers)
        let steady: [UInt32] = [1, 2]
        for original: CGEventFlags in [.maskControl, .maskShift] {
            let other = standard.modifiers.subtracting(original)
            precondition(!gesture.observe(original, activity: steady))
            precondition(!gesture.observe(standard.modifiers, activity: steady))
            precondition(!gesture.observe(other, activity: steady))
            precondition(gesture.observe([], activity: steady))
            precondition(!gesture.observe([], activity: steady))
        }

        let alternate = ShortcutBinding.parse("control+option")!
        var custom = ShortcutGesture(required: alternate.modifiers)
        precondition(!custom.observe(.maskControl, activity: steady))
        precondition(!custom.observe(standard.modifiers, activity: steady))
        precondition(!custom.observe([], activity: steady))
        precondition(!custom.observe(alternate.modifiers, activity: steady))
        precondition(custom.observe([], activity: steady))
        precondition(!custom.observe(alternate.modifiers, activity: steady))
        custom.interrupt()
        precondition(!custom.observe([], activity: steady))

        let keyed = ShortcutBinding.parse("control+option+m")!
        precondition(keyed.matches(key: Int64(kVK_ANSI_M), flags: alternate.modifiers, repeatEvent: false))
        precondition(!keyed.matches(key: Int64(kVK_ANSI_M), flags: alternate.modifiers, repeatEvent: true))
        precondition(!keyed.matches(key: Int64(kVK_ANSI_M), flags: standard.modifiers, repeatEvent: false))
        precondition(!keyed.matches(key: Int64(kVK_ANSI_A), flags: alternate.modifiers, repeatEvent: false))
        for invalid in ["", "control++shift", "shift+shift", "m", "control+unknown", "control+m+shift"] {
            precondition(ShortcutBinding.parse(invalid) == nil)
        }
        print("Default, custom, and invalid shortcut checks passed.")
    }
}
