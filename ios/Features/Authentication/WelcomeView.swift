import SwiftUI

struct WelcomeView: View {
    @ObservedObject var viewModel: AuthViewModel
    @State private var hasAcceptedDocuments = false
    @State private var selectedLegalDocument: NEXOLegalDocument?

    var body: some View {
        ZStack {
            background

            VStack(spacing: 0) {
                Spacer()

                ZStack {
                    Circle()
                        .fill(.white.opacity(0.06))
                        .frame(width: 112, height: 112)
                        .blur(radius: 18)

                    Image(systemName: "circle.hexagongrid.fill")
                        .font(.system(size: 54, weight: .ultraLight))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [.white, Color.nexoSilver.opacity(0.55)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .shadow(color: .white.opacity(0.18), radius: 22)
                }
                .padding(.bottom, 28)

                Text("NEXO")
                    .font(.system(size: 34, weight: .semibold, design: .rounded))
                    .tracking(9)
                    .foregroundStyle(.white)

                Text("Твоё пространство. Твои связи.")
                    .font(.system(size: 15, weight: .regular))
                    .foregroundStyle(.white.opacity(0.58))
                    .padding(.top, 12)

                Spacer()

                VStack(spacing: 16) {
                    Button {
                        Task { await viewModel.signInWithGoogle(acceptedLegalDocuments: hasAcceptedDocuments) }
                    } label: {
                        HStack(spacing: 12) {
                            if viewModel.isLoading {
                                ProgressView()
                                    .tint(.black)
                            } else {
                                Image(systemName: "g.circle.fill")
                                    .font(.system(size: 20, weight: .medium))
                            }

                            Text(viewModel.isLoading ? "Подключаем..." : "Продолжить с Google")
                                .font(.system(size: 16, weight: .semibold))
                        }
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .frame(height: 58)
                        .background(.white, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
                    }
                    .disabled(viewModel.isLoading || !hasAcceptedDocuments)

                    Button {
                        hasAcceptedDocuments.toggle()
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: hasAcceptedDocuments ? "checkmark.square.fill" : "square")
                                .font(.system(size: 19, weight: .medium))
                                .foregroundStyle(hasAcceptedDocuments ? Color.nexoPurple : .white.opacity(0.55))
                            Text("Я прочитал(а) документы и согласен(на) с обработкой данных.")
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.7))
                                .multilineTextAlignment(.leading)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    HStack(spacing: 5) {
                        Button("Политика конфиденциальности") {
                            selectedLegalDocument = .privacy
                        }
                        Text("·").foregroundStyle(.white.opacity(0.35))
                        Button("Обработка данных") {
                            selectedLegalDocument = .processing
                        }
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.nexoSilver)

                    if let message = viewModel.errorMessage {
                        Text(message)
                            .font(.system(size: 13))
                            .foregroundStyle(.red.opacity(0.9))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 12)
                    }

                    Text("Чтобы продолжить, ознакомься с документами и подтверди согласие.")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.35))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                }
                .padding(22)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 27, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 27, style: .continuous)
                        .stroke(.white.opacity(0.13), lineWidth: 1)
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 24)
            }
        }
        .sheet(item: $selectedLegalDocument) { document in
            NEXOLegalDocumentsView(document: document)
        }
    }

    private var background: some View {
        ZStack {
            Color.nexoObsidian

            Circle()
                .fill(Color.nexoSilver.opacity(0.12))
                .frame(width: 260, height: 260)
                .blur(radius: 95)
                .offset(x: 125, y: -210)

            Circle()
                .fill(Color.white.opacity(0.07))
                .frame(width: 210, height: 210)
                .blur(radius: 90)
                .offset(x: -130, y: 180)
        }
        .ignoresSafeArea()
    }
}

struct SignedInView: View {
    @ObservedObject var viewModel: AuthViewModel

    var body: some View {
        ZStack {
            Color.nexoObsidian.ignoresSafeArea()

            VStack(spacing: 18) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 48, weight: .light))
                    .foregroundStyle(Color.nexoSilver)

                Text("Добро пожаловать в NEXO")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)

                if let email = viewModel.email {
                    Text(email)
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.58))
                }

                Button("Выйти из аккаунта") {
                    Task { await viewModel.signOut() }
                }
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 22)
                .padding(.vertical, 14)
                .background(.ultraThinMaterial, in: Capsule())
            }
            .padding(28)
        }
    }
}
