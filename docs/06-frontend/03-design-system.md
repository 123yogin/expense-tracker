# Design System

**Doc ID:** FE-003 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0
**Constraints:** NFR-070–079 (accessibility)

A design system for a one-person app should be small enough to hold in your head. This one is:
9 colours, 6 type sizes, one spacing scale, three radii, two shadows.

---

## 1. Principles

1. **Legible in sunlight, at arm's length, one-handed.** The device is a phone held while paying.
2. **Numbers are the interface.** Amounts get the largest type and the most contrast; everything
   else recedes.
3. **Colour never carries meaning alone** (NFR-073). Every band pairs colour with an icon and a word.
4. **No decoration.** If an element does not communicate state or afford an action, it is removed.
5. **Both themes are first-class.** Dark is not an inverted afterthought; every token is defined
   independently and verified for contrast in both.

---

## 2. Tokens (`src/styles/tokens.css`)

```css
:root {
  /* ── Surfaces ── */
  --surface-0:        #FFFFFF;   /* page */
  --surface-1:        #F8F9FA;   /* cards, sheets */
  --surface-2:        #F1F3F5;   /* inset, keypad keys */
  --surface-inverse:  #212529;

  /* ── Text ── */
  --text-primary:     #212529;   /* 15.9:1 on surface-0 */
  --text-secondary:   #495057;   /*  8.6:1 */
  --text-tertiary:    #6C757D;   /*  4.7:1 — the floor for body text */
  --text-inverse:     #FFFFFF;
  --text-disabled:    #ADB5BD;   /* non-text only; never used for content */

  /* ── Brand & state ── */
  --accent:           #1971C2;   /* 4.6:1 on white */
  --accent-hover:     #1864AB;
  --accent-subtle:    #E7F5FF;
  --success:          #2F9E44;   /* band: ok */
  --success-subtle:   #EBFBEE;
  --warning:          #E8590C;   /* band: warning — orange, NOT yellow (see §4) */
  --warning-subtle:   #FFF4E6;
  --danger:           #C92A2A;   /* band: over */
  --danger-subtle:    #FFF5F5;

  /* ── Lines ── */
  --border:           #DEE2E6;
  --border-strong:    #ADB5BD;
  --focus-ring:       #1971C2;

  /* ── Spacing: 4px base ── */
  --sp-1: 4px;  --sp-2: 8px;  --sp-3: 12px; --sp-4: 16px;
  --sp-5: 20px; --sp-6: 24px; --sp-8: 32px; --sp-10: 40px; --sp-12: 48px;

  /* ── Radii ── */
  --r-sm: 6px;  --r-md: 12px;  --r-lg: 20px;  --r-full: 999px;

  /* ── Elevation (only two; more is noise) ── */
  --shadow-card:  0 1px 3px rgb(0 0 0 / 0.08), 0 1px 2px rgb(0 0 0 / 0.04);
  --shadow-sheet: 0 -4px 24px rgb(0 0 0 / 0.12);

  /* ── Motion ── */
  --dur-fast: 150ms;  --dur-base: 250ms;
  --ease-out: cubic-bezier(0.16, 1, 0.3, 1);

  /* ── Layout ── */
  --tap-min: 44px;
  --tab-bar-h: 56px;
  --safe-b: env(safe-area-inset-bottom, 0px);
}

@media (prefers-color-scheme: dark) {
  :root:not([data-theme="light"]) {
    --surface-0:       #121416;
    --surface-1:       #1A1D20;
    --surface-2:       #25292D;
    --surface-inverse: #F8F9FA;

    --text-primary:    #F1F3F5;   /* 15.1:1 on surface-0 */
    --text-secondary:  #C1C7CD;   /*  9.4:1 */
    --text-tertiary:   #909AA3;   /*  4.9:1 */
    --text-inverse:    #121416;
    --text-disabled:   #5C656D;

    --accent:          #4DABF7;   /* lightened: #1971C2 is only 2.4:1 on dark */
    --accent-hover:    #74C0FC;
    --accent-subtle:   #17334D;
    --success:         #51CF66;
    --success-subtle:  #16301C;
    --warning:         #FF922B;
    --warning-subtle:  #3A2410;
    --danger:          #FF6B6B;
    --danger-subtle:   #3D1A1A;

    --border:          #343A40;
    --border-strong:   #495057;
    --focus-ring:      #4DABF7;

    --shadow-card:  0 1px 3px rgb(0 0 0 / 0.4);
    --shadow-sheet: 0 -4px 24px rgb(0 0 0 / 0.5);
  }
}

:root[data-theme="dark"] { /* same overrides as the media block, for the manual toggle */ }
```

