import SwiftUI

struct RootView: View {
    @StateObject private var authViewModel = AuthViewModel()

    var body: some View {
        ZStack {
            Color.nexoObsidian
                .ignoresSafeArea()

            Group {
                if authViewModel.isAuthenticated {
                    MainTabView(authViewModel: authViewModel)
                } else {
                    WelcomeView(viewModel: authViewModel)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.nexoObsidian.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .task {
            await authViewModel.restoreSession()
        }
    }
}

#Preview {
    RootView()
}
