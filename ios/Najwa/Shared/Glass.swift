import AppIntents
import ImageIO
import SwiftUI
import UIKit
import WidgetKit
import NajwaCore

// Najwa's widget glass. iOS draws real Liquid Glass when the Home Screen is set to Clear or Tinted; in its ordinary
// colours a widget cannot see what lies behind it. So the person may give Najwa a picture of their empty Home Screen:
// each widget shows its own part of it, softly blurred, under the identity's colour at the chosen strength.

/// Where a widget stands on the Home Screen.
enum SpotRow: String, AppEnum {
    case top, middle, bottom
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "spot_row")
    static let caseDisplayRepresentations: [SpotRow: DisplayRepresentation] = [.top: "spot_top", .middle: "spot_middle", .bottom: "spot_bottom"]
}
enum SpotSide: String, AppEnum {
    case right, left
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "spot_side")
    static let caseDisplayRepresentations: [SpotSide: DisplayRepresentation] = [.right: "spot_right", .left: "spot_left"]
}

/// A widget's own choices (touch and hold → Edit Widget).
struct NajwaWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "widget_place_title"
    static let description = IntentDescription("widget_place_help")
    @Parameter(title: "spot_row", default: .top) var row: SpotRow
    @Parameter(title: "spot_side", default: .right) var side: SpotSide
    init() {}
}

struct Spot: Equatable {
    var row: SpotRow = .top
    var side: SpotSide = .right
    init() {}
    init(_ i: NajwaWidgetIntent) { row = i.row; side = i.side }
}

/// The blurred Home Screen, kept small in the space shared with the widgets.
enum Wallpaper {
    static var url: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SettingsStore.appGroup)?.appendingPathComponent("wallpaper.png") }
    static var exists: Bool { url.map { FileManager.default.fileExists(atPath: $0.path) } ?? false }
    static func remove() { if let url { try? FileManager.default.removeItem(at: url) } }

    /// Blurred and reduced to a quarter of the screen's points: all a glass needs, and nothing of the picture's detail is kept.
    static func save(_ data: Data) -> Bool {
        // Read small from the start, the right way up, whatever the size of the picture.
        guard data.count <= 60 * 1024 * 1024, let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 720] as CFDictionary) else { return false }
        return keep(CIImage(cgImage: image))
    }
    private static func keep(_ ci: CIImage) -> Bool {
        guard var url, ci.extent.width >= 20, (1.2...3).contains(ci.extent.height / ci.extent.width) else { return false }
        let scale = 110 / ci.extent.width
        let small = ci.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let soft = small.clampedToExtent().applyingGaussianBlur(sigma: 2.2).cropped(to: small.extent)
        guard let cg = CIContext().createCGImage(soft, from: small.extent.integral), let png = UIImage(cgImage: cg).pngData(),
              (try? png.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil else { return false }
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
        SettingsStore.defaults.set(UUID().uuidString, forKey: "najwa.wallpaper.stamp")
        return true
    }
    private static let cache = NSCache<NSString, UIImage>()
    static func load() -> UIImage? {
        guard let url, exists else { return nil }
        let key = (SettingsStore.defaults.string(forKey: "najwa.wallpaper.stamp") ?? "-") as NSString
        if let c = cache.object(forKey: key) { return c }
        guard let image = UIImage(contentsOfFile: url.path) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }
    /// The widget's frame on a screen of `screen` points, from its size and place. The grid of the Home Screen scales with
    /// the screen; the blur forgives the last few points.
    static func frame(_ size: CGSize, _ family: WidgetFamily, _ spot: Spot, _ screen: CGSize) -> CGRect {
        // Measured on the Home Screen of iOS 27: first row at 90 of 874, 200.7 between rows, 26.3 from the edges of 402.
        let top = screen.height * 0.1030, pitch = screen.height * 0.2296
        let wide = screen.width * 0.8699, left = (screen.width - wide) / 2
        var y = top
        switch family {
        case .systemLarge, .systemExtraLarge: y = spot.row == .top ? top : top + pitch
        default: y = top + pitch * CGFloat(spot.row == .top ? 0 : spot.row == .middle ? 1 : 2)
        }
        let x = family == .systemSmall ? (spot.side == .left ? left : screen.width - left - size.width) : left + (wide - size.width) / 2
        return CGRect(x: x, y: y, width: size.width, height: size.height)
    }
}

/// The part of the Home Screen behind this widget.
struct WallpaperPiece: View {
    let family: WidgetFamily
    let spot: Spot
    let image: UIImage
    var body: some View {
        GeometryReader { g in
            let ratio = image.size.height / max(image.size.width, 1)
            // The screen in this widget's own points: a medium widget takes the same share of every screen.
            let width = family == .systemSmall ? g.size.width / 0.4087 : g.size.width / 0.8699
            let screen = CGSize(width: width, height: width * ratio)
            let f = Wallpaper.frame(g.size, family, spot, screen)
            Image(uiImage: image).resizable().interpolation(.high).frame(width: screen.width, height: screen.height)
                .offset(x: -f.minX, y: -f.minY)
        }
        .environment(\.layoutDirection, .leftToRight)
        .clipped()
        .accessibilityHidden(true)
    }
}

