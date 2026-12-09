# NEXO Security Baseline

## Secrets
Never commit Supabase service-role keys, database passwords, OAuth client secrets, APNs keys, signing certificates, private keys, provisioning profiles or personal data. Store CI signing material in GitHub Actions Secrets and backend credentials in Supabase project secrets.

The iOS client may contain only the Supabase publishable/anon key. This key is not a secret; security must be enforced with RLS and server-side authorization.

## Database
Enable Row Level Security on every user-data table. Policies must scope reads and writes to authenticated identities and validate membership for conversations, attachments and contact relationships. Do not rely on client-side checks.

## Authentication
Google OAuth is the initial sign-in choice. Validate OAuth callback state and tokens. Keep provider secrets server-side. Before any future App Store submission, review current Apple sign-in requirements and applicable exceptions.

## Encryption
Use platform-provided transport security and established, audited cryptographic libraries/protocols for end-to-end encryption. Never invent a cryptographic protocol. Supabase alone does not provide end-to-end encryption; in E2EE conversations, servers must not receive plaintext message content.

## Presence and privacy
Presence, last-seen, profile visitors, statistics and read receipts must follow explicit user settings and both parties' privacy choices. Never expose private message content through activity features.

## Calls
Use WebRTC with secure signaling and appropriate TURN infrastructure. Recording is off by default and requires explicit consent and legal review.

## Signing and IPA
Build on a macOS runner. Signing identity and provisioning profile must be stored as protected CI secrets/files and never committed. Installation requires a valid signature and a provisioning profile compatible with the target device and distribution method.

## Release checklist
- RLS reviewed and tested
- OAuth redirect URLs and allowed origins restricted
- No secrets in repository or build logs
- Storage buckets private by default
- Authorization tested for every endpoint/function
- Dependency and build checks enabled
- Privacy controls tested on both sides of interactions
