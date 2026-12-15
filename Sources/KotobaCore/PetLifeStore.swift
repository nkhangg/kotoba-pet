import Foundation

public struct PetLifeData: Codable, Equatable, Sendable {
    /// Food id → how many are in the shared bag.
    public var inventory: [String: Int]
    /// Skin id → that cat's fullness.
    public var cats: [String: PetNeeds]
    /// Items placed on screen.
    public var items: [Item]

    public init(inventory: [String: Int] = [:], cats: [String: PetNeeds] = [:], items: [Item] = []) {
        self.inventory = inventory
        self.cats = cats
        self.items = items
    }

    private enum CodingKeys: String, CodingKey { case inventory, cats, items }

    /// Older files have no `items`.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        inventory = try c.decodeIfPresent([String: Int].self, forKey: .inventory) ?? [:]
        cats = try c.decodeIfPresent([String: PetNeeds].self, forKey: .cats) ?? [:]
        items = try c.decodeIfPresent([Item].self, forKey: .items) ?? []
    }
}

/// The shared food bag and every cat's fullness, persisted as JSON. Every mutation saves immediately.
public final class PetLifeStore {
    public let fileURL: URL
    public private(set) var data: PetLifeData

    public init(fileURL: URL, now: Date = Date()) {
        self.fileURL = fileURL
        guard let raw = try? Data(contentsOf: fileURL) else {
            data = PetLifeData()
            return
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode(PetLifeData.self, from: raw) {
            data = decoded
        } else {
            let backup = fileURL.deletingLastPathComponent()
                .appendingPathComponent("pet-life.corrupt-\(Int(now.timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: fileURL, to: backup)
            data = PetLifeData()
        }
    }

    public var items: [Item] { data.items }

    public func setItems(_ items: [Item]) {
        data.items = items
        persist()
    }

    public func count(_ foodID: String) -> Int { data.inventory[foodID] ?? 0 }

    public func add(_ food: Food) {
        data.inventory[food.id, default: 0] += 1
        persist()
    }

    /// Removes one from the bag; false when there is none.
    @discardableResult
    public func take(_ food: Food) -> Bool {
        guard count(food.id) > 0 else { return false }
        data.inventory[food.id] = count(food.id) - 1
        persist()
        return true
    }

    /// A cat seen for the first time starts at the default fullness, stored from now on.
    public func needs(for catID: String, now: Date) -> PetNeeds {
        if let needs = data.cats[catID] { return needs }
        let fresh = PetNeeds(at: now)
        data.cats[catID] = fresh
        persist()
        return fresh
    }

    public func setNeeds(_ needs: PetNeeds, for catID: String) {
        data.cats[catID] = needs
        persist()
    }

    public func save() throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(data).write(to: fileURL, options: .atomic)
    }

    private func persist() { try? save() }
}
