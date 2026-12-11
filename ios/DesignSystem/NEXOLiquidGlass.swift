import SwiftUI

/// Shared visual foundation for NEXO's layered Liquid Glass interface.
struct NEXOAtmosphereBackground: View {
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.nexoObsidian

                RadialGradient(
                    colors: [Color.nexoPurple.opacity(0.24), .clear],
                    center: .init(x: 0.88, y: 0.08),
                    startRadius: 8,
                    endRadius: proxy.size.width * 0.9
                )

                RadialGradient(
                    colors: [Color(red: 0.28, green: 0.32, blue: 0.58).opacity(0.15), .clear],
                    center: .init(x: 0.02, y: 0.78),
                    startRadius: 4,
                    endRadius: proxy.size.width * 0.82
                )

                LinearGradient(
                    colors: [.white.opacity(0.025), .clear, Color.nexoPurple.opacity(0.035)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
            .ignoresSafeArea()
        }
        .accessibilityHidden(true)
    }
}

extension View {
    /// Frosted glass with a subtle reflective rim and soft elevation.
    func nexoGlassSurface(cornerRadius: CGFloat = 22) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        return self
            .background(.ultraThinMaterial, in: shape)
            .background {
                shape.fill(
                    LinearGradient(
                        colors: [.white.opacity(0.075), Color.nexoPurple.opacity(0.035), .clear],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.23), .white.opacity(0.055), Color.nexoPurple.opacity(0.12)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.8
                )
            }
            .shadow(color: .black.opacity(0.22), radius: 16, x: 0, y: 8)
    }

    func nexoGlassCircle(size: CGFloat) -> some View {
        self
            .frame(width: size, height: size)
            .background(.ultraThinMaterial, in: Circle())
            .overlay {
                Circle().strokeBorder(.white.opacity(0.2), lineWidth: 0.8)
            }
            .shadow(color: .black.opacity(0.2), radius: 12, x: 0, y: 5)
    }
}
