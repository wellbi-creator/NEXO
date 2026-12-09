# NEXO Screen Catalogue v1.0

This catalogue records the approved screen families. Each screen specification must define: **Screen ID, Name, Purpose, Layout, Components, Actions, Navigation, States, Backend, Security and Tests.**

## Authentication — AUTH-001…009
Splash, onboarding, welcome, Google sign-in, OAuth handoff, account creation/confirmation, recovery and authentication error states.

## Chats — CHAT-001…010
Chats home, search, filters, pinned chats, archived chats, new conversation, group creation, chat details, empty state and loading/error states.

## Conversation — CONV-001…016
Conversation view, message composer, attachment picker, media preview, message context menu, reactions, reply, forwarding, pinned messages, search in conversation, shared media/files/links, message details, edit/delete states and empty/loading states.

## Voice — VOICE-001…007
Voice recording, paused recording, recording preview, live transcription, voice playback, timestamped transcript and transcript settings.

## Profile — PROF-001…003
My profile, another user's profile and profile sharing.

## Profile Studio — PST-001…012
Profile overview, edit profile, avatar editor, banner studio, photo banner editor, GIF banner editor, video banner editor, interactive banner editor, appearance studio, profile layout, profile preview and profile privacy.

## Settings and Functions — SET-001…018 / FUNC-001…010
Settings home, account, appearance, Liquid Glass, navigation bar, privacy, security, notifications, voice, devices/sessions, language, storage, accessibility, help, about, data controls, account deletion and reset; plus effects library, effect detail, effect editor, presets, custom presets, per-screen rules, performance controls, preview, import/export and effect permissions.

## Contacts — CONT-001…015
Contacts home, search, online, favorites, recent, requests, blocked, add contact, QR scanner, QR code, user preview, contact details, contact privacy, invite and empty/error states.

## Activity — ACT-001…015
Activity dashboard, online users, last seen, profile visitors, visitor history, visitor details, personal statistics, message statistics, call statistics, voice statistics, activity timeline, sessions, privacy, notifications and empty/error states.

## Calls — CALL-001…016
Calls home, history, missed calls, incoming call, outgoing call, connecting, audio call, video call, call details, add participant, group call, call settings, permissions, call ended, call failure and device/audio routing.

## System — SYS-001…015
Global loading, offline, reconnecting, permission request, permission denied, generic error, maintenance, update required, confirmation, destructive confirmation, toast, modal, sheet, media viewer and report/block flow.

## Design baseline
The six primary design anchors are Splash, Authorization, Chats, Conversation, Profile and Settings. Design all core screens before deep component polishing. Preserve the catalogue IDs when detailed specifications are added.
