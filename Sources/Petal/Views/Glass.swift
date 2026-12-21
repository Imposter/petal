import SwiftUI

// Liquid Glass ships in the macOS 26 SDK (Swift 6.2). On macOS 26 and later Petal uses the system's glass for
// everything that floats over the map: the path bar, the collector, the center of the map and the hover card.
// The toolbar, sidebar and inspector get it from the system for free. Older systems, and builds with an older
// SDK, fall back to the classic materials and bordered buttons, so views never check the macOS version.

enum Appearance {
    static var liquidGlass: Bool {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) { return true }
        #endif
        return false
    }
}

extension View {
    /// A floating surface in Liquid Glass, or a material on older systems.
    @ViewBuilder
    func glassSurface<S: Shape>(in shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            self.glassEffect(Glass.regular.tint(tint).interactive(interactive), in: shape)
        } else {
            classicSurface(in: shape, tint: tint)
        }
        #else
        classicSurface(in: shape, tint: tint)
        #endif
    }

    private func classicSurface<S: Shape>(in shape: S, tint: Color?) -> some View {
        self
            .background(.regularMaterial, in: shape)
            .background((tint ?? .clear).opacity(0.25), in: shape)
            .overlay(shape.stroke(Color.primary.opacity(0.08), lineWidth: 1))
            .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
    }

    /// A glass button, or a bordered one on older systems.
    @ViewBuilder
    func glassButtonStyle(prominent: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            if prominent { self.buttonStyle(.glassProminent) } else { self.buttonStyle(.glass) }
        } else {
            classicButtonStyle(prominent: prominent)
        }
        #else
        classicButtonStyle(prominent: prominent)
        #endif
    }

    @ViewBuilder
    private func classicButtonStyle(prominent: Bool) -> some View {
        if prominent { self.buttonStyle(.borderedProminent) } else { self.buttonStyle(.bordered) }
    }

    /// Lets nearby glass shapes in the container blend and morph into each other.
    @ViewBuilder
    func glassID<ID: Hashable & Sendable>(_ id: ID, in namespace: Namespace.ID) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            self.glassEffectID(id, in: namespace)
        } else {
            self
        }
        #else
        self
        #endif
    }
}

/// Groups glass shapes so they render together and morph as they appear and disappear.
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = 8
    @ViewBuilder var content: Content

    var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
        #else
        content
        #endif
    }
}
