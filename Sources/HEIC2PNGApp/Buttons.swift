import SwiftUI

/// Follows the pointer and whether the button is enabled, which a `ButtonStyle` itself cannot.
private struct Pressable<Content: View, S: InsettableShape>: View {
    let configuration: ButtonStyleConfiguration
    let shape: S
    var disabledOpacity = 0.4
    @ViewBuilder let content: Content
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        content
            .overlay { shape.fill(.white.opacity(isHovered && isEnabled ? 0.10 : 0)).allowsHitTesting(false) }
            .opacity(!isEnabled ? disabledOpacity : configuration.isPressed ? 0.6 : 1)
            .contentShape(shape)
            .onHover { isHovered = $0 }
            .animation(.easeOut(duration: 0.12), value: isHovered)
    }
}

/// A button on a plain fill. System glass fades when the window loses focus; this looks the same either way.
struct PanelButtonStyle: ButtonStyle {
    var fill = Theme.panelFill
    var height: CGFloat = 34
    var padding: CGFloat = 12
    /// Takes all the width it is offered.
    var isWide = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9)
        Pressable(configuration: configuration, shape: shape) {
            configuration.label
                .fontWeight(.medium)
                .lineLimit(1)
                .padding(.horizontal, isWide ? 4 : padding)
                .frame(minWidth: 34, maxWidth: isWide ? .infinity : nil)
                .frame(height: height)
                .background(fill, in: shape)
                .overlay { shape.strokeBorder(.white.opacity(0.12)) }
        }
    }
}

/// The one action the window is for. Its title often tells why it is disabled, so it stays readable then.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 11)
        Pressable(configuration: configuration, shape: shape, disabledOpacity: 1) {
            configuration.label
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isEnabled ? Theme.onSelection : Theme.soft)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .background(Theme.selection.opacity(isEnabled ? 1 : 0.25), in: shape)
        }
    }
}

/// Looks like its label alone, also when disabled.
struct PictureButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct RoundButtonStyle: ButtonStyle {
    var fill = Theme.badgeFill

    func makeBody(configuration: Configuration) -> some View {
        Pressable(configuration: configuration, shape: Circle()) {
            configuration.label
                .labelStyle(.iconOnly)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 28, height: 28)
                .background(fill, in: .circle)
        }
    }
}

/// One of a row of choices.
struct ChoiceButtonStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 15.5, style: .circular)
        Pressable(configuration: configuration, shape: shape) {
            configuration.label
                .fontWeight(.semibold)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 9)
                .frame(maxWidth: .infinity)
                .frame(height: 31)
                .foregroundStyle(isSelected ? Color.white : Theme.soft)
                .background(isSelected ? Theme.selection.opacity(0.2) : Theme.wellFill, in: shape)
                .overlay { shape.strokeBorder(isSelected ? Theme.selection : .clear) }
        }
    }
}

extension ButtonStyle where Self == PanelButtonStyle {
    /// For glass.
    static var panel: Self { Self() }
    /// For cards and the settings panel.
    static var well: Self { Self(fill: Theme.wellFill, height: 28, padding: 10) }
    static var wideWell: Self { Self(fill: Theme.wellFill, height: 32, isWide: true) }
}
