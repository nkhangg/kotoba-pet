import Foundation
import KotobaCore

/// User preferences in UserDefaults. Defaults follow the spec.
final class AppSettings {
    private let defaults = UserDefaults.standard

    var displayMode: DisplayMode {
        get { DisplayMode(rawValue: defaults.string(forKey: "displayMode") ?? "") ?? .bottomEdge }
        set { defaults.set(newValue.rawValue, forKey: "displayMode") }
    }

    /// Skin ids of the cats shown (walking modes: all; corner: the first). Never empty.
    var enabledCats: [String] {
        get {
            if let ids = defaults.stringArray(forKey: "enabledCats"), !ids.isEmpty { return ids }
            return [defaults.string(forKey: "catBreed") ?? "orange"] // migrate the single-cat setting
        }
        set { defaults.set(newValue.isEmpty ? ["orange"] : newValue, forKey: "enabledCats") }
    }

    /// Skin ids of cats the user put to sleep (profile › Ngủ). Default: none, all roam free.
    var restingCats: Set<String> {
        get { Set(defaults.stringArray(forKey: "restingCats") ?? []) }
        set { defaults.set(newValue.sorted(), forKey: "restingCats") }
    }

    /// Spaced review: new words a day per set. Default 20.
    var newPerDay: Int {
        get { defaults.object(forKey: "newPerDay") as? Int ?? 20 }
        set { defaults.set(newValue, forKey: "newPerDay") }
    }

    /// Signs show only the word for this long, then its reading and meaning (0: right away). Default 5 s.
    var revealDelay: TimeInterval {
        get { defaults.object(forKey: "revealDelay") as? Double ?? 5 }
        set { defaults.set(newValue, forKey: "revealDelay") }
    }

    /// Which cat interactions happen (Settings › Mèo). Default: all.
    var enabledInteractions: Set<Interaction> {
        get {
            guard let raw = defaults.stringArray(forKey: "enabledInteractions") else { return Set(Interaction.allCases) }
            return Set(raw.compactMap(Interaction.init(rawValue:)))
        }
        set { defaults.set(newValue.map(\.rawValue).sorted(), forKey: "enabledInteractions") }
    }

    /// "Quấn chủ": about half of the legs head for the mouse cursor.
    var followCursor: Bool {
        get { defaults.object(forKey: "followCursor") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "followCursor") }
    }

    /// Walking modes: cats walk across all connected screens.
    var crossScreens: Bool {
        get { defaults.object(forKey: "crossScreens") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "crossScreens") }
    }

    var interval: TimeInterval {
        get { let v = defaults.double(forKey: "interval"); return v > 0 ? v : 60 }
        set { defaults.set(newValue, forKey: "interval") }
    }

    var order: OrderMode {
        get { OrderMode(rawValue: defaults.string(forKey: "order") ?? "") ?? .random }
        set { defaults.set(newValue.rawValue, forKey: "order") }
    }

    var hideKnown: Bool {
        get { defaults.object(forKey: "hideKnown") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "hideKnown") }
    }

    var autoSpeak: Bool {
        get { defaults.bool(forKey: "autoSpeak") }
        set { defaults.set(newValue, forKey: "autoSpeak") }
    }

    /// Cats sometimes ask about the word that just left their sign.
    var quizEnabled: Bool {
        get { defaults.object(forKey: "quizEnabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "quizEnabled") }
    }

    /// Chance per word change that the cat asks instead. Default 15 %.
    var quizChance: Double {
        get { defaults.object(forKey: "quizChance") as? Double ?? 0.15 }
        set { defaults.set(newValue, forKey: "quizChance") }
    }

    /// A short sound when a cat starts asking.
    /// Cats now and then say something in a speech bubble.
    var chatter: Bool {
        get { defaults.object(forKey: "chatter") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "chatter") }
    }

    var quizSound: Bool {
        get { defaults.object(forKey: "quizSound") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "quizSound") }
    }

    /// Seconds the cat waits for an answer. Default 30.
    var quizTimeout: TimeInterval {
        get { let v = defaults.double(forKey: "quizTimeout"); return v > 0 ? v : 30 }
        set { defaults.set(newValue, forKey: "quizTimeout") }
    }

    /// Opacity of the dark glass behind the card (0 = fully clear). Default 0.3.
    var backgroundOpacity: Double {
        get { defaults.object(forKey: "backgroundOpacity") as? Double ?? 0.3 }
        set { defaults.set(newValue, forKey: "backgroundOpacity") }
    }

    var panelVisible: Bool {
        get { defaults.object(forKey: "panelVisible") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "panelVisible") }
    }

    var panelOrigin: CGPoint? {
        get {
            guard let a = defaults.array(forKey: "panelOrigin") as? [Double], a.count == 2 else { return nil }
            return CGPoint(x: a[0], y: a[1])
        }
        set {
            if let p = newValue {
                defaults.set([Double(p.x), Double(p.y)], forKey: "panelOrigin")
            } else {
                defaults.removeObject(forKey: "panelOrigin")
            }
        }
    }
}