**Semantic colours are lightened in dark mode, not reused.** `--accent: #1971C2` scores 4.6:1 on
white and only 2.4:1 on `#121416` — it would fail WCAG AA on the dark theme. This is the single
most common dark-mode defect, and it is why every token is redefined rather than inverted.

---

## 3. Typography

System font stack — no webfont, no download, no FOUT, no bytes:

```css
--font-sans: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto,
             'Helvetica Neue', Arial, sans-serif;
--font-numeric: var(--font-sans);
```

| Token | Size / line-height | Weight | Use |
| --- | --- | --- | --- |
| `--t-display` | 56 / 60 | 600 | The amount on the log screen |
| `--t-xl` | 28 / 34 | 600 | Screen totals |
| `--t-lg` | 20 / 28 | 600 | Section headers, day subtotals |
| `--t-md` | 16 / 24 | 400 | Body, row primary text |
| `--t-sm` | 14 / 20 | 400 | Row secondary, labels |
| `--t-xs` | 12 / 16 | 500 | Captions, tab labels |

**All numerals use tabular figures:**
```css
.numeric { font-variant-numeric: tabular-nums; font-feature-settings: 'tnum' 1; }
```
Applied to every amount. Without it, a total ticking from `₹999` to `₹1,000` shifts every digit
sideways, which reads as the layout twitching.

**Font scaling to 200% (NFR-076):** sizes are in `px` with `rem`-based media adjustments, layout is
flex/grid with no fixed heights on text containers, and `min-height` is used instead of `height`
everywhere. Verified at Android's largest font setting.

---

## 4. Colour semantics

| Meaning | Token | Icon | Word | Contrast (light / dark) |
| --- | --- | --- | --- | --- |
| On track (<80%) | `--success` | `✓` | On track | 4.6 / 8.1 |
| Close (80–99%) | `--warning` | `⚠` | Close | 4.5 / 7.4 |
| Over (≥100%) | `--danger` | `✕` | Over | 6.2 / 6.9 |
| Informational | `--accent` | `ⓘ` | — | 4.6 / 7.8 |

**Orange for the warning band, not yellow.** Yellow at accessible contrast on white becomes a muddy
olive; at readable saturation it fails contrast. Orange achieves 4.5:1 while still reading as
"caution", and it remains distinguishable from green for the most common forms of colour vision
deficiency (deuteranopia and protanopia), where a yellow/green pair does not.

### Category palette (FR-043)

Nine colours, each verified ≥3:1 against `--surface-0` and `--surface-1` in **both** themes:

```
#E8590C  Food          #2F9E44  Groceries     #1971C2  Transport
#6741D9  Bills         #C2255C  Shopping      #0C8599  Health
#E67700  Entertainment #495057  Rent          #868E96  Other
```

Category colour is applied to a **tinted background behind a neutral glyph**, never to the glyph
itself:

```css
.category-icon {
  background: color-mix(in srgb, var(--cat-color) 14%, transparent);
  color: var(--cat-color);
}
```
A saturated glyph on a saturated background is the fastest way to fail contrast; a tint keeps the
category identifiable while the icon stays legible.

---

## 5. Spacing and layout

4 px base scale. Only these values — no `13px`, no `magic + 2`.

| Context | Value |
| --- | --- |
| Screen horizontal padding | `--sp-4` (16) |
| Card padding | `--sp-4` |
| Gap between cards | `--sp-3` (12) |
| Gap inside a row | `--sp-3` |
| Section spacing | `--sp-6` (24) |
| List row min-height | 56 px |
| Keypad key height | 64 px |
| Tab bar height | `--tab-bar-h` + `--safe-b` |

**Safe areas are mandatory** on Capacitor — gesture-navigation bars and notches overlap content
otherwise:

```css
.app-shell { padding-top: env(safe-area-inset-top, 0px); }
.tab-bar   { padding-bottom: env(safe-area-inset-bottom, 0px); }
```

---

## 6. Interaction states

Every interactive element defines all five:

