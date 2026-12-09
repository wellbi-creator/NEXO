# NEXO Authentication

## Current sign-in flow

NEXO uses native Google Sign-In on iOS and Supabase Auth as its identity/session provider.

1. Google Sign-In SDK obtains an ID token and access token.
2. The iOS app sends those tokens to Supabase using `signInWithIdToken`.
3. Supabase creates or restores the authenticated user session.
4. The app creates the initial `profiles`, `user_preferences`, and `user_privacy_settings` rows. Existing rows are preserved.

## OAuth client configuration

- iOS Client ID: stored in the iOS app configuration.
- Web Client ID: supplied as the Google Sign-In server client ID.
- Google Client Secret: configured only in Supabase Dashboard. Never commit it or embed it in the app.
- Supabase provider: Google must be enabled and both client IDs must be registered in its Client IDs field.
- Supabase callback URL for the Web OAuth client: `https://hobeobaomigyiinpudnc.supabase.co/auth/v1/callback`.

For the native iOS ID-token flow, Supabase's current Google guide instructs enabling **Skip nonce check** in Authentication → Providers → Google. Revisit this setting if the authentication flow is changed to pass and verify a nonce.

## iOS URL scheme

The app registers the reversed iOS Client ID as a URL scheme:

`com.googleusercontent.apps.1078443945780-pd2dccra5has5kd1udmildd9co3dj74j`

## Client-side security

The app contains only the Supabase publishable key. Never include a Supabase secret/service-role key, database password, or Google Client Secret in the iOS bundle or Git repository. Database access remains protected by Row Level Security.

## Package versions

- GoogleSignIn-iOS: 10.1.0
- supabase-swift: 2.55.8 (stable v2 line; v3 is currently alpha)

## Current limitations

The current signed-in screen is an authentication milestone, not the finished chat interface. Account profile editing, contact-aware profile access, messaging, realtime subscriptions, and push notifications are separate implementation steps.
