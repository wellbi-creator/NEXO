import Combine
import Foundation
@preconcurrency import GoogleSignIn
@preconcurrency import Supabase
import UIKit

@MainActor
final class AuthViewModel: ObservableObject {
    @Published private(set) var email: String?
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    private let supabase = NEXOSupabase.client

    var isAuthenticated: Bool {
        email != nil
    }

    func restoreSession() async {
        do {
            let session = try await supabase.auth.session
            email = session.user.email
        } catch {
            email = nil
        }
    }

    func signInWithGoogle(acceptedLegalDocuments: Bool) async {
        guard acceptedLegalDocuments else {
            errorMessage = "Для входа нужно подтвердить согласие с документами."
            return
        }
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        guard let presenter = Self.topViewController() else {
            errorMessage = "Не удалось открыть окно авторизации. Попробуй ещё раз."
            return
        }

        GIDSignIn.sharedInstance.configuration = GIDConfiguration(
            clientID: "1078443945780-pd2dccra5has5kd1udmildd9co3dj74j.apps.googleusercontent.com",
            serverClientID: "1078443945780-3e9o12876idhec1lbkhhrd1eba3kfsft.apps.googleusercontent.com"
        )

        do {
            let googleResult = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)

            guard let idToken = googleResult.user.idToken?.tokenString else {
                throw AuthenticationError.missingGoogleIDToken
            }

            let accessToken = googleResult.user.accessToken.tokenString
            let session = try await supabase.auth.signInWithIdToken(
                credentials: OpenIDConnectCredentials(
                    provider: .google,
                    idToken: idToken,
                    accessToken: accessToken
                )
            )

            // The Supabase session is valid even if optional profile bootstrap needs a retry.
            email = session.user.email

            do {
                try await ensureUserFoundation(
                    userID: session.user.id,
                    email: session.user.email,
                    displayName: googleResult.user.profile?.name
                )
                try await recordLegalAcceptance(userID: session.user.id)
                try await recordAuthorization(userID: session.user.id)
            } catch {
                try? await supabase.auth.signOut()
                GIDSignIn.sharedInstance.signOut()
                email = nil
                errorMessage = "Не удалось сохранить согласие и данные входа. Попробуй ещё раз."
            }
        } catch is CancellationError {
            // A cancelled Google sign-in is a normal user action.
        } catch {
            errorMessage = "Не удалось войти через Google. Проверь подключение и настройки OAuth."
        }
    }

    func signOut() async {
        do {
            try await supabase.auth.signOut()
            GIDSignIn.sharedInstance.signOut()
            email = nil
            errorMessage = nil
        } catch {
            errorMessage = "Не удалось выйти из аккаунта. Попробуй ещё раз."
        }
    }

    private func ensureUserFoundation(
        userID: UUID,
        email: String?,
        displayName: String?
    ) async throws {
        let trimmedName = displayName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let safeName = String(
            ((trimmedName?.isEmpty == false ? trimmedName : nil)
                ?? emailName(from: email)
                ?? "NEXO user").prefix(40)
        )

        try await insertIfMissing(
            ProfileFoundationRecord(id: userID, displayName: safeName),
            into: "profiles"
        )
        try await insertIfMissing(
            PreferencesFoundationRecord(id: userID),
            into: "user_preferences"
        )
        try await insertIfMissing(
            PrivacyFoundationRecord(id: userID),
            into: "user_privacy_settings"
        )
    }

    private func insertIfMissing<Record: Encodable & Sendable>(
        _ record: Record,
        into table: String
    ) async throws {
        do {
            try await supabase.from(table).insert(record).execute()
        } catch let error as PostgrestError where error.code == "23505" {
            // The row already exists; preserve the user's existing profile and settings.
        }
    }

    private func recordLegalAcceptance(userID: UUID) async throws {
        try await supabase.from("user_consents").insert(
            NEXOUserConsentRecord(
                userID: userID,
                privacyVersion: "2026-12-12-v1",
                processingVersion: "2026-12-12-v1"
            )
        ).execute()
    }

    private func recordAuthorization(userID: UUID) async throws {
        try await supabase.from("user_auth_events").insert(
            NEXOAuthorizationEventRecord(
                userID: userID,
                provider: "Google",
                deviceName: UIDevice.current.model,
                osVersion: "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)"
            )
        ).execute()
    }

    private func emailName(from email: String?) -> String? {
        guard let email, let name = email.split(separator: "@").first else { return nil }
        return String(name)
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }

        let root = scenes
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?
            .rootViewController

        return topViewController(from: root)
    }

    private static func topViewController(from controller: UIViewController?) -> UIViewController? {
        if let presented = controller?.presentedViewController {
            return topViewController(from: presented)
        }
        if let navigation = controller as? UINavigationController {
            return topViewController(from: navigation.visibleViewController)
        }
        if let tab = controller as? UITabBarController {
            return topViewController(from: tab.selectedViewController)
        }
        return controller
    }
}

private enum AuthenticationError: Error {
    case missingGoogleIDToken
}

private struct ProfileFoundationRecord: Encodable, Sendable {
    let id: UUID
    let displayName: String

    enum CodingKeys: String, CodingKey {
        case id
        case displayName = "display_name"
    }
}

private struct PreferencesFoundationRecord: Encodable, Sendable {
    let id: UUID
    let languageCode = "ru"
    let themeMode = "system"

    enum CodingKeys: String, CodingKey {
        case id
        case languageCode = "language_code"
        case themeMode = "theme_mode"
    }
}

private struct PrivacyFoundationRecord: Encodable, Sendable {
    let id: UUID
    let profileVisibility = "contacts"
    let onlineStatusVisibility = "contacts"
    let lastSeenVisibility = "contacts"
    let activityVisibility = "nobody"
    let showProfileVisitors = false

    enum CodingKeys: String, CodingKey {
        case id
        case profileVisibility = "profile_visibility"
        case onlineStatusVisibility = "online_status_visibility"
        case lastSeenVisibility = "last_seen_visibility"
        case activityVisibility = "activity_visibility"
        case showProfileVisitors = "show_profile_visitors"
    }
}

private struct NEXOUserConsentRecord: Encodable, Sendable {
    let userID: UUID
    let privacyVersion: String
    let processingVersion: String

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case privacyVersion = "privacy_version"
        case processingVersion = "processing_version"
    }
}

private struct NEXOAuthorizationEventRecord: Encodable, Sendable {
    let userID: UUID
    let provider: String
    let deviceName: String
    let osVersion: String

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case provider
        case deviceName = "device_name"
        case osVersion = "os_version"
    }
}
