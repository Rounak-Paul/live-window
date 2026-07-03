# Build Spec: Native macOS Live Wallpaper Engine ("Wireframe HUD")

Paste this entire document into a fresh Claude Code session as the task prompt. It is self-contained — the session does not need any other file from this repo, though it may optionally read `archive/ubersicht-widget-deprecated/retro-command-center.js` for reference on which public data sources/fields were already validated (see "Data feeds" section — that file's Python data-fetch logic is proven and worth mining for endpoint URLs, caching TTLs, and field shapes, but not its HTML/CSS rendering).

## What this is

A native macOS application that renders an **interactive live wallpaper**: a full-screen, desktop-level window sitting behind all normal app windows and desktop icons (like a wallpaper) but capable of GPU-accelerated animation and — eventually — of hosting a real interactive terminal the user can click into and type in. This replaces an earlier attempt built as an Übersicht (Electron-based desktop widget host) widget, which was abandoned because it hit a visual ceiling: flat HTML/CSS boxes could not produce the layered, GPU-composited look the user wants.

Target machine: macOS 26.5.1, Apple Silicon (arm64). Only Xcode Command Line Tools are installed (no full Xcode.app) — the build must work with `clang`/`xcrun`/`metal` from the CLT, or the spec must clearly tell the user which additional component to install if full Xcode turns out to be required (e.g., for Interface Builder — it isn't needed here since this is all programmatic view/window setup).

## User's stated intent, verbatim context

- Wants a "sci-fi movie" desktop — cool, alive, functional, not "toy" or simplistic.
- Rejected a JARVIS/Iron-Man circular-HUD-in-boxes look (cyan/amber/magenta phosphor colors, bordered panels) as still looking like "boxes with text."
- Reference aesthetic (Pinterest image, described since it can't be fetched programmatically): **monochrome white/gray wireframe on pure black**, **no panel boxes or borders at all** — text and numbers float directly on the black background, grouped by proximity only. The hero visual in the reference is a **3D-look wireframe terrain/mesh surface** (like a topographic/seismographic landscape) built from what appears to be live or generative data, with a scattering of small dense telemetry readouts (numbers, coordinates, labels) placed around it with zero containers. A secondary reference image in the same set showed a **particle-cloud/point-scatter wireframe** shape (looked like a "deep web" data-visualization piece) and a **flowing topographic contour-line visualization**. The unifying language: grayscale wireframe/mesh data-art, not colored sci-fi HUD chrome.
- Wants "many live data, feeds, news, satellites, observations, coding, and many more" — i.e., push far past basic system stats into a rich set of live data streams.
- Wants an **interactive terminal** embedded in the wallpaper — a real, typeable shell, not a fake decorative log.
- Explicitly decided: this is now a **native app**, written in **Objective-C** (the user said "in c" initially, then confirmed Objective-C once told that pure C cannot call Cocoa/AppKit/Metal APIs directly — those are Objective-C frameworks). Use a thin Objective-C layer for anything that must touch AppKit/Metal, and plain C for hot-path/data logic where it's natural to do so — but default to Objective-C throughout for simplicity unless a specific hot path clearly benefits from dropping to C.
- Confirmed: use **libvterm** (via Homebrew, already available: `brew install libvterm`) for VT100/ANSI terminal emulation instead of writing a parser from scratch. Pair it with a PTY (`forkpty`/`posix_openpt` from `<pty.h>`/`<util.h>`) running the user's `$SHELL`.
- User's global engineering standards (apply throughout): clean production-grade code, no littering comments (only comment non-obvious *why*, never *what*), no unnecessary abstractions or speculative future-proofing, complete implementations only (no half-finished stubs), docstring-style comments on functions/classes describing purpose and parameters, event-based/observer pattern preferred where it fits naturally (e.g., for feed updates, terminal output, window resize), stability and edge-case handling are top priority. Do not skip error handling for real failure modes (network down, shell exits, PTY read errors, Metal device loss) — but don't add defensive checks for things that structurally cannot happen.
- Keep prior feedback in mind even though the visual has changed: earlier revisions were criticized for "GPU-heavy constant animation loops" — continuous motion should stay subtle/slow; bursts of movement (e.g. a scan sweep, a data refresh flash) should be periodic, not constant, to protect battery/fan noise on a MacBook.

## Prior art available for reference (optional reading, not required)

`archive/ubersicht-widget-deprecated/retro-command-center.js` in this repo contains a working, previously-validated **Python data-fetch backend** (embedded as a heredoc script) with these proven free/public data sources, caching strategy, and field shapes:

- **Weather + location**: `https://wttr.in/?format=j1` — place name, country, lat/lon, temp (C/F), feels-like, humidity, description, moon phase, sunrise/sunset. Cache TTL 1800s.
- **ISS position**: `http://api.open-notify.org/iss-now.json` — lat/lon/timestamp. Cache TTL 60s (needs frequent refresh since it moves fast).
- **NASA APOD**: `https://api.nasa.gov/planetary/apod?api_key=DEMO_KEY&thumbs=true` — title/date. Cache TTL 1800s. (DEMO_KEY is rate-limited; consider getting a free real NASA API key for the native app if usage grows.)
- **Spaceflight News**: `https://api.spaceflightnewsapi.net/v4/articles/?limit=4` — title/news_site. Cache TTL 1800s.
- **Hacker News**: `https://hacker-news.firebaseio.com/v0/topstories.json` + per-item `https://hacker-news.firebaseio.com/v0/item/{id}.json` — title/score. Cache TTL 1800s.
- **GitHub Zen**: `https://api.github.com/zen` — a rotating pithy line, cosmetic only. Cache TTL 300s.
- **Local system telemetry** (no network): CPU load via `getloadavg`, memory via `vm_stat`/`sysctl hw.memsize`, disk via `statfs`/`shutil.disk_usage` equivalent, battery via `pmset -g batt`, network interface + RX/TX via `route get default` + `netstat -ibn`, top processes via `ps -Ao pcpu,comm -r`, frontmost app via NSWorkspace (was AppleScript/osascript in the old widget — use `NSWorkspace.shared.frontmostApplication` natively now), uptime via `sysctl kern.boottime`.
- Caching pattern: a JSON cache file (`~/Library/Caches/<app>/data.json` equivalent) storing `{key: {updated: timestamp, value: ...}}`, refreshed only when TTL expires, falling back to last-known value on fetch failure, falling back further to a hardcoded default if no cache exists yet (first run / fully offline).

This backend logic is solid and battle-tested for edge cases (offline start, partial failures, malformed API responses) — port the *logic* (endpoints, TTLs, fallback behavior, field extraction) to native Objective-C using `NSURLSession` for networking and the native syscalls/APIs listed above for system stats, rather than shelling out to `ps`/`vm_stat`/etc. from Objective-C wherever a native API exists (prefer `host_statistics64`, `sysctlbyname`, `IOKit` power APIs, etc., over spawning subprocesses — this is a real GUI app now, not a shell script).

## Architecture

### 1. Desktop-level window
- Use `NSWindow` with:
  - `styleMask = NSWindowStyleMaskBorderless`
  - `level` set to `kCGDesktopIconWindowLevel - 1` (or `CGWindowLevelForKey(kCGDesktopWindowLevelKey)`) so it sits **behind** desktop icons and the Finder desktop, acting as a true wallpaper replacement — OR, if the user wants it interactive (clickable terminal) it more likely needs to sit *above* desktop icons but *below* normal app windows: use `kCGDesktopIconWindowLevel + 1` and test both; the terminal must be able to receive keyboard focus and mouse clicks, which conflicts with true "wallpaper" (lowest) level on macOS. Resolve this by defaulting to sitting above desktop icons (so it's genuinely interactive) and clearly document this tradeoff to the user in the app's first-run state or a README: this will look like a borderless full-screen window, not literally *replace* the wallpaper layer, unless the user is fine with the terminal being non-interactive when at true wallpaper level.
  - `collectionBehavior` including `NSWindowCollectionBehaviorCanJoinAllSpaces` and `NSWindowCollectionBehaviorStationary` so it stays put across Spaces/full-screen app switches.
  - `ignoresMouseEvents = YES` for the parts of the window that are pure decoration (data readouts, wireframe mesh) so clicks pass through to the desktop, but `NO` (or a subview-level override) for the terminal region so it can receive input. This likely means composing the window from a non-interactive background layer plus one interactive `NSView` subregion for the terminal, with careful hit-testing (`-hitTest:` override) so only the terminal's rect intercepts events.
  - No title bar, no shadow, covers the full screen(s) — handle multi-display setups by creating one such window per `NSScreen`, or one window spanning the union of screens; pick per-screen windows since it more naturally matches "wallpaper" semantics on macOS.
  - Launch as a menu-bar-only / agent app (`LSUIElement = YES` in Info.plist) so it doesn't show a Dock icon or app switcher entry, appropriate for a wallpaper-replacement utility. Provide a small menu-bar status item (`NSStatusItem`) with Quit / Preferences / "Toggle terminal focus" so the user has a way to control and quit it, since it won't have a normal window/menu bar.

### 2. Rendering
- Use **Metal** (`MTKView` from MetalKit) for the main rendering surface — required for a real-time wireframe mesh, particle field, and smooth glow/bloom effects at full framerate with negligible CPU cost, which is exactly where the old CSS/DOM approach failed.
- Rendering layers, back to front:
  1. Pure black clear color.
  2. Faint starfield / particle drift (instanced point sprites, GPU-driven, slow parallax).
  3. The hero wireframe terrain mesh — a heightmap-like grid of vertices whose Y-displacement is driven by live data (see "Hero visual" below), rendered as a wireframe (line-list or line-strip topology) with a soft glow post-pass (simple Gaussian blur bloom on bright fragments, additive blend).
  4. Scattered live telemetry text — rendered via Core Text/Core Graphics into textures composited as quads, or via a Metal text-rendering approach (signed-distance-field font atlas is the standard, performant choice) — positioned freely across the screen, no background boxes, thin hairline accents only where explicitly wanted (e.g., a single underline under a section's first line).
  5. The interactive terminal region, rendered as its own text grid (reuse the SDF text renderer) driven by libvterm's screen buffer.
- Target 60fps (or lower, e.g. 30fps, with `MTKView.preferredFramesPerSecond` throttled) for the ambient/idle state to save battery and avoid the "GPU-heavy" complaint from earlier feedback; only ramp visual intensity (e.g., a brief bloom flash) on discrete data-refresh events, not continuously.

### 3. Hero visual: live wireframe terrain mesh
- A grid mesh (e.g., 80x80 or 120x120 vertices) covering a central portion of the screen, rendered in perspective or a slight isometric-like projection (matching the reference image's look — a 3D landscape viewed at a shallow angle, receding into the distance).
- Vertex height driven by a combination of:
  - A live data channel (e.g., a rolling window of CPU load, network throughput, or a composite "activity" score) mapped along one grid axis (time), so the mesh reads like a live seismograph/waveform history extruded into a surface — this is the most faithful match to the reference image's "peaks rising from a data history" look.
  - Layered simplex/Perlin noise for organic detail between real data points, so it doesn't look like a bare line chart — implement a small self-contained noise function in C (a compact classic Perlin/simplex implementation, public-domain reference algorithms exist and are trivial to port; do not pull in a heavyweight external noise library for this).
- Update the mesh's data-driven vertices on each telemetry refresh tick (not every frame) and let the GPU interpolate/animate the transition smoothly (e.g., lerp height over ~1-2 seconds) so it feels alive without recomputing every frame.
- Wireframe rendering: use Metal's line-list primitive over the grid's edges, white/light-gray color with slight alpha falloff by distance (fog effect) to match the reference's depth cues, additive-blended for the glow look.

### 4. Live data feeds (expand well beyond system stats)
Reuse the proven endpoints from the archived widget (weather, ISS, NASA APOD, Spaceflight News, Hacker News, GitHub Zen, local system telemetry) as the baseline, then add more to satisfy "many live data, feeds, news, satellites, observations, coding, and many more":
- **More satellites**: N2YO API (free tier with API key) or continue with Open Notify for ISS; consider also tracking a couple of other well-known satellites (e.g., Tiangong) if a suitable free API supports multiple NORAD IDs.
- **More space/observation data**: NASA's other free APIs (Near Earth Object feed, EPIC Earth imagery metadata, Mars rover photos metadata) — pick 1-2 that render well as small text/number readouts rather than requiring heavy image display.
- **Coding-related feed**: GitHub trending repos (unofficial but stable scraping-free JSON endpoints exist, or use GitHub's public events/search API for something like "recently starred trending repos") and/or the existing Hacker News feed already covers "coding" reasonably well combined with something like Lobsters' public JSON feed (`https://lobste.rs/rss` or its JSON equivalent) for another tech-news angle.
- **System/process data**: expand the old widget's CPU/mem/disk/battery/network/top-processes into native equivalents (see API notes above) plus perhaps active network connections count, disk I/O rate, thermal pressure (`NSProcessInfo.thermalState`), and Wi-Fi signal info (CoreWLAN) if desired.
- All feeds must follow the same resilience pattern as the archived widget: cached with TTL, graceful fallback to last-known-good on failure, graceful fallback to a placeholder on cold-start-with-no-network. Implement this once as a small reusable `LiveFeed` abstraction (Objective-C class or protocol) with an observer/delegate callback fired on data update — this matches the user's stated preference for an event-based/observer pattern, and naturally supports "many feeds" without duplicating fetch/cache/fallback logic per feed.
- Scatter each feed's current values as small monochrome text readouts positioned around the screen (per the reference image's layout), each independently refreshing/updating in place without any container box — just the text itself, possibly with a very subtle fade/flicker transition when a value updates so it reads as "live" rather than static.

### 5. Interactive terminal
- Spawn the user's login shell (`getenv("SHELL")`, fallback `/bin/zsh`) attached to a PTY via `forkpty()`.
- Feed the PTY's output through **libvterm** (`brew install libvterm`, link against `libvterm.dylib`/`.a`, use its C API: `vterm_new`, `vterm_input_write` for input, `vterm_output_read` for what to send back to the PTY, a `VTermScreen` + callbacks for damage/moverect/movecursor to know what to redraw) to maintain the terminal's screen-cell buffer (character, foreground/background color, bold/underline attributes) without hand-writing ANSI parsing.
- Render the resulting cell grid using the same SDF text renderer as the rest of the HUD, styled to match the monochrome wireframe aesthetic (e.g., white-on-black, perhaps with the same subtle glow as other bright elements) so it visually belongs on the wallpaper rather than looking like a bolted-on xterm.
- Route `NSView` keyDown/keyUp and text-input events (support proper text input via `NSTextInputClient` for correct dead-key/IME handling) into `vterm_input_write` -> PTY write, only when this view has focus/click-through is disabled for it.
- Handle PTY read on a background dispatch queue (`dispatch_source_create` with `DISPATCH_SOURCE_TYPE_READ` on the PTY fd, or a dedicated thread with a blocking read loop) and hop back to the main thread to update the vterm screen state and trigger a redraw — never block the main/render thread on PTY I/O.
- Handle shell exit (PTY read returns 0/EOF) by respawning the shell or showing a clear "shell exited — click to restart" state; do not let the terminal region go silently blank/broken.
- Terminal resize: recompute PTY rows/cols (`ioctl(fd, TIOCSWINSZ, ...)`) and `vterm_set_size` whenever the terminal's on-screen rect changes (e.g., if it's ever resizable, or at minimum on app launch based on the configured terminal region size).

### 6. Project structure (suggested)
```
WireframeHUD/
  WireframeHUD.xcodeproj (or a Makefile-based build if avoiding full Xcode project generation)
  Sources/
    main.m                      — entry point, NSApplication setup, agent-app config
    AppDelegate.{h,m}           — status bar item, window lifecycle, quit/prefs menu
    DesktopWindow.{h,m}         — the borderless desktop-level NSWindow subclass, per-screen instantiation, hit-test override for click-through
    HUDRenderer.{h,m}           — MTKView delegate: Metal setup, render pass orchestration, layer composition
    Shaders/
      Wireframe.metal           — mesh vertex/fragment shaders, bloom pass
      TextSDF.metal              — signed-distance-field text rendering shader
      Particles.metal             — starfield/particle drift shader
    Mesh/
      TerrainMesh.{h,m}          — grid mesh generation, data-driven height updates, noise blending
      Noise.{h,c}                 — small self-contained Perlin/simplex implementation
    Feeds/
      LiveFeed.{h,m}              — base class/protocol: fetch, cache, TTL, fallback, observer callback
      WeatherFeed.{h,m}
      ISSFeed.{h,m}
      NASAFeed.{h,m}
      SpaceflightNewsFeed.{h,m}
      HackerNewsFeed.{h,m}
      SystemTelemetryFeed.{h,m}   — CPU/mem/disk/battery/network/processes via native APIs
      FeedCache.{h,m}             — shared JSON-file cache helper used by all feeds
    Terminal/
      PTYSession.{h,m}            — forkpty, background read loop, shell respawn handling
      VTermBridge.{h,m}           — libvterm C API wrapper, screen-cell buffer exposed to renderer
      TerminalView.{h,m}          — NSView subclass: keyboard/text input, focus/click-through handling, cell-grid render data hookup
  Resources/
    Info.plist                    — LSUIElement = YES, app metadata
  README.md                       — build/run instructions, libvterm dependency note
```

### 7. Build tooling
- Confirm whether full Xcode.app is available or only Command Line Tools (`xcode-select -p` currently reports CLT only on this machine — verify again at build time since the user may install full Xcode). Metal shaders compile fine with CLT's `xcrun metal`/`metallib` tools; an `.xcodeproj` can still be built/run via `xcodebuild` from the CLT as long as no Interface-Builder-only features are used (this spec uses none — everything is programmatic).
- Link `libvterm` via Homebrew (`brew install libvterm`) — add its include/lib paths (`$(brew --prefix libvterm)/include`, `/lib`) to the build settings, or vendor it if the user prefers no runtime Homebrew dependency (lower priority; start with the Homebrew-linked path since it already has it available).
- Provide a simple `make run` or equivalent single command so the user can build+launch during development without needing to learn Xcode's UI.

## What NOT to do
- Do not attempt to reinstall or reference Übersicht — it has been fully removed from this machine as part of this pivot.
- Do not build this as a website/Electron app — the entire point of the pivot is native performance and true desktop-level integration that a browser-based widget host cannot provide.
- Do not implement your own ANSI/VT100 parser — use libvterm as decided.
- Do not make continuous animation heavy/constant across the whole scene — respect the "alive but not GPU-heavy/jarring" feedback carried over from earlier iterations; keep idle-state motion subtle and reserve bursts for genuine data-refresh moments.
- Do not add a full settings UI, plugin system, or other speculative future-proofing not asked for. Keep the initial build focused: desktop window + Metal wireframe HUD + the listed live feeds + the interactive terminal. Anything else is a later iteration.

## First milestone to aim for (recommended build order)
1. Borderless, click-through, desktop-level `NSWindow` showing a plain black `MTKView` — confirms window level/collection-behavior mechanics work before any rendering complexity.
2. Static wireframe grid mesh rendering (no live data yet) — confirms the Metal pipeline, shaders, and bloom pass produce the right aesthetic.
3. Wire in `SystemTelemetryFeed` (no network needed) driving the mesh height and a couple of scattered text readouts — confirms the data -> visual pipeline end to end.
4. Add the networked feeds (weather, ISS, HN, etc.) with caching/fallback.
5. Add the `TerminalView` + PTY + libvterm integration as the final piece, since it's the most architecturally distinct subsystem (input routing, focus/click-through carve-out) and benefits from the rest of the window/rendering plumbing already being solid.

Verify at each milestone by actually building and running the app (`xcodebuild` or `make`, then launching it) and visually confirming on the real display — do not consider a milestone done from code review alone.
