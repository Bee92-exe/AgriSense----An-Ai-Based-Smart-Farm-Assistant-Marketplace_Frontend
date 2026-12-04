---
name: Patachitra Field
colors:
  primary: "#21386B"
  primaryDark: "#16264A"
  primaryContainer: "#DCE2F3"
  harvest: "#E9A21A"
  harvestContainer: "#FBEBC7"
  aiAccent: "#B5341A"
  aiContainer: "#FBE2D8"
  success: "#2C6B3F"
  warning: "#8A4B00"
  error: "#A31621"
  info: "#12587A"
  background: "#F7F1E3"
  surface: "#FFFCF3"
  surfaceSunken: "#EFE6D2"
  onSurface: "#181713"
  onSurfaceMuted: "#5B5344"
  outline: "#2A2822"
typography:
  display:
    fontFamily: HindSiliguri
    fontSize: 32
    fontWeight: 700
    lineHeight: 1.4
  title:
    fontFamily: HindSiliguri
    fontSize: 24
    fontWeight: 700
    lineHeight: 1.4
  subtitle:
    fontFamily: HindSiliguri
    fontSize: 20
    fontWeight: 600
    lineHeight: 1.5
  body:
    fontFamily: HindSiliguri
    fontSize: 18
    fontWeight: 400
    lineHeight: 1.6
  bodyDense:
    fontFamily: HindSiliguri
    fontSize: 16
    fontWeight: 400
    lineHeight: 1.5
  label:
    fontFamily: HindSiliguri
    fontSize: 18
    fontWeight: 600
    lineHeight: 1.3
  labelDense:
    fontFamily: HindSiliguri
    fontSize: 16
    fontWeight: 600
    lineHeight: 1.3
  caption:
    fontFamily: HindSiliguri
    fontSize: 16
    fontWeight: 400
    lineHeight: 1.5
  metric:
    fontFamily: HindSiliguri
    fontSize: 40
    fontWeight: 700
    lineHeight: 1.1
rounded:
  card: 16px
  tile: 20px
  chip: 999px
  field: 14px
  band: 28px
  sheet: 24px
spacing:
  xxs: 4px
  xs: 8px
  sm: 12px
  md: 16px
  lg: 24px
  xl: 32px
  xxl: 48px
---

## Overview

**Patachitra Field** is the visual identity of AgriSense: the palette and
structure of Bengali scroll painting (patachitra) and floor art (alpona) —
indigo, turmeric, lac vermilion, leaf green and peacock on rice paper, drawn
with chalk-black outlines.

Two things make it a system rather than a mood board:

1. **Outlines carry the edge, not shadows.** Every surface is a flat fill inside
   a 1dp ink rule. This is also what makes sunlight mode possible: high contrast
   widens the same rule to 2dp and swaps the fills, so one widget set serves both
   themes.
2. **Bangla first.** The type scale is built for Bengali conjuncts and reph:
   body starts at 18, nothing user-facing goes below 16, and line heights are
   generous. A Latin-only metric scale breaks this app.

The audience is a farmer holding a phone in daylight, often on a 2G connection,
sometimes reading at a distance. That is why the tap floor is 56dp and why every
number is paired with a word.

## Colors

Colours are **semantic roles**, never raw values — screens read
`context.palette.primary`, not `#21386B`. `AppPalette` is a `ThemeExtension`, so
high contrast substitutes every role at once.

| Role | Use |
| --- | --- |
| `primary` (indigo) | Navigation, primary actions, the first data series |
| `harvest` (turmeric) | Money, yield, the good-and-growing idea; always dark text |
| `aiAccent` (lac vermilion) | Anything a model produced — always with an explicit "AI" tag |
| `success` / `warning` / `error` | Verdicts, never decoration |
| `surface` / `surfaceSunken` | Cards and the wells inside them |
| `outline` | Every edge, at `borderWidth` |

**Contrast is a test, not an opinion.** `test/theme_contrast_test.dart` asserts
every text-on-fill pairing. Turmeric and vermilion fail as text, so chips use
the darkened inks (`onHarvestContainer`, `onAiContainer`).

## Typography

One family, `HindSiliguri`, bundled locally — a runtime font download would break
on a field connection and Bangla has no acceptable system fallback on Android.

