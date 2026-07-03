# WireframeHUD — codebase context

Native ObjC/Metal live-wallpaper app in `WireframeHUD/`. Built per
`native-wallpaper-engine-spec.md` (repo root). Makefile build, CLT-only
(shaders compiled at runtime via `newLibraryWithSource`, no xcodebuild).
`make run` from `WireframeHUD/`. Deps: `brew install libvterm` (0.3.3).

## Architecture (event-driven; main thread except noted)

- `main.m` / `AppDelegate` — accessory app (LSUIElement), owns shared
  MTLDevice, GlyphAtlas, TerrainMesh, TerminalSession, FeedManager; one
  `DesktopWindow` per NSScreen (terminal on screens[0]); status item
  (waveform icon): Focus Terminal / Restart Shell / Refresh Feeds / Quit.
  Screen-change notifications rebuild windows (1s debounce); TerminalSession
  survives rebuilds. Telemetry notification → `mesh pushSample:` (activity =
  0.10 + cpu*0.80 + net/25MBps capped 0.25).
- `DesktopWindow` — borderless, level = desktop-icon+1, all-Spaces +
  stationary; `WFHContentView.hitTest` admits only TerminalView (rest of the
  wallpaper swallows clicks — documented tradeoff). Pauses MTKView when
  occluded. `canBecomeKeyWindow` only if it hosts the terminal.
- `HUDRenderer` (MTKView delegate, 30fps) — passes: scene→offscreen
  (particles additive, terrain line-list additive, terminal bg/cursor solids,
  text premult-alpha) → threshold ¼-res → blur H/V → composite to drawable.
  Bloom pulse `exp(-dt*1.7)` on non-telemetry feed updates only. Dynamic
  geometry always goes into *fresh* MTLBuffers (command buffer retains old
  ones) — no triple buffering needed. Terminal region: 13pt cells, ≤46% width
  / 30% height, bottom-left at (64,72)pt; resizes PTY on layout.
- Shaders in `Sources/Shaders/*.metal`, concatenated in fixed order
  (ShaderCommon first) at runtime. CPU struct mirrors in `WFHShaderTypes.h`
  — keep byte-identical (Particle 24B, TextVertex 32B, SolidVertex 32B).
- `TerrainMesh` — 110×90 grid, x∈±1.55 z∈[-1.35,1.15]; history[90] rolling
  activity (newest row 0 = near edge, z=1.15); target = amp·(0.15+0.85·fbm4)
  ·edgeFade·0.72, scroll +0.16/push; prev frozen at displayed mix on push;
  shader lerps over 1.6s smoothstep. `Noise.c` = classic Perlin, public
  domain table.
- `GlyphAtlas` — SF Mono 48px (Menlo per-glyph fallback), R8 texture,
  ASCII + box-drawing/blocks/arrows/°·×–—…▲▼; 10px cell pad. `TextBuilder`
  emits WFHTextVertex quads (y = baseline, top-left px coords).
- Feeds — `LiveFeed` base: dispatch timer at TTL on shared serial queue,
  disk cache warm start honoring remaining freshness, last-known-good on
  failure, placeholder offline; posts `WFHFeedUpdatedNotification` (main).
  Subclasses: weather(wttr.in 1800s), iss(60s), astros(3600s),
  apod(DEMO_KEY, 429s expected), spaceflight, hackernews(multi-request
  override), lobsters, zen(300s), telemetry(5s, `persistsToCache=NO`, all
  native APIs; proc times are mach ticks → timebase-converted, empirically
  verified 125/3 on this M-series). Cache: `FeedCache` singleton →
  `~/Library/Caches/WireframeHUD/data.json` (`storeValue:forKey:` — renamed
  to avoid KVC `setValue:forKey:` nullability clash).
- Terminal — `PTYSession` (forkpty, login shell, read via dispatch source,
  serialized writes) ↔ `VTermBridge` (libvterm; screen callbacks set dirty;
  snapshot() rescans full grid into WFHTermCell{ch,fgGray,bgGray,width};
  colors mapped to monochrome: fg = 0.42+0.58·lum, reverse swaps) ↔
  `TerminalSession` (respawn on click after exit, posts
  `WFHTerminalStateChangedNotification`) ← `TerminalView` (NSTextInputClient;
  ctrl combos via vterm mods; ⌘V paste bracketed).
- `HUDLayout` — feeds → text vertices; per-key birth cache so only *changed*
  strings flash; 1s clock timer. Blocks: SYS top-left, clock+zen top-center,
  ATMOS top-right, ORBIT mid-left, HN/Lobsters/Spaceflight right column,
  APOD+grid-stamp bottom-right, shell label above terminal.

## Gotchas / decisions

- Runtime shader compile chosen because CLT may lack `xcrun metal`; shader
  compile failure = log + exit(1) (unrecoverable, structural).
- ATS exception for `open-notify.org` (http) in Info.plist.
- `-mmacosx-version-min=26.0` (matches machine + brew libvterm dylib).
- No scrollback, no mouse reporting in terminal v1. Wide glyphs render at
  cell 0 with width flag; continuation cells ch=0.
- Verified running 2026-07-04: window layer -2147483602 (icons -2147483603),
  zsh child alive, all feeds cached. Screenshot blocked (no screen-recording
  perm for terminal) — visual confirmed by user.
