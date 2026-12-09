# NEXO

A native iOS messenger built with SwiftUI, backed initially by Supabase.

## Project status

Design-first foundation. The screen catalogue and product decisions are documented in `docs/`.

## Platforms

- iPhone, portrait-first
- iOS / SwiftUI / Swift 6
- Supabase Auth, PostgreSQL, Realtime, Storage and Edge Functions

## Repository map

- `ios/` — native iOS application
- `supabase/` — database migrations, Edge Functions and local configuration
- `docs/` — product, design, architecture and security documentation
- `.github/workflows/` — CI and cloud build workflows

## Security

Never commit credentials, signing certificates, provisioning profiles, private keys, service-role keys, or personal data. Use GitHub Actions Secrets for signing material and Supabase project secrets for server-side credentials.

## Build

The iOS app is intended to be built on a macOS runner using Xcode. A local Mac is not required for the planned cloud workflow. IPA installation still requires a valid signing identity and provisioning profile appropriate for the target device and distribution method.