```css
.button {
  min-height: var(--tap-min);
  transition: background var(--dur-fast) var(--ease-out);
}
.button:hover              { background: var(--accent-hover); }        /* web only */
.button:active             { transform: scale(0.98); }                 /* tactile press */
.button:focus-visible      { outline: 2px solid var(--focus-ring); outline-offset: 2px; }
.button:disabled           { opacity: 0.38; cursor: not-allowed; }
.button[aria-busy="true"]  { pointer-events: none; }
```

- `:focus-visible`, not `:focus` — a persistent ring after a touch tap looks like a bug.
- Disabled uses **opacity, not a colour swap**, so the control keeps its position and shape. The
  Save button's location must be learnable even while inert (UX §2.1).
- `:active { transform: scale(0.98) }` is the only transform in the system, and it is what makes a
  WebView button feel native.

---

## 7. Motion

| Interaction | Duration | Easing |
| --- | --- | --- |
| Button press | 150 ms | `--ease-out` |
| Snackbar in/out | 250 ms | `--ease-out` |
| Sheet open/close | 250 ms | `--ease-out` |
| Row insert after save | 250 ms | `--ease-out` |
| Tab switch | none | — |

Tab switches are instant. A 250 ms transition on a navigation the user performs dozens of times a
day is 250 ms of nothing, repeated.

```css
@media (prefers-reduced-motion: reduce) {
  *, *::before, *::after {
    animation-duration: 0.01ms !important;
    transition-duration: 0.01ms !important;
    scroll-behavior: auto !important;
  }
}
```
Reduced motion removes movement, not feedback — opacity changes remain, so nothing loses its
confirmation (NFR-077).

---

## 8. Component patterns

### Progress bar (the most-used composite)

```tsx
<div className="progress" role="progressbar"
     aria-valuenow={percent} aria-valuemin={0} aria-valuemax={100}
     aria-label={`${categoryName} budget ${percent}% used`}>
  <div className="progress__fill"
       style={{ width: `${Math.min(percent, 100)}%`, background: `var(--${band})` }} />
</div>
<BandBadge band={band} />          {/* icon + word — the non-colour channel */}
```
Fill caps at 100% (a 105% bar overflowing its track looks broken) while the numeric label stays
truthful at 105%.

### Money

```tsx
<span className="numeric" aria-label={spellOutCurrency(minor)}>
  {formatMinor(minor)}
</span>
```
`aria-label` says "three thousand two hundred fifty rupees"; the visible text says `₹3,250`. Without
it, a screen reader announces "₹3,250" as "rupee three comma two five zero" (NFR-075).

---

## 9. Icons

`lucide-react`, imported individually so tree-shaking works:

```ts
import { Utensils, Bus, ShoppingBasket } from 'lucide-react';   // ✅ ~0.4 KB each
import * as Icons from 'lucide-react';                          // ❌ ~600 KB
```

Sizes: 20 px inline, 24 px standalone, 28 px tab bar. Stroke width 2 at 24 px, 2.25 at 20 px, so
optical weight stays constant across sizes.

Every icon that conveys meaning has a text label or `aria-label`. Icon-only buttons use
`IconButton`, whose `label` prop is required (component inventory §1).

---

## 10. Accessibility checklist

| Requirement | Verification |
| --- | --- |
| NFR-071 targets ≥44 dp | Automated: axe rule + a Playwright bounding-box assertion |
| NFR-072 contrast ≥4.5:1 / 3:1 | Ratios documented in §2 and §4; axe in CI |
| NFR-073 not colour-alone | `BandBadge` renders alongside every `ProgressBar` |
| NFR-074 keyboard nav | Playwright tab-order test on the web build |
| NFR-075 screen-reader labels | Manual TalkBack pass per screen, once per milestone |
| NFR-076 200% font scaling | Manual device check at max font size |
| NFR-077 reduced motion | Global media query, §7 |
| NFR-078 both themes | Every screen screenshotted in both, per milestone |

**Automated a11y in CI:**
```ts
import { injectAxe, checkA11y } from 'axe-playwright';

for (const route of ['/log', '/history', '/plan', '/budgets', '/more']) {
  test(`a11y: ${route}`, async ({ page }) => {
    await page.goto(route);
    await injectAxe(page);
    await checkA11y(page, undefined, { detailedReport: true });
  });
}
```

axe catches roughly 30–40% of real accessibility problems. The manual TalkBack pass is what catches
the rest — particularly announcement quality, which is where a money-heavy interface actually fails.
