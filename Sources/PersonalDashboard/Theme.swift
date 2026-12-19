import AppKit
import SwiftUI

/// The app's look, modelled on Stake: serif for money and headlines, plain sans for everything
/// else, ink on paper, one green, one red. Views take colors and fonts from here only.
enum Theme {
    static let paper = adaptive(0xFFFFFF, 0x0F0F0F)
    static let panel = adaptive(0xF6F6F6, 0x181818)
    /// Behind the tabs.
    static let strip = adaptive(0xE7E7E7, 0x242424)
    /// A row or control lifted off a panel.
    static let raised = adaptive(0xFFFFFF, 0x272727)
    static let line = adaptive(0xE7E7E7, 0x272727)
    static let ink = adaptive(0x0F0F0F, 0xFFFFFF)
    static let muted = adaptive(0x6A6A6A, 0x959595)

    /// Chart lines and filled controls.
    static let green = adaptive(0x32A777, 0x34B88E)
    static let red = adaptive(0xDD2F64, 0xD34870)
    /// Darker steps of the same colors, so small text stays readable.
    static let greenText = adaptive(0x27805B, 0x34B88E)
    static let redText = adaptive(0xCF2A5C, 0xE0607F)
    static let greenFill = adaptive(0x27805B, 0x22785C)
    static let redFill = adaptive(0xCF2A5C, 0xAC2851)
    static let flatFill = adaptive(0x6A6A6A, 0x464646)

    /// Market status: a half see-through pill with a brighter light in it. On white the pill turns
    /// pale, so its text is dark there and white in dark mode.
    static let openPill = adaptive(0x32A777, 0x1F8A68)
    static let openLight = adaptive(0x00B070, 0x7CF5C8)
    static let openText = adaptive(0x0B3A2A, 0xFFFFFF)
    static let closedPill = adaptive(0xDD2F64, 0xC93462)
    static let closedLight = adaptive(0xF0104F, 0xFF9DB9)
    static let closedText = adaptive(0x560D26, 0xFFFFFF)

    /// Letters and color for each news site's marker. A site missing here gets its first letter on grey.
    static func marker(for sourceID: String) -> (letters: String, color: Color)? {
        let markers: [String: (String, Int)] = [
            "simonw": ("SW", 0x8C4A7F), "latent": ("LS", 0x1B7188), "openai": ("OA", 0x4A4A4A),
            "huggingface": ("HF", 0x8F5F00), "github-ai": ("GH", 0x57606A), "techcrunch-ai": ("TC", 0x2F62C9),
            "ars": ("AT", 0xB0440C), "register": ("R", 0x3D4A5C), "hn": ("Y", 0xB9520A), "verge": ("V", 0x6434E0),
            "techcrunch": ("TC", 0x2F62C9), "cnbc": ("CN", 0x005594), "marketwatch": ("MW", 0x0B6E78),
            "bleeping": ("BC", 0x3A4FA0), "krebs": ("K", 0x7A5C3E),
        ]
        return markers[sourceID].map { ($0.0, adaptive($0.1, $0.1)) }
    }

    private static func adaptive(_ light: Int, _ dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                           blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
    }
}

extension View {
    func serif(_ size: CGFloat) -> some View {
        font(.custom("Charter", fixedSize: size)).tracking(-size * 0.02)
    }

    func sans(_ size: CGFloat, _ weight: Font.Weight = .regular) -> some View {
        font(.custom("Helvetica Neue", fixedSize: size).weight(weight))
    }

    func panel(_ padding: CGFloat = 16) -> some View {
        self.padding(padding).background(Theme.panel, in: .rect(cornerRadius: 16))
    }
}

struct PillButton: ButtonStyle {
    enum Kind { case primary, ink, quiet }
    var kind = Kind.quiet
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .sans(13, .medium)
            .lineLimit(1)
            .fixedSize() // A pill never wraps its label.
            .foregroundStyle(kind == .primary ? .white : kind == .ink ? Theme.paper : Theme.ink)
            .padding(.horizontal, 16)
            .frame(height: 32)
            .background(kind == .primary ? Theme.greenFill : kind == .ink ? Theme.ink : .clear, in: .capsule)
            .overlay { if kind == .quiet { Capsule(style: .circular).strokeBorder(Theme.line) } }
            .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.7 : 1)
            .contentShape(.capsule)
    }
}

/// The system switch turns grey when the window is inactive, which makes on look like off.
struct GreenSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            Capsule(style: .circular)
                .fill(configuration.isOn ? Theme.green : Theme.muted.opacity(0.45))
                .frame(width: 42, height: 24)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Circle().fill(.white).padding(3)
                }
                .animation(.easeOut(duration: 0.15), value: configuration.isOn)
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

/// A row of text options where the chosen one sits in a filled pill.
struct PillPicker<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let label: (Option) -> String

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.self) { option in
                let chosen = option == selection
                Button { selection = option } label: {
                    Text(label(option))
                        .sans(13, .medium)
                        .foregroundStyle(chosen ? .white : Theme.greenText)
                        .padding(.horizontal, 14)
                        .frame(height: 28)
                        .background(chosen ? Theme.greenFill : .clear, in: .capsule)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
    }
}

/// The dark, softly lit surface behind a headline.
struct NightPanel: View {
    var body: some View {
        GeometryReader { proxy in
            let size = max(proxy.size.width, proxy.size.height)
            ZStack {
                Color(red: 0.07, green: 0.07, blue: 0.07)
                RadialGradient(colors: [Color(red: 0.33, green: 0.39, blue: 0.43), .clear],
                               center: .init(x: 1, y: 0), startRadius: 0, endRadius: size * 0.75)
                RadialGradient(colors: [Color(red: 0.42, green: 0.24, blue: 0.10).opacity(0.75), .clear],
                               center: .init(x: 0.75, y: 1.1), startRadius: 0, endRadius: size * 0.5)
                RadialGradient(colors: [Color(red: 0.20, green: 0.24, blue: 0.16), .clear],
                               center: .init(x: 0, y: 0.6), startRadius: 0, endRadius: size * 0.5)
            }
        }
        .accessibilityHidden(true)
    }
}
