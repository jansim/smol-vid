import SwiftUI

/// SmolVid's signature purples, shared by the dial and the Compress button.
enum Theme {
    static let lavender = Color(red: 0.78, green: 0.56, blue: 1.0)
    static let violet = Color(red: 0.58, green: 0.33, blue: 0.95)
    static let grape = Color(red: 0.42, green: 0.20, blue: 0.82)

    static let purples: [Color] = [lavender, violet, grape]
}

/// A prominent, purple capsule button with a soft glow and a little lift on hover.
struct CompressButtonStyle: ButtonStyle {
    enum Size { case regular, large }

    var size: Size = .regular

    func makeBody(configuration: Configuration) -> some View {
        CompressButton(configuration: configuration, size: size)
    }

    private struct CompressButton: View {
        let configuration: ButtonStyleConfiguration
        let size: Size
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovering = false

        var body: some View {
            let pressed = configuration.isPressed
            configuration.label
                .font(.system(size: size == .large ? 17 : 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(isEnabled ? 1 : 0.7))
                .padding(.horizontal, size == .large ? 28 : 16)
                .padding(.vertical, size == .large ? 12 : 6)
                .background {
                    Capsule()
                        .fill(LinearGradient(
                            colors: isEnabled ? [Theme.lavender, Theme.violet, Theme.grape] : [.gray.opacity(0.55), .gray.opacity(0.7)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .overlay(Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 0.5))
                        .brightness(pressed ? -0.08 : isHovering ? 0.05 : 0)
                }
                .clipShape(Capsule())
                .shadow(
                    color: isEnabled ? Theme.violet.opacity(isHovering ? 0.6 : 0.4) : .clear,
                    radius: isHovering ? 9 : 5,
                    y: 2
                )
                .scaleEffect(pressed ? 0.95 : isHovering && isEnabled ? 1.04 : 1)
                .animation(.spring(response: 0.25, dampingFraction: 0.6), value: pressed)
                .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isHovering)
                .animation(.easeInOut(duration: 0.2), value: isEnabled)
                .onHover { isHovering = $0 }
        }
    }
}
