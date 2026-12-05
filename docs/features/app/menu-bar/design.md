# Menu Bar Item — design

> Applies [the design](../../../architecture/ARCHITECTURE.md) to ClaudeBar's
> item in the menu bar. Users: [README.md](README.md). What the label *says* is
> unchanged (`LabelContent`, [countdown-colon.md](countdown-colon.md)); this is
> about the item that shows it. It is the page's: no provider, login or quota
> is involved, so nothing in the canonical tree changes.

## The person and the moment

Mia [glances at the menu bar](../../../architecture/USER_JOURNEYS.md) and reads
*38%*, amber. To her there is one thing up there: **ClaudeBar's menu bar
item**. It shows how much she has left, it is always there, and clicking it
opens ClaudeBar. She has no word for a placeholder, a wipe or a restore, and
she shouldn't need one: she only ever meets them when they go wrong. The item
turns blank ([#258](https://github.com/tddworks/ClaudeBar/issues/258)), stops
updating after sleep ([#192](https://github.com/tddworks/ClaudeBar/issues/192)),
takes the app down ([#281](https://github.com/tddworks/ClaudeBar/issues/281)), or
spins until macOS kills it ([#313](https://github.com/tddworks/ClaudeBar/issues/313),
[#727](https://github.com/tddworks/ClaudeBar/issues/727)).

## The words

| Word | Means |
|---|---|
| **menu bar item** | ClaudeBar's place on the right of the menu bar (Apple: a *menu bar extra*; AppKit: an `NSStatusItem`). One per app |
| **label** | what the item shows: the readouts or the status icon ([README](README.md#what-the-label-shows)) |
| **popover** | what opens under the item: `MenuContentView` |

## What she expects, and who keeps it

| Law | Owner |
|---|---|
| **the item is always there**: it exists from launch to quit and always shows a label, never blank, never for a moment. ClaudeBar is the only writer of its pixels | `MenuBarItem` |
| **it shows the latest label**, within about a second, and never as a stream of writes ([#281](https://github.com/tddworks/ClaudeBar/issues/281)): the first change goes out at once, later ones in the same second replace the pending one | `StatusItemWriteGate` |
| **nothing can loop**: the item is written only when its label changed. Nothing else writes it, so nothing writes back | `MenuBarItem` |
| **clicking it opens ClaudeBar**: the popover opens under the item and closes on a click outside it, on Esc, or from the popover's own close. `claudebar://open` opens the same popover | `MenuBarItem` |
| **Settings can always be found again**: ClaudeBar has no Dock icon and no place in ⌘Tab, so a Settings window covered by another app's window could only be reached through the gear again. While Settings is open ClaudeBar is a regular app, in ⌘Tab and the Dock; once it closes, ClaudeBar is back in the menu bar only | `AppSwitcherPresence` |
| **it keeps updating after sleep** ([#192](https://github.com/tddworks/ClaudeBar/issues/192)): the label is drawn by ClaudeBar, never hosted by a SwiftUI scene that can stop re-evaluating | `MenuBarItem` · `StatusItemLabelDriver` |

## Why the item changes owner

Today the item belongs to SwiftUI's `MenuBarExtra`. Its label is a 1×1
transparent placeholder, and ClaudeBar draws the real label into the same
`button.image` behind its back:

```
now                                                    one owner
MenuBarExtra ──placeholder──┐                          LabelContent ──► StatusItemLabelDriver (draws)
                            ├──► button.image                                │
Label driver ──our image────┘    two writers                                 ▼
   ▲  KVO: put ours back                               MenuBarItem ──► NSStatusItem  (only writer)
   └── StatusItemImageRestoreGate (bounds the fight)        └── click ──► popover (MenuContentView)
```

With two writers every law needs a guard: the restore observer, a gate that
counts restores and pauses after a storm (leaving the item blank, which
breaks the first law), a repaint around the popover, a watchdog that looks
for the item through a private key because the library can hand over the
wrong one, and MenuBarExtraAccess to reach the item at all. Each guard is
right on its own; together they referee a fight that shouldn't happen. With
one owner the first three laws hold by construction, and the guards go.

## Pieces

| Piece | Where | One job |
|---|---|---|
| `MenuBarItem` | `Sources/App/MenuBar/MenuBarItem.swift` | owns the `NSStatusItem` it creates at launch: shows a label image (through `StatusItemWriteGate`), only when it changed; opens and closes the popover |
| `AppSwitcherPresence` | `Sources/App/MenuBar/AppSwitcherPresence.swift` | the activation policy: `.regular` while Settings is open, `.accessory` otherwise; told by the Settings window's appearing and disappearing |
| `MenuBarPanel` | `Sources/App/MenuBar/MenuBarPanel.swift` | the panel under the item that hosts `MenuContentView` while open: where it sits, its size, and when it closes |
| `StatusItemLabelDriver` | `Sources/App/StatusItemLabelDriver.swift` | unchanged in what it draws (`LabelContent` → image); tells `MenuBarItem` to show it instead of reaching into a button |
| `StatusItemWriteGate` | `Sources/App/StatusItemWriteGate.swift` | unchanged (#281) |
| Composition | `ClaudeBarApp` / `AppDelegate` | creates the item at launch; `claudebar://open` tells it to open. Settings, now the only SwiftUI scene, opens only when asked (`.defaultLaunchBehavior(.suppressed)`), and closing it never quits ClaudeBar (`applicationShouldTerminateAfterLastWindowClosed`) |

Goes away: the `MenuBarExtra` scene and its placeholder label,
MenuBarExtraAccess, `StatusItemImageRestoreGate` and its tests, the image
observer and `reassertPresentation()`, the attach lifecycle (watchdog,
`drawableStatusItem()`'s private `statusItem` key). The URL handler is wired
where the app starts, not in a label's `onAppear`.

## Tests

Named for what she sees. `MenuBarItemTests` run on a fake button and popover
(`MenuBarButton`, `MenuBarPopover`), so no test touches the real menu bar;
`MenuBarPanelTests` open the real panel under a stand-in item:

- `should show the label from the moment ClaudeBar starts`
- `should keep showing the label when the popover opens and closes`
- `should write the label only when it changed`
- `should open ClaudeBar on a click and close it on the next`
- `should size the popover to ClaudeBar's content` · `should open just under the item` · `should stay under the menu bar when its content grows` · `should draw ClaudeBar's content`
- `should keep running when Settings, its last window, closes`
- the #281 write-gate tests stay

## To check before building

The popover is the part `MenuBarExtra` gave for free. Check by hand, against
today's build, before the old scene goes:

| Check | Why |
|---|---|
| the panel sits under the item, the size `.window` style gave it, on the screen whose menu bar was clicked | several displays, *Displays have Separate Spaces* ([#258](https://github.com/tddworks/ClaudeBar/issues/258)) |
| it closes on a click outside, Esc, switching Spaces; it opens over a full-screen app | `.window` style did this |
| text fields in the popover take typing; the popover doesn't steal focus from the app she was in more than today | the panel's activation |
| the item keeps its place in the menu bar, and her *Allow in the Menu Bar* choice (System Settings → Menu Bar) still applies | a new item identity could move it or reset that choice once; give it a stable `autosaveName` |
| the label under every theme, light and dark menu bars, two displays with different backing scales | the #727 setup |

## Not done, and why

| Instead | Why not |
|---|---|
| keep the restore gate, tuned (#731, #735) | it trades a blank item for a calm CPU; she accepts neither |
| keep `MenuBarExtra`, draw the label in our own subview of its button | stops the image fight, but SwiftUI still owns the item: the attach workarounds and #192's dead hosting stay |
| give the `MenuBarExtra` label our image | that hosting is what stops updating after sleep (#192) |

## Slices

1. This design, confirmed (2026-12-03).
2. `MenuBarItem` and `MenuBarPanel` behind the fake status bar, with the tests above; the app switches to them and the pieces under *Goes away* are deleted in the same PR, with the checks above done by hand and screenshots on mock data.
3. `countdown-colon.md` keeps only the label's own laws (the colon, the write gate); the restore-gate section moves here as history in *Why the item changes owner*.