| Token | Size / weight | Where |
| --- | --- | --- |
| `display` | 32 / 700 | Hero numbers in a dashboard header |
| `title` | 24 / 700 | Screen titles, section anchors |
| `subtitle` | 20 / 600 | Card headline, KPI value |
| `body` | 18 / 400 | The reading surface (news summary, article) |
| `bodyDense` | 16 / 400 | Dense staff rows |
| `label` / `labelDense` | 18·16 / 600 | Buttons, row titles |
| `caption` | 16 / 400 | Metadata, axis labels |
| `metric` | 40 / 700 | Gauge readout only |

Numbers always go through `AppFormat` so Bangla numerals and the ৳ sign are
consistent, and so an English build reads `1,200` where a Bangla build reads
`১,২০০`.

## Layout

An 8pt grid with a 4pt half-step (`Space`). Screen edge padding is 16. Two cards
side by side may not fall below 148dp wide; below that they stack.

**Dashboard composition** — every role dashboard follows the same vertical
rhythm, so a user who learns one understands the others:

1. **Hero** — who you are, in one line, with the two or three numbers that
   define today. Painted band, not a card.
2. **KPI band** — 2 or 4 tiles, each a number plus its word plus a delta.
3. **Primary visualisation** — the one chart that answers "how is it going":
   a trend for money/orders, a gauge for a single rate, a donut for a mix.
4. **Needs attention** — a short, ranked list with a verb ("উত্তর দিন",
   "স্টক যোগ করুন"), never a paragraph.
5. **Activity / detail** — the list the role actually works from.

A dashboard that only stacks text rows is not a dashboard. If a section has no
number, no trend and no state, it belongs on a detail screen, not here.

## Elevation & Depth

There is no shadow. Depth is expressed by (a) the ink rule, (b) one step of
surface tint, and (c) the painted header band. The only gradient allowed is the
inside of the hero band and the cover art on a feed card.

## Shapes

Cards 16, tiles 20, fields 14, chips and buttons fully rounded, the header band
28. Nothing is square-cornered; nothing is a perfect circle except the avatar
plate and the mic target.

## Motion & Micro-interaction

Fast and purposeful: 150ms for state changes, 200ms for sheets, 250ms for a
chart drawing in. Every animation consults `Motion.duration`, which returns zero
when the platform asks for reduced motion. Charts animate their reveal once, on
first build, and never loop.

## Voice & Content Strategy

Bangla first, English second, and never a bare number. "আজ ৩টি অর্ডার এসেছে"
beats "3". Actions are verbs the user performs, not nouns describing the system
("স্টক যোগ করুন", not "ইনভেন্টরি"). An AI result is always labelled as one.

## Components

### Charts (`lib/core/viz/`)

Hand-painted with `CustomPainter`, so they carry Bangla labels and the palette
directly and add no dependency.

| Widget | Answers |
| --- | --- |
| `TrendChart` | "Is this going up or down?" — area + line, 7 or 30 points |
| `VizBarChart` | "Which day/category is biggest?" — bars with a baseline |
| `DonutChart` | "What is it made of?" — 3–5 segments and a centre total |
| `Gauge` | "How good is this one rate?" — a single 0–100% fact |
| `Sparkline` | "Trend, without a section." — inside a KPI tile |
| `HeatStrip` | "When does this happen?" — 7 cells of intensity |

Rules: at most one `DonutChart` and one `Gauge` per screen; every chart has a
`Semantics` label that states the conclusion, not just the data; axis labels use
`caption` in `onSurfaceMuted`; series colours come from `chartSeries(palette)`
in order, so two charts on one screen never disagree about what indigo means.

### Cards

`AppCard` — flat surface, 1dp ink rule, 16 radius. A card holds one idea. A KPI
tile is a card with a number, a word and an optional delta; it is never wider
than two across on a 390dp screen.

## Do's and Don'ts

- **Do** put the number first and the explanation second.
- **Do** keep one accent per screen doing the pointing (usually `primary`).
- **Do** let a chart breathe: 16dp inside a card, 24dp between sections.
- **Don't** introduce a third fill colour to decorate a chart.
- **Don't** use `aiAccent` for errors, or `error` for an AI badge.
- **Don't** put a table of text where a bar chart would read in a glance.
- **Don't** animate anything a farmer must read.
