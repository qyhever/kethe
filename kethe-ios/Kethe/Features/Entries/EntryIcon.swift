import SwiftUI
import WebKit

struct EntryIcon: View {
    let entry: Entry
    var body: some View {
        CategoryIconBadge(source: entry.svgContent, color: entry.iconColor, key: entry.iconKey,
                          kind: entry.transactionType, size: 48)
    }
}

struct CategoryIconBadge: View {
    let source, color, key: String?
    let kind: EntryKind?
    let size: CGFloat

    private var background: Color {
        let hex = color ?? ""
        let rgb = hex.count == 7 && hex.first == "#" ? Int(hex.dropFirst(), radix: 16) : nil
        return Theme.adaptive(rgb ?? 0x64748b, rgb ?? 0x64748b)
    }

    var body: some View {
        let symbol = kind == .transfer ? "arrow.left.arrow.right" : CategoryTile.symbol(key, kind: kind).name
        CategoryGlyph(source: source, fallback: symbol)
            .font(.system(size: size * 0.46))
            .foregroundStyle(.white).frame(width: size * 0.54, height: size * 0.54)
            .frame(width: size, height: size)
            .background(background, in: RoundedRectangle(cornerRadius: size * 0.29))
            .accessibilityHidden(true)
    }
}

struct CategoryGlyph: View {
    let source: String?
    let fallback: String
    @State private var rendered: (source: String, image: UIImage)?

    var body: some View {
        Group {
            if let rendered, rendered.source == source {
                Image(uiImage: rendered.image).renderingMode(.template).resizable().scaledToFit()
            } else {
                Image(systemName: fallback)
            }
        }
        .task(id: source) {
            guard let source = source, !source.isEmpty,
                  let image = await EntryIconRenderer.shared.image(for: source),
                  !Task.isCancelled else { return }
            rendered = (source, image)
        }
    }
}

@MainActor
final class EntryIconRenderer {
    static let shared = EntryIconRenderer()
    private let cache = NSCache<NSString, UIImage>()
    private var pending: [String: Task<UIImage?, Never>] = [:]
    private let webView: WKWebView

    private init() {
        cache.countLimit = 128
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        webView = WKWebView(frame: .zero, configuration: config)
    }

    func image(for source: String) async -> UIImage? {
        if let image = cache.object(forKey: source as NSString) { return image }
        if let task = pending[source] { return await task.value }
        let task = Task { await render(source) }
        pending[source] = task
        defer { pending[source] = nil }
        let image = await task.value
        if let image { cache.setObject(image, forKey: source as NSString) }
        return image
    }

    // Decode SVG as an isolated image, never as page markup or executable code.
    private func render(_ source: String) async -> UIImage? {
        let svg = source.standaloneSVG
        let payload = Data(svg.utf8).base64EncodedString()
        let result = try? await webView.callAsyncJavaScript("""
            const image = new Image(78, 78);
            image.src = 'data:image/svg+xml;base64,' + payload;
            await image.decode();
            const canvas = document.createElement('canvas');
            canvas.width = canvas.height = 78;
            canvas.getContext('2d').drawImage(image, 0, 0, 78, 78);
            return canvas.toDataURL().split(',')[1];
            """, arguments: ["payload": payload], in: nil, contentWorld: .defaultClient)
        guard let encoded = result as? String, let data = Data(base64Encoded: encoded) else { return nil }
        return UIImage(data: data, scale: 3)
    }
}
