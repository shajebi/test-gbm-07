# Accessibility Checklist

Progressive-disclosure reference for frontend UI engineering review. Apply checks in order -- earlier sections catch more common issues.

---

## Level 1: Keyboard Navigation

These checks apply to every interactive element (buttons, links, inputs, toggles, menus, dialogs, tabs).

- [ ] **Tab order**: All interactive elements reachable via Tab/Shift+Tab in logical reading order.
- [ ] **No keyboard traps**: Focus can always escape any component (especially modals, dropdowns, date pickers).
- [ ] **Enter/Space activation**: Buttons and toggles activate on Enter and Space. Links activate on Enter only.
- [ ] **Escape dismissal**: Modals, popovers, dropdowns, and tooltips close on Escape.
- [ ] **Arrow key navigation**: Tab panels, radio groups, menus, and comboboxes support arrow keys for internal navigation.
- [ ] **Skip links**: Pages with repeated navigation include a "Skip to main content" link as the first focusable element.
- [ ] **Custom widgets**: Any custom interactive widget (non-native HTML) implements the full keyboard contract of the equivalent ARIA pattern.
- [ ] **No mouse-only interactions**: Hover-triggered functionality has a keyboard equivalent (focus or explicit toggle).

---

## Level 2: Screen Reader Support

- [ ] **Semantic HTML first**: Use `<button>`, `<nav>`, `<main>`, `<article>`, `<section>`, `<dialog>` before reaching for ARIA roles.
- [ ] **Headings hierarchy**: Exactly one `<h1>` per page; heading levels do not skip (no `<h1>` followed by `<h3>`).
- [ ] **Landmarks**: Page has identifiable `<header>`, `<nav>`, `<main>`, `<footer>` landmarks. Multiple landmarks of the same type have `aria-label`.
- [ ] **Form labels**: Every `<input>`, `<select>`, `<textarea>` has a visible `<label>` (or `aria-label`/`aria-labelledby` when label is visually implicit).
- [ ] **Images**: Informative images have descriptive `alt` text. Decorative images use `alt=""` or `role="presentation"`.
- [ ] **Live regions**: Dynamic content updates (toasts, alerts, form errors, chat messages) use `aria-live="polite"` or `aria-live="assertive"`.
- [ ] **Link and button text**: No "click here" or "read more" without surrounding context. Use descriptive text or `aria-label`.
- [ ] **Table markup**: Data tables use `<th>` with `scope` attributes. Layout tables are avoided; if unavoidable, use `role="presentation"`.
- [ ] **SVG accessibility**: Inline SVGs have `<title>` and `role="img"` for informative icons, or `aria-hidden="true"` for decorative ones.

---

## Level 3: Contrast and Visual Perception

- [ ] **Body text contrast**: 4.5:1 minimum contrast ratio against background (WCAG AA).
- [ ] **Large text contrast**: 3:1 minimum for text 18pt+ (or 14pt+ bold) (WCAG AA).
- [ ] **UI component contrast**: 3:1 minimum for interactive component boundaries (button borders, input outlines, focus rings) against adjacent colors.
- [ ] **Non-text contrast**: Graphical objects and icons that convey meaning meet 3:1 against adjacent background.
- [ ] **Placeholder text**: If placeholder text is the only label (not recommended), it must meet 4.5:1 contrast.
- [ ] **Disabled states**: Disabled elements are exempt from contrast requirements but must still be visually distinguishable from enabled states.
- [ ] **High contrast mode**: UI remains usable in Windows High Contrast / forced-colors mode (test with `@media (forced-colors: active)`).

---

## Level 4: Focus Management

