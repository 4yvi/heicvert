import SwiftUI

enum Theme {
    /// Cards and buttons on glass: solid and almost black, so that the desktop shows only around them.
    static let panelFill = Color(red: 0.030, green: 0.038, blue: 0.046)
    /// The settings panel lets a little of the glass through.
    static let sidebarFill = Color(white: 0.02, opacity: 0.84)
    /// A block or a button inside a card or the settings panel.
    static let wellFill = Color.white.opacity(0.08)
    /// Badges that lie on a photo.
    static let badgeFill = Color(red: 0.02, green: 0.024, blue: 0.03, opacity: 0.88)

    static let selection = Color(red: 0.42, green: 0.84, blue: 0.90)
    static let onSelection = Color(red: 0.02, green: 0.13, blue: 0.16)
    static let done = Color(red: 0.36, green: 0.80, blue: 0.56)
    static let question = Color(red: 1, green: 0.77, blue: 0.42)
    static let failure = Color(red: 1, green: 0.61, blue: 0.59)

    /// Text on glass and next to labels. The system secondary colour is too dim over a bright desktop.
    static let dim = Color(red: 0.64, green: 0.66, blue: 0.68)
    static let soft = Color(red: 0.79, green: 0.80, blue: 0.82)

    static let cardRadius: CGFloat = 20
    static let panelRadius: CGFloat = 22
}
