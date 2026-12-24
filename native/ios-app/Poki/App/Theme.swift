import SwiftUI
import UIKit

/// Sizing for custom icon controls that share space with scrolling content.
struct CompactControlMetrics: DynamicProperty {
    @ScaledMetric(relativeTo: .body) private var scale = 1.0
    var base: CGFloat = 48
    var maximum: CGFloat = 56

    var side: CGFloat { min(maximum, max(44, base * scale)) }
}

/// The app's own colours (ESP-326 prototype, theme.ts), each one a light and a dark value. Blue belongs
/// to Poki: the bear, the task card while it has the phone, the links to what it can do. Amber is your
/// turn, green is done, red is a problem. Surfaces, text and separators are the system's own semantic
/// colours, so they follow Increase Contrast and elevated sheets as the system's apps do.
enum Tint {
    /// Poki's blue, the bear images' own background: the same in light and dark, never the system blue.
    static let blue = Color(hex: 0xFF5C93)  // Althaeion rose (13/12: no blue)
    /// The asleep image's background.
    static let night = Color(hex: 0x1C1C1E)
    static let blueSoft = Color(light: 0xFFE6EF, dark: 0x3A1424)
    /// Blue words on the page: the brand blue in light, a lighter one in dark, for contrast.
    static let blueText = Color(light: 0xD6336C, dark: 0xFF8FB4)
    static let blueLine = Color(light: 0xFFC2D6, dark: 0x6B2440)

    static let amber = Color(hex: 0xFFB020)
    static let amberSoft = Color(light: 0xFFF4DC, dark: 0x33270A)
    static let amberInk = Color(light: 0x7A4B00, dark: 0xFFD280)
    static let amberLine = Color(light: 0xF6DFAE, dark: 0x5C4410)

    static let green = Color(hex: 0x1FB86A)
    static let greenSoft = Color(light: 0xE4F6EC, dark: 0x0D2E1D)
    static let greenInk = Color(light: 0x0E6B3C, dark: 0x74E3A8)

    static let red = Color(light: 0xE5484D, dark: 0xF2555A)
    static let redSoft = Color(light: 0xFDECEC, dark: 0x3A1517)
    static let redInk = Color(light: 0x8C1D22, dark: 0xFFA3A6)

    /// Your own solid buttons (Hold to Allow, Done): ink in light, white in dark.
    static let solid = Color(.label)
    static let onSolid = Color(.systemBackground)
    /// Your bubble and the quiet fills: grey, never blue.
    static let fill = Color(.secondarySystemBackground)
    /// A hairline around a blue block in dark, where a shadow would read as a glow; nothing in light.
    static let ring = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.18) : .clear })
    /// The soft shadow under a coloured block in light; none in dark.
    static let blueShadow = Color(UIColor { $0.userInterfaceStyle == .dark ? .clear : UIColor(white: 0, alpha: 0.10) })
    // The surfaces of the Althaeion application (24/12; ui/telephone.html, --fond, --panneau, --trait): one
    // page, one panel on it and one fine edge, all neutral, so only what matters has a colour.
    /// The page.
    static let page = Color(light: 0xFFFFFF, dark: 0x191919)
    /// The ground of a page of grouped rows (Settings), a step from the system's own cards on it.
    static let grouped = Color(light: 0xF4F4F4, dark: 0x111111)
    /// A panel on the page: a round button, a pill, the message field, a card.
    static let panel = Color(light: 0xFAFAFA, dark: 0x1F1F1F)
    /// The fine edge of a panel, and its second frame.
    static let edge = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.93, alpha: 0.14) : UIColor(white: 0, alpha: 0.10) })
    /// The conversations drawer.
    static let sidebar = Color(light: 0xFAFAFA, dark: 0x1F1F1F)
    /// The drawer's selected row.
    static let sidebarSelected = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.08) : UIColor(white: 0, alpha: 0.05) })
    /// The drawer's faint day headings.
    static let sidebarHeading = Color(light: 0x6B6B6B, dark: 0x9A9A9A)
    /// The Settings gear in the drawer.
    static let sidebarInk = Color(light: 0x1D1D1F, dark: 0xEDEDED)
    /// The round ground of Poki's picture in the top bar.
    static let portrait = Color(light: 0xF2F2F2, dark: 0x242424)
    /// The shadow under Poki's white bubble (0 2 12, ink at 5 %); none in dark.
    static let bubbleShadow = Color(UIColor { $0.userInterfaceStyle == .dark ? .clear : UIColor(hex: 0x11191C).withAlphaComponent(0.05) })
    /// Words on the home page's ribbon: white, and white dimmed onto the ribbon for the quieter line.
    /// The large type reads at 3 to 1 or better on the ribbon's coral and ochre.
    static let onRibbon = Color.white
    static let onRibbonQuiet = Color(hex: 0xFFF3E6)
    /// The quieter words of the welcome, over the ribbon, and the message field's placeholder on its panel.
    static let homeSecondary = Color(light: 0x1D1D1F, dark: 0xEDEDED)
    static let homePlaceholder = Color(light: 0x6B6B6B, dark: 0xA3A3A3)
    /// The hairline around a card and around a picture on it: the prototype's line (#EEEEF0, #25282D),
    /// which is the system's lightest grey but one.
    static let line = Color(.systemGray5)
}

extension Color {
    /// One colour with a light and a dark value.
    init(light: UInt32, dark: UInt32) {
        self.init(UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
