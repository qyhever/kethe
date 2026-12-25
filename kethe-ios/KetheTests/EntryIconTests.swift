import UIKit
import Testing
@testable import Kethe

struct EntryIconTests {
    @MainActor @Test func accountCatalogColor() async throws {
        let data = Data("""
        {"id":"1","scene":"account","iconKey":"cash","iconName":"现金","isDefault":true,
         "isEnabled":true,"color":"#20B99A","svgContent":"<svg viewBox='0 0 24 24' fill='none'><rect width='24' height='24' fill='currentColor'/></svg>"}
        """.utf8)
        let icon = try JSONDecoder().decode(BusinessIcon.self, from: data)
        let image = try #require(await EntryIconRenderer.shared.image(for: icon.coloredSVG))
        let bitmap = try #require(image.cgImage)
        let context = try #require(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8,
                                            bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(bitmap, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let pixel = try #require(context.data?.assumingMemoryBound(to: UInt8.self))
        #expect([pixel[0], pixel[1], pixel[2]] == [0x20, 0xB9, 0x9A])
    }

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
