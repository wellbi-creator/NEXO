import SwiftUI

struct RootView: View {
    var body: some View {
        ZStack {
            Color.nexoObsidian.ignoresSafeArea()
            VStack(spacing: 18) {
                Image(systemName: "circle.hexagongrid.fill")
                    .font(.system(size: 42, weight: .light))
                    .foregroundStyle(Color.nexoSilver)
                Text("NEXO")
                    .font(.system(size: 32, weight: .semibold, design: .rounded))
                    .tracking(7)
                    .foregroundStyle(.white)
                Text("Your space. Your connections.")
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(0.58))
            }
            .padding(32)
        }
    }
}

#Preview {
    RootView()
}
