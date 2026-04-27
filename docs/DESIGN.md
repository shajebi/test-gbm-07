# Vanguard AI — Visual Design System (SpaceX-inspired)

This file is the **single source of truth** for visual design across the entire Vanguard AI website (landing, blog, studio). Every component, page, and route MUST conform to it.

## Design Principles

1. **Restraint over ornament.** Minimal palette, generous whitespace, no decorative gradients or glow.
2. **Engineering aesthetic.** Monospace headings, sharp typography, technical numerals.
3. **Full-bleed compositions.** Hero and major sections span the viewport edge-to-edge; max-width content lives inside.
4. **Black is the canvas.** Default background is near-black; light surfaces are intentional and rare.
5. **Motion is functional.** No autoplay video, no parallax, no scroll-jacking. Transitions are short (≤200ms) and convey state, not decoration.
6. **Accessibility is non-negotiable.** WCAG AA contrast minimum on all text; visible focus rings on all interactive elements.

## Color Tokens

All colors are defined as Tailwind theme extensions and consumed via utility classes. **No hex literals outside the token layer.**

| Token | Value | Usage |
|---|---|---|
| `bg.base` | `#0A0A0A` | Default page background |
| `bg.elevated` | `#141414` | Cards, surfaces above base |
| `bg.subtle` | `#1F1F1F` | Form fields, code blocks |
| `border.default` | `#2A2A2A` | Hairline dividers, card borders |
| `text.primary` | `#FFFFFF` | Body text and headings on dark |
| `text.secondary` | `#A3A3A3` | Captions, metadata, timestamps |
| `text.muted` | `#6B6B6B` | Disabled, placeholder |
| `accent.signal` | `#FF1D1D` | Single accent — CTAs, focus rings, brand mark |
| `accent.signal.hover` | `#E60000` | Accent hover state |
| `state.success` | `#22C55E` | Form success inline state |
| `state.error` | `#EF4444` | Form/validation errors |

**Light surface (rare, used only for blog post body):**

| Token | Value | Usage |
|---|---|---|
| `bg.invert` | `#FAFAFA` | Blog post body background only |
| `text.invert.primary` | `#0A0A0A` | Body text on light surface |
| `text.invert.secondary` | `#525252` | Caption on light surface |

## Typography

| Role | Family | Weight | Size (rem) | Tracking |
|---|---|---|---|---|
| Display (hero) | `Geist Mono` | 600 | 4.5 (mobile 2.5) | -0.02em |
| H1 | `Geist Mono` | 600 | 3.0 | -0.02em |
| H2 | `Geist Mono` | 500 | 2.0 | -0.01em |
| H3 | `Geist Mono` | 500 | 1.5 | -0.01em |
| Body | `Geist Sans` | 400 | 1.0 | 0 |
| Body Large | `Geist Sans` | 400 | 1.125 | 0 |
| Caption | `Geist Mono` | 400 | 0.875 | 0.02em (uppercase) |
| Code | `Geist Mono` | 400 | 0.875 | 0 |

**Numerals**: tabular figures (`font-variant-numeric: tabular-nums`) on all monospace usage.

## Spacing Scale

Tailwind default spacing scale, used consistently. Common combinations:

- Component vertical rhythm: `py-4` (16px) tight, `py-8` (32px) default, `py-16` (64px) section, `py-24` (96px) major section.
- Section horizontal padding: `px-6` mobile, `px-12` tablet, `px-24` desktop.
- Container max width: `max-w-screen-xl` (1280px) for content; hero sections are full-bleed.

## Layout

- **Grid**: 12-column at ≥1024px; collapses to 4-column at <1024px and 1-column at <640px.
- **Hero**: 100vh on landing only; 60vh on subpages.
- **Section dividers**: 1px hairline using `border.default`. No background-color separation between sections; rely on whitespace + hairline only.

## Component Rules

- **Buttons**:
  - Primary: filled `accent.signal`, white text, no border-radius (sharp corners), uppercase mono caption, `px-6 py-3`.
  - Secondary: transparent fill, 1px `border.default`, hover state lightens border to white.
  - Ghost: text-only with bottom hairline that animates to full underline on hover.
- **Forms**:
  - Inputs: `bg.subtle` fill, 1px `border.default`, white text, no border-radius.
  - Focus: 2px `accent.signal` outline, no box-shadow.
  - Labels: caption style (`Geist Mono` uppercase), placed above input.
  - Error state: 1px `state.error` border + caption-sized error message below.
- **Cards** (services, blog list):
  - `bg.elevated` fill, 1px `border.default`, no shadow, no rounded corners.
  - Hover: border becomes `text.primary`. No transform.
- **Links** (in-body):
  - Underlined by default; underline color is `accent.signal`. Hover removes underline.

## Motion

- Page transitions: none (hard cuts).
- Hover transitions: `transition: 150ms ease-out`. Properties: color, border-color only — never transform/scale.
- Loading states: text-only "PROCESSING…" with blinking caret in `accent.signal`. No spinners.
- Studio generation: progress text updates ("FETCHING CONTENT", "GENERATING DRAFT", "PERSISTING POST") with caret.

## Imagery

- **Photography**: high-contrast, technical/industrial subject matter. No stock-photo people. Black-and-white preferred; if color, match the accent palette.
- **Illustrations**: line art only, single weight, `text.primary` stroke. No isometric, no 3D, no gradients.
- **Blog thumbnails**: 16:9 ratio, sharp corners, no border, optional 1px `border.default` if image has light edges.

## Iconography

- Single line-icon set (Tabler Icons or Lucide), 1.5px stroke.
- Icon size: matches body line-height (1.25rem default).
- Always paired with text; never used standalone for navigation.

## Accessibility

- All interactive elements have a visible focus ring (`outline: 2px accent.signal; outline-offset: 2px`).
- Body text contrast ≥ 7:1 against background (AAA).
- Form errors are announced via `aria-live="polite"`.
- Skip-to-content link present on every page.
- Reaction buttons have `aria-pressed` state.

## Forbidden

- Drop shadows, glows, neon effects.
- Gradient backgrounds (except subtle hairline gradients on hover-only).
- Border-radius > 0 anywhere except where explicitly noted.
- Auto-playing media.
- Multi-color logos or marks.
- Stock-photo people, lifestyle shots, or illustrations of devices.
- Centered prose blocks wider than 65ch.

## Implementation Mapping

- **Tailwind config** at `tailwind.config.ts` defines all tokens above as `theme.extend.colors`, `theme.extend.fontFamily`, etc.
- **CSS custom properties** at `app/globals.css` mirror tokens for non-Tailwind contexts (e.g., generated blog content).
- **Component primitives** at `app/components/` (Button, Input, Card, SectionDivider) are the only places token literals appear; pages and features compose from these primitives.
- **Blog post body** uses a dedicated typography style sheet (`app/components/blog/PostBody.tsx`) that switches to the light surface (`bg.invert` / `text.invert.*`) for readability of long-form prose.

This file supersedes any earlier `docs/DESIGN.md` content. Pages and features that drift from the rules above are non-conforming and must be corrected before merge.
