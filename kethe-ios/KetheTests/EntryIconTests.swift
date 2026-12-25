import UIKit
import Testing
@testable import Kethe

struct EntryIconTests {
    @MainActor @Test func catalogImage() async throws {
        let svg = #"<svg viewBox="0 0 24 24"><path d="M7 3v8m3-8v8M5 7h7m-3 4v10M17 3v18m0-18c3 2 3 7 0 9" fill="none" stroke="currentColor" stroke-width="2"/></svg>"#
        let renderer = EntryIconRenderer.shared
        let image = try #require(await renderer.image(for: svg))
        #expect(image.size.width == 26)
        let cached = await renderer.image(for: svg)
        #expect(cached === image)
        let invalid = await renderer.image(for: "invalid")
        #expect(invalid == nil)
    }
}
