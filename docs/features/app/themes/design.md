# Themes — design

> Applies [the design](../../../architecture/ARCHITECTURE.md) to how ClaudeBar
> looks. Users: [README.md](README.md). The code is the reference for every
> property: `Sources/App/Theme/AppThemeProvider.swift`.

## The shape

- **A theme is a value**, one type implementing `AppThemeProvider`: its colours,
  gradients, corner radii, fonts and default status colours. It registers once
  in `ThemeRegistry.registerBuiltInThemes()`; nothing else lists themes.
- **Views ask the theme, never which theme.** A view reads
  `@Environment(\.appTheme)` and uses its properties — card backgrounds are
  `theme.cardGradient` and `theme.glassBorder`. A view that checks for the CLI
  or Christmas theme is the old system and is replaced, not extended.
- **A new property gets a default** in the protocol extension (`cardBorderWidth`
  is `1`, `cardShadow` is none), so adding one never edits every theme.
- **Shared colours live in `BaseTheme`**; a theme takes them by name instead of
  repeating the values.
- **What a theme says and draws is the theme's too**, never a branch on its id:
  the header's line under ClaudeBar (`tagline`), a status badge's words
  (`statusWord(for:)` — Platformer's HURRY UP! and GAME OVER) and their font
  (`badgeFont(size:)`), how a quota's bar
  is drawn (`progressStyle`: `.bar`, or `.blocks(10)` for Platformer), and how
  large a wide display font prints (`displayFontScale`), whether controls are
  round or square (`controlCornerRadius`, drawn through `controlShape`), the
  floor the action bar stands on (`groundHeight`), what heads the popover
  (`headerStyle`: `.scoreLine` puts a `ScoreLine` above the name and a ?
  block that refreshes in place of the status pill), which badges blink
  (`blinks(_:)`), the text on an accent fill (`textOnAccent`), a badge's
  corners (`badgeCornerRadius`) and the rivets in a card's corners
  (`cardRivetSize`, drawn by `.themeRivets()` on every popover card). A wrapper such as
  `StatusColorOverridingTheme` forwards every one, or the person's own status
  colours would quietly drop them.
- **An outlined theme** (`cardBorderWidth` above 1: Pop, Platformer) prints
  paper cards, inked pills and outlined big numbers — percentages and money
  alike (#499), and badges as round as its pills (`pillCornerRadius`). A
  bundled font is registered through `BundledFont`.
- **A theme's text style is the person's choice**: a theme that names one
  (`textStyleName`, Platformer's "Pixel") is resolved `styled(.themed)` or
  `styled(.classic)` from `AppSettings.themeTextStyle` (`app.themeTextStyle`
  in settings.json). Classic drops every face the theme bundles
  (`customFontName`, `displayFontName`, its badge face) and keeps the rest of
  the look. Settings shows the choice only for such a theme.
- **Views set text through `theme.font(size:weight:)`**, never
  `.system(…, design: theme.fontDesign)`, so a theme with `customFontName`
  (Platformer's Pixelify Sans) reaches every word; without one it is the
  same system font.

## Surfaces and backdrops

> Before this, about 30 views drew their own card (`theme.cardGradient` +
> `glassBorder`), views branched on `theme.isOutlined`, `MenuContentView`
> checked `theme.id == "christmas"` for its orbs, and the theme modifier chose
> a colour scheme from a `switch` over every theme id. Each new look (Liquid
> Glass is the first) edited all of them. Styles replace those branches, the
> way SwiftUI itself is extended (`ButtonStyle`, `LabelStyle`).

### The words

- A **surface** is anything a theme fills behind content. Every surface has
  a **role**, chosen by the view: `panel` (the popover itself), `card`,
  `pill` (tabs, badges, chips), `control` (round buttons), `segment` (a
  filter chip or picker segment), `track` (what segments or a row's bar sit
  in) and `status` (the header's pill, told its status colour as `tint`). A view says
  *what* the thing is (`.surface(.card)`) and never *how* it is drawn.
- A **surface style** draws a role in a shape. It is a protocol shaped like
  `ButtonStyle`: `makeBody(_ configuration: SurfaceConfiguration)`, where the
  configuration carries the role, the shape, the theme, the content, and
  whether it is **selected** (a chip or tab that is on, or the one main
  action) or **hovered**, as `ButtonStyle` is told `isPressed`. A view never
  draws "on" itself. A theme has exactly one style: `theme.surfaceStyle`
  (`.painted` by default).
- A **backdrop** is what the popover stands on: gradient and orbs, Christmas
  orbs, or nothing. It is the theme's `backdrop`, a view the theme builds.
- A theme's **colour scheme** is its own: `colorScheme` is `.dark`, `.light`,
  or `nil` to follow macOS. No list of theme ids decides it. It reaches the
  windows too (`WindowAppearance` sets the app's appearance), because a
  window's own material, which glass is made of, ignores the SwiftUI
  environment.

### The styles

| Style | Card | Pill / control | Panel | Used by |
|---|---|---|---|---|
| `PaintedSurfaceStyle` | `cardGradient`, `cardShadow`, a `cardBorderWidth` line of `glassBorder`, rivets when `cardRivetSize` | off: `glassBackground` (lit under the pointer); on: `accentGradient` with a glow. A segment that is on: `accentPrimary` at 22% under `textPrimary`; printed, inked and lettered in card paper | nothing: the backdrop shows | every theme until now. Pop's and Platformer's paper, ink and rivets are their values, not another style |
| `GlassSurfaceStyle` | regular Liquid Glass tinted black at 28% | interactive glass; a pill or segment that is on is lit white at 22%; a track is regular glass | clear glass the desktop bends through, top to bottom; the window goes clear and shadowless | Liquid Glass |

A printed style of its own comes only when a printed theme draws
differently from its values.

### The laws and their owners

| Law | Owner |
|---|---|
| Which role a thing is | the view: `.surface(.card)`, `.surface(.pill, in: Capsule())` |
| How a role is drawn | the theme's `surfaceStyle`; no view and no modifier branches on a style or a theme |
| A chosen segment's words read on its fill (contrast of 4.5:1 or more) in every built-in painted theme | `PaintedSurfaceStyle` |
| Which backdrop the popover stands on | the theme's `backdrop`; `MenuContentView` only places it |
| Light or dark, in the views and the windows | the chosen theme's `colorScheme`; the theme modifier applies it, `WindowAppearance` tells the app. System's is `nil`, so its windows keep following macOS |
| Which finish glass gets: Liquid Glass, material (before macOS 26) or solid (Reduce Transparency) | `GlassFinish`, told the OS and the setting |
| macOS 27 draws a near-black glass tint as opaque: clear glass over its own tint fill | `GlassFinish`, nowhere else |
| Glass is never cut by a label's bounds | a button's surface goes on the `Button`, not inside its label |

### Open for extension, closed for change

- **A new look is one new type.** Write a `SurfaceStyle`, use it from a theme,
  register the theme in `ThemeRegistry.registerBuiltInThemes()`. No view, no
  modifier and no other theme changes.
- **Wrappers forward the style.** `StatusColorOverridingTheme` passes
  `surfaceStyle`, `backdrop` and `colorScheme` through, so a person's status
  colours never drop the glass.
- Later, only if asked: `theme.surfaced(with:)`, the same theme with another
  style, which a "Liquid Glass over any theme" switch would use. Glass ships
  as its own theme, because paper and pixel themes are not drawn to be seen
  through.

### Pieces

| Piece | Holds |
|---|---|
| `Theme/Surface/SurfaceStyle.swift` | `SurfaceRole`, `SurfaceConfiguration`, the protocol, `AnySurfaceStyle` |
| `Theme/Surface/SurfaceModifier.swift` | `.surface(_:in:)`: reads `\.appTheme` and calls its style, nothing else |
| `Theme/Surface/PaintedSurfaceStyle.swift`, `GlassSurfaceStyle.swift` | one look each; `GlassFinish` beside the glass |
| `Theme/Surface/Backdrop.swift` | the default backdrop (gradient and orbs) |
| `Theme/Surface/WindowAppearance.swift` | the theme's light or dark, told to the app |
| `Theme/Themes/LiquidGlassTheme.swift` | the glass theme's colours, `surfaceStyle`, empty `backdrop` |

## Updates while a window is visible

`WindowFrameTicker` owns periodic view updates: it advances only while the
hosting window is visible and the caller has not paused it. In the popover it
also follows the presentation flag; the notch and Settings use their own
window's visibility. Closing a window with `orderOut` does not reliably call SwiftUI's
`onDisappear`, so the ticker observes the actual window as well. Reopening
starts the clock again with the current time.

The runner, snowfall, loading and sync indicators, blinking badges, shimmer
and live time labels use this clock. Sync indicators pause when syncing ends;
the loading, pulse, shimmer and refresh-block animations also pause with
Reduce Motion. No domain state or provider refresh depends on this clock.

## The runner

A theme may put a runner on its floor (`runner`, `nil` by default; only
Platformer has one). It lives in its own lane above the floor, which the
action bar stands on, so the popover grows by `runner.laneHeight`. Nobody
plays it: it shows the selected provider's status and nothing else. Mockup:
[living-level.html](../../../../design-concept/platformer-theme/living-level.html).

| Law | Owner |
|---|---|
| Which status it shows | `QuotaMonitor.selectedProviderStatus`, unchanged: the one the menu bar shows |
| How it moves for a status: strolls, walks, runs (and sweats), or falls in a pit | the theme: `runner.pace(for:)`, beside `statusWord(for:)` |
| Where it is, which way it faces, turning at the edges, the jump, the fall and the new runner after a reset | `RunnerLevel`, told the time, the pace and the lane's width |
| It jumps and a coin pops when a refresh finishes | the view tells `RunnerLevel.celebrate(at:)` when the ? block's `isSyncing` turns false; no new Monitor event |
| Reduce motion: it stands still, a coin still shows, the fall skips to GAME OVER | `RunnerLevel`, told `reduceMotion` by the view |
| No frames while the popover is closed | the view: `WindowFrameTicker` stops when the hosting window is hidden |

It never takes input (`allowsHitTesting(false)`), makes no sound and never
appears in the menu bar. It is original pixel art, like the ? block.

**The runner is the person's choice**, like the text style: a theme with a
runner is resolved `walking(true)` or `walking(false)` from
`AppSettings.themeRunnerShown` (`app.themeRunner` in settings.json, on by
default). Off, the theme has no `runner`, so the lane goes and the popover is
its old height; the rest of the level stays. Views never read the setting.
Settings shows the switch only for a theme with a runner.

## Imported terminal themes

An `.itermcolors` file becomes a theme in four steps, each its own piece:

| Step | Rule | Piece |
|---|---|---|
| parse | 16 ANSI colours plus background and foreground, or the import fails | `ITermColorsParser` → `TerminalColorScheme` |
| map | red → critical, green → healthy, yellow → warning, cyan and blue → the accents; cards and glass are derived from the background; text tiers from the foreground | `TerminalThemeGenerator` |
| keep | the parsed colours, not the file, as JSON in `~/.claudebar/themes/` | `ImportedThemeStore` |
| load | regenerated and registered at every launch, so a better mapping reaches old imports | `ThemeRegistry` |

Another terminal format is one more parser that produces a
`TerminalColorScheme`; the mapping and the theme don't change.

Status colours a person chooses sit on top of every theme:
[status colors design](../../quota/status-colors/design.md).
