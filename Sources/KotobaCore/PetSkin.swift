import Foundation

/// One cat = one sprite sheet `cat-<id>.png` (pack layout). Adding a sheet adds a cat.
public struct PetSkin: Hashable, Sendable, Identifiable {
    public let id: String
    public init(id: String) { self.id = id }

    private static let knownNames: [(String, String)] = [
        ("orange", "Mèo cam"), ("black", "Mèo đen"), ("white", "Mèo trắng"), ("blue-gray", "Mèo xanh xám"), ("cow", "Mèo bò sữa"),
        ("cream", "Mèo kem"), ("chocolate", "Mèo socola"), ("silver", "Mèo xám bạc"),
        ("calico", "Mèo tam thể"), ("siamese", "Mèo Xiêm"), ("tabby", "Mèo mướp"), ("british", "Mèo Anh lông ngắn"),
    ]

    public var name: String { Self.knownNames.first { $0.0 == id }?.1 ?? "Mèo \(id)" }
    public var resourceName: String { "cat-\(id)" }

    /// Skins for the given file names: known ids first (in that order), then the rest A→Z.
    public static func catalog(fileNames: [String]) -> [PetSkin] {
        let ids = fileNames.compactMap { name -> String? in
            guard name.hasPrefix("cat-"), name.hasSuffix(".png") else { return nil }
            let id = String(name.dropFirst(4).dropLast(4))
            return id.isEmpty ? nil : id
        }
        let known = knownNames.map(\.0).filter(ids.contains)
        let others = Set(ids).subtracting(known).sorted()
        return (known + others).map(PetSkin.init)
    }
}
