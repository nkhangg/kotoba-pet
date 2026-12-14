import Foundation
import Observation
import KotobaCore

/// Observed state of one cat: its word, timer and mood. Slot i ↔ WordDealer slot i.
@Observable
final class CatSlotModel {
    let slot: Int
    var skin: CatSkin
    private(set) var word: VocabWord?
    private(set) var isKnown = false
    private(set) var positionText = ""
    private(set) var remainingText = ""
    private(set) var petState: PetState = .idle
    private(set) var petStateSince = Date()
    /// Random idle activity (lick, nap, eat…) while resting; nil = default sit.
    private(set) var activityClip: CatClip?
    private(set) var wordChangeID = 0

    init(slot: Int, skin: CatSkin) {
        self.slot = slot
        self.skin = skin
    }

    func wordChanged() { wordChangeID += 1 }

    func apply(word: VocabWord?, isKnown: Bool, position: String, remaining: String,
               petState: PetState, petStateSince: Date, activity: CatClip?) {
        set(\.word, word)
        set(\.isKnown, isKnown)
        set(\.positionText, position)
        set(\.remainingText, remaining)
        set(\.petState, petState)
        set(\.petStateSince, petStateSince)
        set(\.activityClip, activity)
    }

    /// Assign only on change, so SwiftUI isn't invalidated 4×/s for nothing.
    private func set<T: Equatable>(_ keyPath: ReferenceWritableKeyPath<CatSlotModel, T>, _ value: T) {
        if self[keyPath: keyPath] != value { self[keyPath: keyPath] = value }
    }
}
