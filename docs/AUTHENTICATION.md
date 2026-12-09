# NEXO Authentication Blueprint

## Initial sign-in

Google OAuth through Supabase Auth is the current product decision. The iOS app is a public native client; it must not contain a Google client secret, Supabase secret key or service-role key.

## Native iOS flow

- Use the official Supabase Swift SDK through Swift Package Manager.
- Use the native OAuth flow and PKCE where supported by the SDK.
- Return to the app through a dedicated URL scheme / universal link.
- Register the exact redirect URI in Supabase Auth URL Configuration.
- Validate callback handling and rely on the SDK's session exchange/refresh implementation.
- Store session credentials using the SDK's secure storage behavior; never log tokens.
- Support sign-out and session revocation.

## Provider setup required

Google sign-in requires a Google Cloud OAuth client configuration and enabling Google as a provider in Supabase Auth. Provider client credentials are configured in Supabase Dashboard, not committed to GitHub or embedded in the app.

## Redirect scheme

The final bundle identifier and callback scheme must be chosen before enabling Google OAuth. Current provisional bundle identifier: app.nexo.ios. Proposed callback scheme: nexo. Confirm that scheme is unique and register the exact redirect URI before implementation.

## Authorization

Authentication establishes identity; it does not automatically grant access to another user's data. Every database table and Edge Function must enforce authorization independently through RLS or server-side checks.

## Test matrix

- First-time Google sign-in
- Returning session restore
- Cancelled OAuth
- Invalid/mismatched redirect
- Expired access token and refresh
- Sign-out and revoked session
- Account deletion and subsequent stale-token behavior
- Two-user isolation tests for all private resources
