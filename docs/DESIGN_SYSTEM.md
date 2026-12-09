# NEXO Design System v1.0

## Direction
Premium Apple-style Liquid Glass: realistic translucency, depth, layered blur, restrained reflections, subtle refraction and fluid transitions. Do not apply every effect to every surface; hierarchy and readability come first.

## Colors
| Token | Hex |
|---|---|
| Obsidian | #080808 |
| Deep Black | #000000 |
| Pure White | #FFFFFF |
| Silver | #BFC3C9 |
| Platinum | #E5E7EB |
| Graphite | #252525 |
| Purple | #9278FF |
| Blue | #69B9FF |
| Green | #56C991 |
| Red | #F06B72 |
| Gold | #D8B36B |

## Typography
SF Pro. Display 34 pt, Large Title 28, Title 22, Headline 17, Body 16, Callout 15, Subheadline 14, Footnote 12 and Caption 11. Support Dynamic Type.

## Spacing and shape
Spacing scale: 4, 8, 12, 16, 20, 24, 32 and 40 pt. Button radius 12/16, cards 20, large panels 26, modals 30; avatars are circular.

## Glass material levels
- Ultra: hero surfaces and selected overlays
- Standard: primary cards and navigation surfaces
- Subtle: secondary controls
- Solid: high-contrast or accessibility fallback

Each glass surface may combine material blur, a fine border, restrained shadow and a subtle highlight. Maintain text contrast.

## Components
NEXOGlassCard, GlassButton, IconButton, SearchField, TextField, Avatar, BottomBar, TopBar, Sheet, ContextMenu, Toast, StatusIndicator, LoadingView, EmptyState and ErrorView.

## Motion
Typical transitions 120–400 ms with spring-based motion where appropriate. Respect Reduce Motion and avoid continuous decorative animation that harms battery or readability.

## Layout and accessibility
iPhone portrait-first, safe-area aware, keyboard adaptive, minimum touch target 44×44 pt. Support VoiceOver, Dynamic Type, Reduce Motion and sufficient contrast.

## Performance
Use lazy media loading, caching, adaptive blur and bounded particle counts. Prefer native SwiftUI/Metal capabilities only where they provide measurable value.
