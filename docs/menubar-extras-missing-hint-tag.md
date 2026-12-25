# Menu bar extras: missing hint tag (KeePassXC) — research notes

Date: 2026-12-24
Symptom: the KeePassXC status item in the menu bar sometimes gets no hint tag in
Hint-mode, while everything else on screen does. Reported in `todo.md`
("for some reason keeapassxc menu cion doesnt draw tag").

**Status: intermittent, not always reproducible.** The tag drew correctly during
testing. Root cause not confirmed. Findings and the main suspected cause are
below so this doesn't have to be re-investigated from scratch.

## Code path

Status items (right side of the menu bar) come from
`ViMac-Swift/Accessibility/HintMode/QueryMenuBarExtrasService.swift`:

```swift
let apps = Application.all()                       // AXSwift; skips .prohibited apps
for app in apps { app.messagingTimeout = 0.05 }    // line 21 — 50 ms budget
let menubarsOptional: [UIElement?] = apps.map({ app in
    return try? app.attribute(.extrasMenuBar)      // failure swallowed -> app contributes nothing
})
```

These elements are emitted straight into the hint stream from
`HintModeQueryService.swift:50`, **not** through `ElementTree`, so the
`isHintable` / action checks do not apply to them. If the element initializes at
all, it gets a tag. So a missing tag means one of:

| # | Cause | Where |
|---|---|---|
| a | `AXExtrasMenuBar` query failed or timed out | `QueryMenuBarExtrasService` |
| b | `AXChildren` of the extras menu bar failed | same |
| c | `Element.initialize` returned nil (needs AXSize, AXPosition **and** AXRole) | `Element.swift:22-37` |
| d | Element found but positioned off-screen | `HintsViewController.renderHint` |
| e | App excluded from `Application.all()` | AXSwift `Application.swift:37` |

## Main suspect: cold-accessibility-tree timeout

KeePassXC is Qt, and Qt builds its accessibility tree lazily on the first request
from an AX client. The first `AXExtrasMenuBar` after that connection goes cold can
take longer than the 50 ms budget, and then it is cached.

Measured against KeePassXC 2.7.12 on macOS 15.7.4, single 1440×900 display:

| condition | result |
|---|---|
| first query after cold state | **105 ms, error `-25204` = `kAXErrorCannotComplete`** |
| same query repeated immediately | 0 ms, success |
| 150 repeats @ 0.05 s (warm) | 0 failures, slowest 56 ms |
| 150 repeats @ 0.5 s (warm) | 0 failures, slowest 0 ms |

That error code is the thing to look for. `-25204` is what a too-short
`AXUIElementSetMessagingTimeout` produces when the target process doesn't answer
in time — it is *not* "the app has no status item". Expected cold states: app
launch, window hidden to tray, long idle, AX connection dropped.

Because extras are a separate source from the window tree, and the failure is
swallowed by `try?`, only that single tag goes missing while the rest of
Hint-mode works normally — which matches the reported symptom.

Could not reproduce end-to-end with Vimac itself: 12 real activations and 30
scripted activations of the full sweep all drew the tag, because the connection
was already warm from earlier queries. The bug needs a cold connection, which is
hard to force on a machine in active use.

## Secondary suspects (not eliminated)

- **Hidden Bar** (`com.dwarvesv.minimalbar`) was running during testing. When
  collapsed it pins items to negative x — `KeePassXC x=-669`, `Rectangle x=-559`,
  `Shottr x=-585`, `Dictation x=-643` were all observed while `AXExtrasMenuBar`
  still reported them correctly. A tag for such an item renders off-screen, which
  looks exactly like "no tag". If missing tags correlate with the left side of the
  Hidden Bar divider, this is the cause instead of the timeout.
- **`Application.all()` skips `.prohibited` apps.** A tray-only app that stays
  prohibited is never queried, so its icon can never get a tag. Not the cause here
  — KeePassXC reports `regular`/Foreground even with its window hidden (checked
  with `lsappinfo`), and no prohibited process on this machine owned a status
  item.
- **`Element.initialize` is strict** — an item missing AXSize/AXPosition/AXRole is
  dropped silently. Not observed for KeePassXC, whose item reports
  `pos (951, 0) size (24, 24)` with action `AXPress`.

## Verified facts about the current setup

- KeePassXC's tray item is discoverable and on-screen:
  `AXExtrasMenuBar` → one `AXMenuBarItem` at `(951, 0)`, `24×24`, `AXPress`.
  `CGWindowList` agrees: `owner=KeePassXC name=Item-0 layer=25 x=948 w=30 h=24`.
- A screenshot of a real Hint-mode activation showed tags on both the KeePassXC
  icon (~953 pt) and Vimac's own (~980 pt). So the everyday path works.

## If this comes back

A fix was prototyped and then reverted (not implemented): keep the 0.05 s sweep,
then retry only the apps that returned `kAXErrorCannotComplete` once with ~0.5 s,
so lazy-tree apps get a second chance while genuinely hung apps cost just one
extra timeout. Alternatives: raise the extras timeout to ~0.3 s (one line, but a
hung app then costs 6× longer per activation), or cache resolved extras children
per PID across activations (fastest, needs invalidation).

Verification that would settle it: quit KeePassXC, relaunch, activate Hint-mode
immediately, screenshot, and detect the yellow tag near x≈951 — repeated over
several cold cycles. Requires a build with the timeout instrumentation in place.

## Unrelated note for newer macOS

`QueryNotificationCenterItemsService` filters by
`bundleIdentifier == "com.apple.notificationcenterui"`. On macOS 26 the clock and
now-playing moved to `com.apple.MenuBarAgent` / Control Center, so system menu
extras coverage on newer OS versions needs a separate look.
