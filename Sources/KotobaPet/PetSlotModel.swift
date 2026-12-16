import Foundation
import Observation
import KotobaCore

/// Observed state of one cat: its word, timer and mood. Slot i ↔ WordDealer slot i.
@Observable
final class PetSlotModel {
    let slot: Int
    var skin: PetSkin
    private(set) var word: VocabWord?
    private(set) var isKnown = false
    private(set) var positionText = ""
    private(set) var remainingText = ""
    private(set) var petState: PetState = .idle
    private(set) var petStateSince = Date()
    /// Random idle activity (lick, nap, eat…) while resting; nil = default sit.
    private(set) var activityClip: SpriteClip?
    private(set) var wordChangeID = 0
    /// The running quiz on this cat, if any, with its phase, seconds left and the dropped food.
    private(set) var quiz: Quiz?
    private(set) var quizPhase: QuizPhase?
    private(set) var quizRemaining = 0
    private(set) var quizReward: Food?
    private(set) var mood: Mood = .normal
    /// 0–100, rounded.
    private(set) var fullness = Int(PetNeeds.startFullness)
    /// Happiness (Vui) 0–100, rounded.
    private(set) var happiness = Int(PetNeeds.maxHappiness)
    /// Fullness below 30: shows the bowl bubble.
    private(set) var isHungry = false

    init(slot: Int, skin: PetSkin) {
        self.slot = slot
        self.skin = skin
    }

    func wordChanged() { wordChangeID += 1 }

    /// The sign shows the reading and meaning (they stay hidden for a few seconds: recall first).
    private(set) var meaningShown = true

    func setMeaningShown(_ shown: Bool) { set(\.meaningShown, shown) }

    func apply(word: VocabWord?, isKnown: Bool, position: String, remaining: String,
               petState: PetState, petStateSince: Date, activity: SpriteClip?) {
        set(\.word, word)
        set(\.isKnown, isKnown)
        set(\.positionText, position)
        set(\.remainingText, remaining)
        set(\.petState, petState)
        set(\.petStateSince, petStateSince)
        set(\.activityClip, activity)
    }

    func applyQuiz(_ quiz: Quiz?, phase: QuizPhase?, remaining: Int, reward: Food?) {
        set(\.quiz, quiz)
        set(\.quizPhase, phase)
        set(\.quizRemaining, remaining)
        set(\.quizReward, reward)
    }

    /// Speech bubble line (nil: quiet).
    private(set) var chatter: String?

    func setChatter(_ line: String?) { set(\.chatter, line) }

    func applyNeeds(mood: Mood, fullness: Int, happiness: Int, hungry: Bool) {
        set(\.mood, mood)
        set(\.fullness, fullness)
        set(\.happiness, happiness)
        set(\.isHungry, hungry)
    }

    /// Assign only on change, so SwiftUI isn't invalidated 4×/s for nothing.
    private func set<T: Equatable>(_ keyPath: ReferenceWritableKeyPath<PetSlotModel, T>, _ value: T) {
        if self[keyPath: keyPath] != value { self[keyPath: keyPath] = value }
    }
}
