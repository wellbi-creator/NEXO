# NEXO — Product Requirements Document

**Status:** Foundation baseline v1.0  
**Platform:** iPhone, native iOS  
**Client:** Swift 6 + SwiftUI  
**Backend foundation:** Supabase

## Product vision
NEXO is a premium, privacy-conscious messenger centered on personal expression, clear communication and a highly polished Apple-inspired interface. It is an independent product with its own backend and data model.

## Product principles
1. Design the complete screen system before expanding implementation.
2. Use realistic Liquid Glass selectively: translucency, depth, blur, reflections and controlled highlights.
3. Keep communication fast, reliable and accessible.
4. Make presence, profile visibility and activity privacy explicit and user-controlled.
5. Never trade security or performance for decoration.
6. Build a maintainable foundation that can later move high-load services into dedicated backend components.

## Visual identity
- Brand: NEXO
- Base palette: black, white, silver and graphite
- Accent palette: purple, blue, green, red and gold
- SF Pro typography and SF Symbols
- Portrait-first adaptive iPhone layouts
- Respect Dynamic Type, VoiceOver and Reduce Motion

## Core product areas
- Google-based authentication for the initial design baseline
- Chats and one-to-one conversations
- Contacts and contact requests
- Profiles and Profile Studio
- Activity and privacy-aware presence
- One-to-one audio/video calls
- Settings, navigation customization and Functions

## Conversation capabilities
Text, images, video, files, GIFs, stickers, reactions, replies, forwarding, pinned messages, voice messages, delivery/read states and message context actions. Voice Text provides timestamped transcription aligned to audio playback, with phrase highlighting and tap-to-seek.

## Profile capabilities
Avatar, photo/GIF/video banners, biography, username, status, profile appearance, layout customization, preview modes and per-field privacy. Advanced interactive banner authoring is planned for a later version and must run in a restricted sandbox.

## Presence and activity
Online state is best-effort and based on foreground sessions, heartbeat and timeout. iOS does not guarantee continuous online status while the app is suspended or closed. Visitor and activity features must honor privacy choices on both sides and never expose private message contents.

## Calls
Start with one-to-one audio/video using WebRTC. Group calling, recording and advanced call infrastructure are later milestones. Recording must never be enabled without explicit consent and appropriate legal review.

## Initial scope
Deliver a secure, testable iPhone foundation, complete screen specifications, authentication, core chat flows, profile basics, contacts, settings and a cloud build path. Advanced effects and high-scale calling are staged after core messaging is stable.

## Out of scope for the first release
- App Store submission
- Full interactive profile scripting
- Large-scale group calling infrastructure
- Custom cryptographic protocol implementation
- Guaranteed background online presence
