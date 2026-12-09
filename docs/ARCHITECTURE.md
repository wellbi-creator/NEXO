# NEXO Architecture

## Client
- Swift 6 and SwiftUI, iPhone-first
- Feature-oriented MVVM
- URLSession for HTTP APIs
- Structured concurrency and explicit dependency boundaries
- Local send queue and media cache for resilient messaging
- WebRTC for real-time audio/video

## Initial backend
Supabase provides Auth, PostgreSQL, Realtime, Storage, Row Level Security and Edge Functions. Keep database access behind repository/service interfaces so selected high-load components can later move to dedicated Go services without rewriting feature UI.

## Logical modules
Auth, Users, Profiles, Contacts, Requests, Chats, Messages, Attachments, Presence, Visitors, Statistics, Sessions, Calls, Signaling and Notifications.

## Data flow
SwiftUI View → ViewModel → Use Case / Repository Protocol → Supabase or dedicated service adapter. Views must not contain direct database queries or secrets.

## Realtime
Use Supabase Realtime for initial chat and presence events. Treat realtime as an event transport, not as the authoritative source of access control. Validate permissions on the server and persist durable message state in PostgreSQL.

## Media
Use private Storage buckets and short-lived authorized access. Validate file type, size and ownership server-side. Generate media previews and apply retention rules.

## Future extraction path
Potential Go services: high-volume message fanout, presence, call signaling and media processing. Extraction is driven by measured scale and operational needs, not assumed at day one.
