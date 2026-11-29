import AppKit
import Testing
@testable import FeedbackKit

/// ウインドウの大きさの記録と、置く場所
struct WindowPlacementTests {
    @Test func 大きさは覚えていなければnil() {
        #expect(WindowSizeStore(defaults: ClientIDStoreTests.makeDefaults()).load() == nil)
    }

    @Test func 大きさを覚えて読み直せる() {
        let defaults = ClientIDStoreTests.makeDefaults()
        WindowSizeStore(defaults: defaults).save(NSSize(width: 700, height: 900))
        // 別に作り直しても（アプリを起動し直しても）同じ大きさを読める
        #expect(WindowSizeStore(defaults: defaults).load() == NSSize(width: 700, height: 900))
    }

    @Test func 形の違う記録は使わない() {
        let defaults = ClientIDStoreTests.makeDefaults()
        defaults.set([0.0, 900.0], forKey: WindowSizeStore.key)
        #expect(WindowSizeStore(defaults: defaults).load() == nil)
        defaults.set("700x900", forKey: WindowSizeStore.key)
        #expect(WindowSizeStore(defaults: defaults).load() == nil)
    }

    @Test func 前の版の記録から大きさだけを引き継いで消す() {
        let defaults = ClientIDStoreTests.makeDefaults()
        // v0.1.3 までの記録（x y 幅 高さ 画面の x y 幅 高さ）
        defaults.set("614 216 640 820 0 0 1920 1055 ", forKey: WindowSizeStore.legacyKey)
        let store = WindowSizeStore(defaults: defaults)
        #expect(store.load() == NSSize(width: 640, height: 820))
        #expect(defaults.string(forKey: WindowSizeStore.legacyKey) == nil)
        // 引き継いだ大きさは新しい記録として残る
        #expect(defaults.array(forKey: WindowSizeStore.key) as? [Double] == [640, 820])
        #expect(store.load() == NSSize(width: 640, height: 820))
    }

    @Test func 前の版の記録が壊れていたら消すだけ() {
        let defaults = ClientIDStoreTests.makeDefaults()
        defaults.set("壊れた記録", forKey: WindowSizeStore.legacyKey)
        #expect(WindowSizeStore(defaults: defaults).load() == nil)
        #expect(defaults.string(forKey: WindowSizeStore.legacyKey) == nil)
    }

    @Test func 画面の使える範囲の真ん中に置く() {
        // メニューバーと Dock を除いた範囲（左下が原点）
        let visible = NSRect(x: 0, y: 80, width: 1920, height: 1000)
        let frame = WindowPlacement.centeredFrame(size: NSSize(width: 560, height: 788), in: visible)
        #expect(frame == NSRect(x: 680, y: 186, width: 560, height: 788))
        #expect(frame.midX == visible.midX)
        #expect(frame.midY == visible.midY)
    }

    @Test func 二枚目の画面にも真ん中に置く() {
        // 主な画面の右にある画面
        let visible = NSRect(x: 1920, y: 0, width: 1440, height: 875)
        let frame = WindowPlacement.centeredFrame(size: NSSize(width: 560, height: 788), in: visible)
        #expect(visible.contains(frame))
        #expect(frame.midX == visible.midX)
    }

    @Test func 画面より大きければ収まるように縮める() {
        let visible = NSRect(x: 0, y: 0, width: 1280, height: 700)
        let frame = WindowPlacement.centeredFrame(size: NSSize(width: 1600, height: 1200), in: visible)
        #expect(frame == visible)
    }
}
