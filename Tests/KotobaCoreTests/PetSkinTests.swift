import Testing
@testable import KotobaCore

@Test func catalogFindsSheetsInKnownOrderThenAlphabetical() {
    let files = ["cat-white.png", "Info.plist", "cat-xam.png", "cat-orange.png", "cat-black.png", "cat-.png", "dog-a.png"]
    #expect(PetSkin.catalog(fileNames: files).map(\.id) == ["orange", "black", "white", "xam"])
}

@Test func skinNames() {
    #expect(PetSkin(id: "orange").name == "Mèo cam")
    #expect(PetSkin(id: "black").name == "Mèo đen")
    #expect(PetSkin(id: "white").name == "Mèo trắng")
    #expect(PetSkin(id: "xam").name == "Mèo xam")
    #expect(PetSkin(id: "xam").resourceName == "cat-xam")
}

@Test func blueGrayHasAVietnameseNameAndComesAfterTheOriginals() {
    #expect(PetSkin(id: "blue-gray").name == "Mèo xanh xám")
    let files = ["cat-blue-gray.png", "cat-white.png", "cat-orange.png", "cat-black.png", "cat-xam.png"]
    #expect(PetSkin.catalog(fileNames: files).map(\.id) == ["orange", "black", "white", "blue-gray", "xam"])
}

@Test func cowCatHasAVietnameseName() {
    #expect(PetSkin(id: "cow").name == "Mèo bò sữa")
    let files = ["cat-cow.png", "cat-blue-gray.png", "cat-orange.png"]
    #expect(PetSkin.catalog(fileNames: files).map(\.id) == ["orange", "blue-gray", "cow"])
}

@Test func newCoatsHaveVietnameseNamesAndComeAfterTheOriginals() {
    #expect(PetSkin(id: "siamese").name == "Mèo Xiêm")
    #expect(PetSkin(id: "calico").name == "Mèo tam thể")
    #expect(PetSkin(id: "british").name == "Mèo Anh lông ngắn")
    let files = ["cat-tabby.png", "cat-cream.png", "cat-white.png", "cat-zebra.png"]
    #expect(PetSkin.catalog(fileNames: files).map(\.id) == ["white", "cream", "tabby", "zebra"])
}
