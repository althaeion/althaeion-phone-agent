import SwiftUI

// Althaeion's surfaces (24/12). Poki drew these controls in Liquid Glass; Althaeion has none: on the
// computer, in its phone page and here, a control is a flat, opaque panel with a fine edge, and the few
// surfaces that carry the page (the message field, a card that asks for an answer) sit in a second, fine
// frame, five points outside the first. The names of the modifiers are Poki's own, so its pages did not
// have to change; the system's bars, sheets and menus are the system's.
//
// Nothing here samples what is behind it, so a surface over the moving ribbon is never drawn again.
// Reduce Transparency has nothing to change, and Increase Contrast gives the edges the system's separator.

/// What a surface is for, and so how it is framed.
enum GlassFallback {
    /// A small control over the page (a round button, a pill): one edge.
    case control
    /// The message field: the double frame.
    case bar
    /// A card that floats over the conversation: the double frame.
    case card
}

extension EnvironmentValues {
    /// The first frame of a launch: kept for the start-up log and the rows of suggestions, which stand
    /// still until it is drawn.
    @Entry var pokiGlassDeferred = false
}

extension View {
    /// A surface of the control layer in `shape`, filled with `tint` where the control is the page's
    /// main one.
    func glassSurface<S: InsettableShape>(in shape: S, tint: Color? = nil, interactive: Bool = false,
                                          fallback: GlassFallback = .control) -> some View {
        modifier(PanelSurface(shape: shape, tint: tint, kind: fallback))
    }

    /// Flat surfaces need no group; kept so the pages read as they did.
    func glassGroup(spacing: CGFloat? = nil) -> some View { self }

    func glassGroupIf(_ grouped: Bool, spacing: CGFloat? = nil) -> some View { self }

    /// For a surface that comes and goes.
    func glassAppearing() -> some View { transition(.opacity) }

    /// A text button of the control layer that stands on its own: filled when it is the page's main
    /// button, bordered otherwise.
    func glassButton(prominent: Bool = false) -> some View {
        modifier(PanelButton(prominent: prominent))
    }
}

private struct PanelButton: ViewModifier {
    let prominent: Bool

    func body(content: Content) -> some View {
        if prominent {
            content.buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
        } else {
            content.buttonStyle(.bordered).buttonBorderShape(.capsule)
        }
    }
}

private struct PanelSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    let tint: Color?
    let kind: GlassFallback
    @Environment(\.colorSchemeContrast) private var contrast

    /// The space between the two frames.
    private static var gap: CGFloat { 5 }

    func body(content: Content) -> some View {
        let edge = contrast == .increased ? Color(.separator) : Tint.edge
        content
            .background { shape.fill(tint ?? Tint.panel) }
            .overlay { shape.strokeBorder(edge, lineWidth: 1).allowsHitTesting(false) }
            .background {
                if kind != .control {
                    shape.inset(by: -Self.gap).fill(Tint.page)
                        .overlay { shape.inset(by: -Self.gap).stroke(edge, lineWidth: 1) }
                }
            }
    }
}
