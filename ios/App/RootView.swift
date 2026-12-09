import SwiftUI

struct RootView: View {
    @StateObject private var authViewModel = AuthViewModel()

    var body: some View {
        Group {
            if authViewModel.isAuthenticated {
                ProfileHomeView(authViewModel: authViewModel)
            } else {
                WelcomeView(viewModel: authViewModel)
            }
        }
        .preferredColorScheme(.dark)
        .task {
            await authViewModel.restoreSession()
        }
    }
}

#Preview {
    RootView()
}
