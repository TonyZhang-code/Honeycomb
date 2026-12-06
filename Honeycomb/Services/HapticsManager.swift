import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Thin wrapper over UIKit feedback generators, so the rest of the game can
/// ask for "a landing thump" without knowing about UIKit.
@MainActor
public final class HapticsManager {

    public static let shared = HapticsManager()

    public var isEnabled: Bool {
        get { !UserDefaults.standard.bool(forKey: "honeycomb.haptics.muted") }
        set { UserDefaults.standard.set(!newValue, forKey: "honeycomb.haptics.muted") }
    }

    #if canImport(UIKit)
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let medium = UIImpactFeedbackGenerator(style: .medium)
    private let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private let notice = UINotificationFeedbackGenerator()
    #endif

    private init() {}

    public func prepare() {
        #if canImport(UIKit)
        light.prepare()
        medium.prepare()
        rigid.prepare()
        #endif
    }

    public func blockLanded() {
        guard isEnabled else { return }
        #if canImport(UIKit)
        light.impactOccurred(intensity: 0.6)
        #endif
    }

    public func rotated() {
        guard isEnabled else { return }
        #if canImport(UIKit)
        rigid.impactOccurred(intensity: 0.35)
        #endif
    }

    public func cleared(combo: Int) {
        guard isEnabled else { return }
        #if canImport(UIKit)
        let intensity = min(1.0, 0.5 + Double(combo) * 0.15)
        medium.impactOccurred(intensity: intensity)
        #endif
    }

    public func levelCompleted() {
        guard isEnabled else { return }
        #if canImport(UIKit)
        notice.notificationOccurred(.success)
        #endif
    }

    public func gameOver() {
        guard isEnabled else { return }
        #if canImport(UIKit)
        notice.notificationOccurred(.error)
        #endif
    }
}
