// Haptics.swift
// Thin wrappers around UIKit haptic generators.
// All methods are fire-and-forget and safe to call on the main thread.

import UIKit

enum Haptics {
    /// Two quick medium impacts ~0.12 s apart — signals recording has started.
    static func recordStart() {
        let gen = UIImpactFeedbackGenerator(style: .medium)
        gen.prepare()
        gen.impactOccurred()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            gen.impactOccurred()
        }
    }

    /// One heavy impact — signals recording has stopped.
    static func recordStop() {
        let gen = UIImpactFeedbackGenerator(style: .heavy)
        gen.prepare()
        gen.impactOccurred()
    }

    /// Light impact reserved for Phase 2 bookmarking. Stub is fine.
    static func bookmark() {
        let gen = UIImpactFeedbackGenerator(style: .light)
        gen.prepare()
        gen.impactOccurred()
    }
}
