# WireframeHUD

Native macOS live wallpaper: a Metal-rendered, monochrome wireframe data-art
scene that sits just above the desktop icons and below every normal window,
with an embedded **real, typeable terminal**.

- **Hero visual** — a 110×90 wireframe terrain whose row amplitudes are a
  rolling 8-minute history of system activity (CPU + network), blended with
  Perlin noise, extruding newest data at the near edge. Height transitions
  lerp over ~1.6s on each telemetry tick; no continuous heavy animation.
- **Live feeds** — weather (wttr.in), ISS position, humans in space, NASA
  APOD, Spaceflight News, Hacker News, Lobsters, GitHub Zen, plus local
  telemetry (CPU/mem/disk/battery/net/top-processes/thermal/uptime) sampled
  through native APIs only. Every feed: TTL cache on disk, last-known-good on
  failure, placeholder on cold offline start.
- **Terminal** — your login `$SHELL` on a real PTY, emulated by libvterm,
  rendered by the same glyph pipeline as the HUD. Click it to type; if the
  shell exits it shows "SHELL EXITED ── CLICK TO RESTART".
- **Bloom** — threshold + separable Gaussian blur at quarter res; intensity
  pulses briefly on feed refreshes instead of animating constantly. 30 fps,
  paused entirely while occluded by a full-screen app.

## Build & run

Requires: Xcode Command Line Tools and `brew install libvterm`. No full
Xcode needed — Metal shaders are compiled at runtime from bundled source.

```sh
make run    # build + launch in foreground (logs to the terminal)
```

Or `make` and launch `build/WireframeHUD.app`. Quit from the menu-bar
waveform icon (also: Focus Terminal, Restart Shell, Refresh Feeds).

## Interaction model & tradeoff

The window sits at `kCGDesktopIconWindowLevel + 1` so the terminal can
receive keyboard focus and clicks — a window at true wallpaper level cannot.
Consequences: desktop icons are covered, and clicks outside the terminal
region are swallowed by the wallpaper (they don't reach Finder). The content
view's hit test admits only the terminal rect; everything else is decoration.

- Click the terminal region to focus it; click any other app to release.
- ⌘V pastes into the terminal (bracketed paste); Ctrl-keys, arrows, Home/End,
  IME text input all work.
- Multi-display: one window per screen; the terminal lives on the primary.
  Display changes rebuild windows without killing the shell.

## Notes

- APOD uses `DEMO_KEY`, which rate-limits (HTTP 429). The HUD falls back to
  the cached/placeholder title; drop a real key into `NASAFeed.m` if you want
  it reliable.
- Feed cache lives at `~/Library/Caches/WireframeHUD/data.json`.
- The terrain seeds its history with a noise baseline at launch so the mesh
  is alive immediately; real telemetry displaces it within seconds.
