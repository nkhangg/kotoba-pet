import Testing
@testable import KotobaCore

@Test func catalogFindsSheetsInKnownOrderThenAlphabetical() {
    let files = ["cat-white.png", "Info.plist", "cat-xam.png", "cat-orange.png", "cat-black.png", "cat-.png", "dog-a.png"]
    #expect(CatSkin.catalog(fileNames: files).map(\.id) == ["orange", "black", "white", "xam"])
}

@Test func skinNames() {
    #expect(CatSkin(id: "orange").name == "Mèo cam")
    #expect(CatSkin(id: "black").name == "Mèo đen")
    #expect(CatSkin(id: "white").name == "Mèo trắng")
    #expect(CatSkin(id: "xam").name == "Mèo xam")
    #expect(CatSkin(id: "xam").resourceName == "cat-xam")
}

@Test func blueGrayHasAVietnameseNameAndComesAfterTheOriginals() {
    #expect(CatSkin(id: "blue-gray").name == "Mèo xanh xám")
    let files = ["cat-blue-gray.png", "cat-white.png", "cat-orange.png", "cat-black.png", "cat-xam.png"]
    #expect(CatSkin.catalog(fileNames: files).map(\.id) == ["orange", "black", "white", "blue-gray", "xam"])
}
