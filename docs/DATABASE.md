# NEXO Database Blueprint v1.0

**Status:** Proposed model — not applied to the live database.  
**Supabase project:** NEXO / hobeobaomigyiinpudnc / EU West 1 / PostgreSQL 17.

This document is the review boundary before any production schema migration. The live project currently has no application tables.

## Design rules

- Use UUIDs and reference auth.users(id) for account ownership.
- Store timestamps as timestamptz in UTC.
- Use explicit foreign keys, unique constraints and indexes for every common lookup.
- Enable RLS on every table in an exposed schema.
- Never treat a client-supplied user ID as proof of ownership.
- Do not use editable user_metadata claims for authorization.
- Keep secrets, OAuth provider credentials and service-role/secret API keys server-side.
- Keep private user data separate from fields intended to appear on profiles.
- Do not expose private message contents through presence, activity, analytics or visitor features.
- Keep schema changes in versioned SQL migrations; do not make untracked dashboard-only changes.

## Proposed domains and tables

### Identity and profiles
- profiles: public-facing profile identity; primary key references auth.users.
- profile_private: private account fields and settings that must never be returned by public profile queries.
- profile_media: references to avatar/banner objects in private Storage buckets.
- user_preferences: appearance, navigation, locale and per-user feature preferences.
- user_privacy_settings: explicit visibility settings for online state, last seen, visitors, read receipts, calls and profile fields.

### Contacts
- contact_requests: sender, recipient, status, timestamps; sender and recipient must differ.
- contacts: accepted relationship represented with a canonical ordered pair and a uniqueness constraint.
- blocked_users: blocker and blocked account; a block must override contact and visibility permissions.

### Messaging
- conversations: direct/group conversation metadata and creator.
- conversation_members: conversation/user membership, role, join/leave timestamps and per-member settings.
- messages: conversation, sender, client-generated idempotency ID, message kind, payload, timestamps and edit/delete state.
- message_attachments: message and private Storage object references, media metadata and processing state.
- message_reactions: message, user and reaction; unique per user/message/reaction.
- message_receipts: delivery/read state per message and recipient where required.

### Calls and activity (later milestone)
- call_sessions: call metadata and lifecycle, not media streams.
- call_participants: participant join/leave state.
- Presence should initially use foreground heartbeat and Supabase Realtime presence, with a conservative timeout. Do not promise continuous online status after iOS suspends the app.
- Visitor/activity records must be generated only when both sides' privacy settings permit the event.

## Access model

| Data | Intended access |
|---|---|
| Public profile fields | Authenticated users only when profile visibility allows |
| Private profile/settings | Owner only |
| Contact requests | Sender and recipient only |
| Contacts | The two accepted participants only |
| Conversations | Current members only |
| Messages and attachments | Current conversation members only |
| Call records | Participants only |
| Privacy settings | Owner only |
| Block list | Block owner only |

Every UPDATE policy must include both USING and WITH CHECK. Any policy for message creation must verify the authenticated sender and active conversation membership. Conversation membership changes must not be writable by arbitrary members; group role rules and invitations require explicit server-side operations.

## Data API exposure

Supabase's Data API exposure defaults changed during 2026. Do not assume newly created public tables are automatically exposed. Explicitly expose only the required tables/functions in Integrations → Data API and grant only the needed SQL privileges. RLS remains mandatory; grants do not replace RLS.

## Storage

Use private buckets for avatars, banners, voice messages and attachments. Storage paths should be scoped by owner/conversation identifiers. Policies must validate both the authenticated user and current conversation membership. Use short-lived authorized URLs where appropriate; never make message attachments public by default.

## Realtime

- Persist durable chat data in PostgreSQL.
- Subscribe only to channels the signed-in user is authorized to receive.
- Re-check membership on every read/write path; a channel name is not an authorization boundary.
- Use Realtime Presence for best-effort online state, not as the authoritative account/session database.
- Avoid broadcasting message plaintext to users who are not conversation members.

## Encryption decision gate

Before the first message migration, decide and document:
1. Whether v1 messages are end-to-end encrypted from the first user-facing test.
2. The audited protocol/library and supported device/key lifecycle.
3. How group membership changes, multi-device sessions, backups and account recovery work.
4. Whether message payloads are ciphertext-only at rest and in all server logs/analytics.

Do not invent a cryptographic protocol. Supabase transport security and database encryption are not end-to-end encryption.

## Migration sequence

1. Identity/profile tables and owner-only RLS.
2. Contact requests, accepted contacts and block rules.
3. Conversations and membership, then membership RLS tests.
4. Messages, attachments and receipt policies.
5. Realtime publication and Storage policies.
6. Calls, presence history and activity only after privacy requirements are tested.

## Required tests before applying migrations

- Anonymous users cannot query private user data.
- User A cannot read or modify User B's private profile/settings.
- Non-members cannot discover or read a conversation's messages or attachments.
- A member cannot add themselves to a conversation or promote their role.
- A blocked relationship overrides contact/profile/presence visibility.
- UPDATE cannot transfer row ownership.
- Deleted/left members lose access to future reads and writes according to the agreed retention model.
- Every exposed table has RLS enabled and explicit least-privilege grants.
