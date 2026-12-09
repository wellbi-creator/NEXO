# Backend integration boundary

The iOS client will access Supabase through a small set of adapters owned by Core:

- Configuration: project URL and publishable key only.
- Authentication: OAuth callback, session restore, sign-out and refresh.
- Data repositories: typed feature-facing interfaces, not direct queries from SwiftUI views.
- Realtime: authorized subscriptions with explicit lifecycle/cancellation.
- Storage: private bucket uploads and authorized downloads.

Keep the Supabase SDK behind Core interfaces so backend components can be replaced later without rewriting feature views. Do not add a service-role key, secret key, database password or Google OAuth client secret to the iOS target.