/// Every Najwa widget's background: the identity's gradient and orbits as tinted glass, as strong as the person likes.
struct GlassBackground: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetFamily) private var environmentFamily
    let prefs: Preferences
    let stage: Stage
    var spot = Spot()
    /// For previews in the app, where there is no widget environment.
    var family: WidgetFamily?
    /// What the preview shows behind the glass; in a real widget, the person's own Home Screen.
    var backdrop: AnyView?
    var body: some View {
        let palette = WidgetPalette.resolve(prefs.widgetTheme, scheme), strength = Double(min(max(prefs.widgetOpacity, 0), 100)) / 100
        let light = palette.light, accent = palette.accent(stage)
        ZStack {
            if let backdrop { backdrop }
            else if prefs.widgetGlass, let image = Wallpaper.load() { WallpaperPiece(family: family ?? environmentFamily, spot: spot, image: image) }
            else { (light ? Color(hex: 0xF5F3EB) : Color(hex: 0x071715)) }
            palette.background.opacity(strength)
            // However clear the glass, words keep a quiet ground to stand on.
            (light ? Color.white : .black).opacity((1 - strength) * 0.34)
            OrbitBands(accent: accent, light: light)
            // Light on the glass: a sheen from above and a bright lip.
            LinearGradient(stops: [.init(color: .white.opacity(light ? 0.55 : 0.16), location: 0), .init(color: .white.opacity(light ? 0.12 : 0.03), location: 0.28), .init(color: .clear, location: 0.55)], startPoint: .topLeading, endPoint: .bottomTrailing)
                .opacity(0.5 + 0.5 * (1 - strength))
            ContainerRelativeShape()
                .strokeBorder(LinearGradient(colors: [.white.opacity(light ? 0.9 : 0.42), accent.opacity(0.30), .white.opacity(light ? 0.35 : 0.10), accent.opacity(0.38)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
        }
    }
}

/// Android's orbits: three wide bands entering from the top, each a little lighter than the last.
struct OrbitBands: View {
    @Environment(\.layoutDirection) private var direction
    let accent: Color
    let light: Bool
    var body: some View {
        Canvas { ctx, s in
            let x = direction == .rightToLeft ? s.width * 0.12 : s.width * 0.88, r = max(s.width * 0.50, s.height * 0.80)
            func ring(_ q: CGFloat) -> Path { Path(ellipseIn: CGRect(x: x - q, y: -q * 0.12 - q, width: q * 2, height: q * 2)) }
            for (q, a) in [(r + s.width * 0.22, 0.035), (r + s.width * 0.11, 0.045), (r, 0.06)] { ctx.fill(ring(q), with: .color((light ? accent : .white).opacity(a))) }
            for (q, a) in [(r + s.width * 0.11, 0.10), (r, 0.22)] { ctx.stroke(ring(q), with: .color(accent.opacity(a)), lineWidth: 0.8) }
        }
        .accessibilityHidden(true)
    }
}

extension View {
    /// Text over strong glass stays readable on any wallpaper.
    func onGlass(_ prefs: Preferences, light: Bool) -> some View { modifier(GlassText(prefs: prefs, light: light)) }
}

/// The soft shadow that keeps words readable on see-through glass; none where iOS tints the widget itself.
private struct GlassText: ViewModifier {
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.widgetFamily) private var family
    let prefs: Preferences, light: Bool
    func body(content: Content) -> some View {
        let tinted = mode != .fullColor || [.accessoryInline, .accessoryCircular, .accessoryRectangular].contains(family)
        let clear = tinted ? 0 : 1 - Double(min(max(prefs.widgetOpacity, 0), 100)) / 100
        return content.shadow(color: (light ? Color.white : .black).opacity(clear * 0.55), radius: tinted ? 0 : 2 + clear * 3, y: clear)
    }
}

extension View {
    /// A small pane inside the glass.
    func pane(_ palette: WidgetPalette, radius: CGFloat) -> some View {
        background {
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(palette.light ? Color.white.opacity(0.42) : Color.white.opacity(0.09))
                .overlay { RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(LinearGradient(colors: [.white.opacity(palette.light ? 0.8 : 0.26), .white.opacity(palette.light ? 0.2 : 0.05)], startPoint: .top, endPoint: .bottom), lineWidth: 0.7) }
        }
    }
}

/// Draws the widgets again, as Android's ↻.
struct RefreshWidgetsIntent: AppIntent {
    static let title: LocalizedStringResource = "system_refresh"
    static let isDiscoverable = false
    func perform() async throws -> some IntentResult {
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
