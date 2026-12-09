import SwiftUI

struct RootView: View {
    @StateObject private var authViewModel = AuthViewModel()

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.nexoObsidian
                    .ignoresSafeArea(.all)

                Group {
                    if authViewModel.isAuthenticated {
                        MainTabView(authViewModel: authViewModel)
                    } else {
                        WelcomeView(viewModel: authViewModel)
                    }
                }
                .frame(
                    width: geometry.size.width,
                    height: geometry.size.height,
                    alignment: .center
                )
            }
            .frame(
                width: geometry.size.width,
                height: geometry.size.height,
                alignment: .center
            )
        }
        .ignoresSafeArea(.all)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.nexoObsidian.ignoresSafeArea(.all))
        .preferredColorScheme(.dark)
        .task {
            await authViewModel.restoreSession()
        }
    }
}

#Preview {
    RootView()
}