- [ ] **Visible focus indicator**: All focusable elements show a visible focus ring (minimum 2px, 3:1 contrast against adjacent colors per WCAG 2.4.11).
- [ ] **Focus on route change**: After client-side navigation, focus moves to the new page heading or main content area.
- [ ] **Focus on modal open**: When a modal opens, focus moves to the first focusable element inside (or the modal container).
- [ ] **Focus on modal close**: When a modal closes, focus returns to the element that triggered it.
- [ ] **Focus on dynamic content**: When content is added dynamically (accordion expand, inline edit activation), focus moves to the new content or remains logical.
- [ ] **Focus on deletion**: When a list item is removed, focus moves to the next item (or the previous if last).
- [ ] **No focus loss**: Focus never moves to `<body>` or disappears after any user action.
- [ ] **tabindex discipline**: Only use `tabindex="0"` (add to tab order) or `tabindex="-1"` (programmatic focus only). Never use `tabindex > 0`.

---

## Level 5: ARIA Attributes

Use ARIA only when native HTML semantics are insufficient. Incorrect ARIA is worse than no ARIA.

- [ ] **Roles match behavior**: `role="button"` elements behave as buttons (keyboard, click). `role="dialog"` elements trap focus.
- [ ] **States updated**: `aria-expanded`, `aria-selected`, `aria-checked`, `aria-pressed` reflect current state, not just initial state.
- [ ] **Required properties present**: `role="combobox"` has `aria-expanded` and `aria-controls`. `role="slider"` has `aria-valuemin`, `aria-valuemax`, `aria-valuenow`.
- [ ] **No redundant ARIA**: Do not add `role="button"` to `<button>`, `role="link"` to `<a href>`, or `aria-label` that duplicates visible text.
- [ ] **aria-describedby for complex controls**: Error messages, help text, and validation hints linked via `aria-describedby`.
- [ ] **aria-hidden used correctly**: `aria-hidden="true"` only on content that is truly decorative or duplicated. Never on focusable elements.
- [ ] **Menus**: `role="menu"` and `role="menuitem"` only for application-style menus, not navigation link lists.

---

## Level 6: Touch Targets

- [ ] **Minimum size**: Touch/click targets are at least 44x44 CSS pixels (WCAG 2.5.5 AAA) or 24x24 CSS pixels minimum (WCAG 2.5.8 AA).
- [ ] **Spacing**: Adjacent touch targets have at least 8px spacing to prevent mis-taps.
- [ ] **Inline links**: Inline text links are exempt from size requirements but should have sufficient line-height (1.5+) for tap accuracy.
- [ ] **Close buttons**: Dismiss/close buttons (toasts, modals, banners) are at least 44x44px. Small "X" icons are not sufficient.
- [ ] **Icon-only buttons**: Icon buttons have a minimum 44x44px hit area even if the visual icon is smaller (use padding).

---

## Level 7: No Color-Only Encoding

- [ ] **Form errors**: Error state indicated by icon, text, and border -- not just red text.
- [ ] **Status indicators**: Success/warning/error states use icons or patterns in addition to color.
- [ ] **Charts and graphs**: Data series distinguished by pattern, label, or shape -- not only by color.
- [ ] **Links in body text**: Links are underlined or have a non-color visual distinction (underline on hover alone is insufficient).
- [ ] **Required fields**: Required status indicated by text ("Required") or symbol (*), not just color.
- [ ] **Badges and tags**: Status badges include text labels, not just color coding.

---

## Level 8: Motion and Animation

- [ ] **Reduced motion**: All animations, transitions, and auto-playing content respect `prefers-reduced-motion: reduce`.
- [ ] **No auto-play**: Content that auto-plays (carousels, videos) has visible pause/stop controls.
- [ ] **Parallax and scroll effects**: Removed or simplified under `prefers-reduced-motion`.
- [ ] **Flash content**: No content flashes more than 3 times per second (seizure risk per WCAG 2.3.1).
- [ ] **Loading animations**: Spinners and skeleton screens are subtle; no large-area pulsing that may trigger vestibular discomfort.
- [ ] **Transition duration**: Functional transitions (modals, drawers, tooltips) stay under 300ms. Decorative transitions are optional and motion-safe only.
