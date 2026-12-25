import AppKit
import GusKit
import SwiftUI

/// Type and colour, from Brand/Brand guide.md.
enum Brand {
    enum Weight: String { case regular = "InclusiveSans-Regular", semibold = "InclusiveSans-SemiBold", bold = "InclusiveSans-Bold" }

    /// Makes Inclusive Sans available to this app only. Nothing is installed on the Mac.
    static let fontIsReady: Bool = {
        guard let url = Bundle.main.url(forResource: "InclusiveSans", withExtension: "ttf") else { return false }
        return CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }()

    static func nsFont(_ size: CGFloat, _ weight: Weight = .regular) -> NSFont {
        _ = fontIsReady
        return NSFont(name: weight.rawValue, size: size) ?? .systemFont(ofSize: size, weight: weight == .bold ? .bold : weight == .semibold ? .semibold : .regular)
    }

    static func font(_ size: CGFloat, _ weight: Weight = .regular) -> Font { Font(nsFont(size, weight)) }

    /// Linear RGB, which is what the 3D scene's light works in.
    static let thistle = linear(0xDBD0EE), cream = linear(0xF3F4BE), pink = linear(0xEDA4B5)

    private static func linear(_ hex: Int) -> SIMD3<Double> {
        func one(_ shift: Int) -> Double {
            let c = Double(hex >> shift & 255) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return [one(16), one(8), one(0)]
    }
}
