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

enum NEXOGlassLevel: String, CaseIterable, Identifiable {
    case standard
    case medium
    case maximum

    var id: String { rawValue }

    var title: String {
        switch self {
        case .standard: return "Обычный"
        case .medium: return "Средний"
        case .maximum: return "Максимальный"
        }
    }

    var subtitle: String {
        switch self {
        case .standard: return "Лёгкое матовое стекло"
        case .medium: return "Глубина и мягкие отражения"
        case .maximum: return "Многослойные блики и объём"
        }
    }

    var symbol: String {
        switch self {
        case .standard: return "circle.lefthalf.filled"
        case .medium: return "circle.righthalf.filled"
        case .maximum: return "sparkles"
        }
    }
}

private struct NEXOGlassSurfaceModifier: ViewModifier {
    let cornerRadius: CGFloat
    @AppStorage("nexo.appearance.glassLevel") private var storedLevel = NEXOGlassLevel.medium.rawValue

    private var level: NEXOGlassLevel {
        NEXOGlassLevel(rawValue: storedLevel) ?? .medium
    }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        content
            .background {
                switch level {
                case .standard:
                    shape.fill(.regularMaterial)
                case .medium:
                    shape.fill(.thinMaterial)
                case .maximum:
                    shape.fill(.ultraThinMaterial)
                }
            }
            .background {
                shape.fill(
                    LinearGradient(
                        colors: level == .standard
                            ? [.white.opacity(0.035), .clear]
                            : level == .medium
                                ? [.white.opacity(0.085), Color.nexoPurple.opacity(0.045), .clear]
                                : [.white.opacity(0.15), Color.nexoPurple.opacity(0.11), .white.opacity(0.025), .clear],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            }
            .overlay {
                shape.fill(
                    LinearGradient(
                        colors: level == .maximum
                            ? [.white.opacity(0.16), .clear, Color.nexoPurple.opacity(0.07)]
                            : [.white.opacity(0.045), .clear],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .blendMode(.screen)
                .allowsHitTesting(false)
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: level == .standard
                            ? [.white.opacity(0.13), .white.opacity(0.035)]
                            : level == .medium
                                ? [.white.opacity(0.25), .white.opacity(0.055), Color.nexoPurple.opacity(0.14)]
                                : [.white.opacity(0.42), .white.opacity(0.10), Color.nexoPurple.opacity(0.28), .white.opacity(0.16)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: level == .maximum ? 1.15 : 0.8
                )
            }
            .overlay(alignment: .top) {
                if level == .maximum {
                    Capsule()
                        .fill(LinearGradient(colors: [.white.opacity(0.42), .white.opacity(0.02)], startPoint: .leading, endPoint: .trailing))
                        .frame(height: 1)
                        .padding(.horizontal, cornerRadius * 0.7)
                        .padding(.top, 1)
                        .blur(radius: 0.35)
                        .allowsHitTesting(false)
                }
            }
            .shadow(color: .black.opacity(level == .standard ? 0.13 : level == .medium ? 0.22 : 0.30), radius: level == .standard ? 9 : level == .medium ? 16 : 24, x: 0, y: level == .maximum ? 11 : 7)
            .shadow(color: Color.nexoPurple.opacity(level == .maximum ? 0.13 : 0.045), radius: level == .maximum ? 19 : 9, x: 0, y: 3)
    }
}

extension View {
    /// Adaptive frosted glass surface with three user-selectable depth levels.
    func nexoGlassSurface(cornerRadius: CGFloat = 22) -> some View {
        modifier(NEXOGlassSurfaceModifier(cornerRadius: cornerRadius))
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
