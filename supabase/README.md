# Supabase workspace

Project: NEXO  
Project ref: hobeobaomigyiinpudnc  
Region: EU West 1

Use the timestamped SQL migrations in this directory as the source of truth for schema changes. Every user-data table in the exposed `public` schema must enable RLS and have explicit policies and grants. Never commit project passwords, service-role keys or OAuth secrets. The iOS app uses only the publishable key.

## Current schema

- `profiles`, `user_preferences`, `user_privacy_settings`: per-user profile and settings rows.
- `contact_requests`: contact invitations; only sender and recipient can read a request.
- `conversations` and `conversation_members`: direct conversation membership and per-user read markers.
- `messages`: message records; only conversation members can read, and a sender can insert only as themselves.

## Messaging RPC

- `search_users`: prefix search (minimum 3 characters), returns only profile-visible users, capped at 20.
- `request_contact_by_username`: sends an invitation by exact username.
- `respond_contact_request`: recipient accepts or declines an invitation.
- `create_direct_conversation`: creates or returns the unique direct conversation for accepted contacts.

Privileged implementations live in the unexposed `private` schema. Public RPC entry points are SECURITY INVOKER wrappers. Do not expose the `private` schema through the Data API.

## Security and encryption status

All four messaging tables have RLS enabled. No `anon` table access is granted. Message bodies in v1 are stored as server-readable plain text. This is not end-to-end encryption; do not describe it as E2EE. Before enabling E2EE, replace the message body with a protocol-defined encrypted envelope using an audited protocol and audited implementation.
