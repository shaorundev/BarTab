import AppKit
import SwiftUI

/// A native translucent surface (sidebar, header bar), as in Finder or Settings.
struct VisualEffect: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var blending: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = blending
        v.state = .followsWindowActiveState
        return v
    }

    func updateNSView(_ v: NSVisualEffectView, context: Context) {
        v.material = material
        v.blendingMode = blending
    }
}

/// BarTab's mark: the app icon. The icon file keeps the standard margin around its rounded
/// square, so it is drawn larger than `size` for the square itself to be `size`.
struct BrandMark: View {
    var size: CGFloat = 26

    static let icon: NSImage? = Bundle.main.url(forResource: "AppIcon", withExtension: "icns").flatMap(NSImage.init(contentsOf:))

    var body: some View {
        if let icon = Self.icon {
            Image(nsImage: icon).resizable().interpolation(.high)
                .frame(width: size * 1024 / 824, height: size * 1024 / 824)
                .frame(width: size, height: size)
        } else {
            drawn
        }
    }

    /// Used when running outside the app bundle (swift run), where there is no icon file.
    @ViewBuilder private var drawn: some View {
        let colors: [Color] = [Color(red: 0.231, green: 0.482, blue: 0.941),
                               Color(red: 0.063, green: 0.639, blue: 0.498),
                               Color(red: 0.851, green: 0.467, blue: 0.341)]
        let heights: [CGFloat] = [0.42, 0.62, 0.5]
        RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.22), Color(white: 0.1)], startPoint: .top, endPoint: .bottom))
            .overlay {
                HStack(alignment: .bottom, spacing: size * 0.08) {
                    ForEach(0..<3, id: \.self) { i in
                        RoundedRectangle(cornerRadius: size * 0.04)
                            .fill(colors[i])
                            .frame(width: size * 0.14, height: size * heights[i])
                    }
                }
                .frame(height: size * 0.62, alignment: .bottom)
            }
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.15), radius: size * 0.06, y: size * 0.03)
    }
}
