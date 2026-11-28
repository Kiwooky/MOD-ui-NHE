# Phones: what we learned the hard way

Notes from getting NHE to run on an iPhone (Safari, and as a home screen app)
against a Pi with MODEP. Most of it is Safari behaviour that Chrome's phone
emulation does not reproduce, so it can't be caught in the browser pane alone.

## How NHE knows it's on a phone

- `Math.min(screen.width, screen.height) < 600` (controls.js, adapter, surface.js).
  A window's size doesn't count: a narrow desktop window is not a phone.
- MOD's page has no viewport tag, so a phone lays it out 980 px wide and shrinks
  that to fit. Upright that's a page about 2100 px tall; sideways about 450.
- `html.nhe-phone` (any way up), `html.nhe-phone-upright`, `NHE.upright()` (the
  phone layouts, scaled to the design's 390 px across: `--nhe-zoom`),
  `NHE.short()` (under 600 px tall: a phone sideways, a 5" screen).
- The bars mark their own state: `is-phone` (upright), `is-side` (a phone
  sideways), `is-gallery` (the gallery view on a phone).

## The viewport tag (adapter: "NHE's own viewport tag")

- On a phone NHE puts in `width=980, viewport-fit=cover` once, at start, and
  never takes it out or switches it. Same layout as no tag (980 is the phone's
  default), but the page runs under the notch; NHE's bars, builder and screens
  keep clear of it with `env(safe-area-inset-*)`. A phone without a notch
  reports 0 insets, so nothing changes there. No setting needed.
- **Removing the tag:** Safari keeps the scale and edges the page had with it.
  Leaving a settings screen left the builder zoomed in and under the notch.
- **Switching `viewport-fit` on and off** as screens opened (the old
  `mod.fullBleed`) made Safari lay out and redraw the whole page at a new scale
  at once, and on the iPhone that crashed the tab. `mod.fullBleed` is still
  called but changes nothing.
- **To have Safari fit the page again** (after a turn), write the tag's content
  again; the same content with a space added still counts.
- **A text field** in NHE: the phone zooms in on it and, as MOD cancels touch
  moves, nobody can pinch back out. While one has focus the tag gets
  `maximum-scale=` the current scale; it goes when the field lets go.

## Turning the phone

- iOS sends `orientationchange` before the new size, and the `resize` after it
  can still carry the old one (the turn is animated). Screens laid out for the
  wrong way up: bars gone, or in the wrong place.
- controls.js sends window resizes again at 150, 400 and 800 ms after a turn.
  Every screen listens for real window resizes (`e.target === window`) and
  skips one that doesn't change the size, so they're cheap.
- The adapter writes the viewport tag again 500 ms after a turn.

## Tab crashes (they looked like CSS bugs)

- **MOD's page unstyled** (its hidden dialogs all showing as plain HTML, NHE's
  start-up spinner over it) = Safari's page process crashed and Safari reloaded
  the page by itself; the reload didn't finish before boot.css's 12 s fallback
  showed MOD's page. Reloading by hand fixed it.
- **"A problem repeatedly occurred on …"** = it crashed again on the reload.
- **Safari's Web Inspector empties itself** when this happens: it lost the page.
  That's a sign of a crash, not of a script error.
- Almost certainly memory: iOS kills a tab that goes over its limit, and the
  peaks come when a lot is redrawn at once (opening a settings screen or the
  live surface, leaving the gallery).
- What we found and fixed (adapter `mod.coverBuilder`, while NHE's builder is the builder):
  - MOD's plugin strip (`#plugins-library`): one row ~25,000 px wide holding a
    picture of every installed plugin (~240 on MOD Desktop, 64 megapixels with
    everything else). MOD hides and shows it as its windows open and close.
    Now `display: none`; NHE's + dialog has its own list.
  - MOD's canvas (`#pedalboard-dashboard`, every pedal's working GUI): covered
    by NHE's builder but still drawn, and redrawn in full when the gallery
    hands the GUIs back. Now `visibility: hidden` (MOD still lays it out and
    measures it). The GUIs the gallery and the live faces borrow move out of it,
    so they still show.
- Measured in the pane: eight rounds of gallery, flip, settings and live
  surface left the DOM, the pictures and the JS heap where they started. So
  nothing in NHE's code piles up; the cost is graphics memory, which Chrome
  can't show and Safari's inspector loses on a crash.
- If crashes come back, look first for something large that is laid out or
  drawn although nobody sees it, and for anything redrawing the whole page at
  once.

## The debug readout (`?nhe-debug`)

- `http://patchbox.local/?nhe-debug` (features/debug): window and screen size,
  page scale, NHE's classes, zoom and bar sizes, both bars' boxes, the gallery,
  the viewport tag; the last events with the size each reported; how the page
  was loaded (`reload` = Safari reloaded it), which stylesheets failed; and the
  last lines from the page before (sessionStorage), so a crash's reload still
  shows what led up to it.
- Keep it cheap. Its first version (checking every 250 ms, reading every
  stylesheet's `cssRules`, which makes WebKit copy the sheet) crashed the tab on
  its own.

## SET → Screen size on a phone

- Sideways it enlarges the bars and screens (`is-scaled`). A 450 px tall page
  at 1.5 leaves dialogs about 300 px, and the + dialog's pedal list became a
  sliver. Dialogs use `--nhe-dialog-zoom` (`NHE.dialogZoom()`): the same factor,
  capped so they keep 480 px of height, never below 1.

## Testing in the browser pane

- Phone emulation (a phone's user agent, a phone-sized `screen`) only below 768
  px wide: use the mobile preset upright, 740 × 360 sideways. 844 × 390 reports
  a desktop screen.
- Screenshots show the 980 px page at 1:1, cropped. For a picture of the whole
  screen, scale `body` for the shot (`transform: scale(740 / innerWidth)`,
  `transform-origin: 0 0`) and undo it after.
- Adding a viewport tag with `initial-scale` in the pane leaves the pane's
  scale behind (innerHeight 941 instead of 477): reload before measuring.
- None of the crashes, and none of Safari's kept scales, happen in Chrome.
  Check those on the phone.
