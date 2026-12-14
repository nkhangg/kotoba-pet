import CoreGraphics
import Testing
@testable import KotobaCore

// The user's real layout: Mi 27 (main, left) and HP E243i (right, 73 pt lower, taller).
private let mi = CGRect(x: 0, y: 0, width: 1920, height: 1080)
private let hp = CGRect(x: 1920, y: -73, width: 1920, height: 1200)

@Test func sideBySideScreensShareADoor() {
    let layout = ScreenLayout(frames: [mi, hp])
    #expect(layout.doors(from: 0) == [Door(edge: .right, to: 1, span: 0...1080)])
    #expect(layout.doors(from: 1) == [Door(edge: .left, to: 0, span: 0...1080)])
}

@Test func stackedScreensShareTopAndBottom() {
    let top = CGRect(x: 200, y: 1080, width: 1440, height: 900)
    let layout = ScreenLayout(frames: [mi, top])
    #expect(layout.doors(from: 0) == [Door(edge: .top, to: 1, span: 200...1640)])
    #expect(layout.doors(from: 1) == [Door(edge: .bottom, to: 0, span: 200...1640)])
}

@Test func separatedOrBarelyTouchingScreensHaveNoDoor() {
    let apart = CGRect(x: 2000, y: 0, width: 1920, height: 1080)
    #expect(ScreenLayout(frames: [mi, apart]).doors(from: 0).isEmpty)
    let corner = CGRect(x: 1920, y: 1050, width: 1920, height: 1080) // shares 30 pt only
    #expect(ScreenLayout(frames: [mi, corner]).doors(from: 0).isEmpty)
}

@Test func edgeOpposites() {
    #expect(Edge.left.opposite == .right && Edge.top.opposite == .bottom)
}
