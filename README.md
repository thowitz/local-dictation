# local-dictation

Native, fully local dictation for macOS — a drop-in replacement for system Dictation. Use the 🎤 mic key in **Hold to Talk** or **Press to Toggle** mode (menu: Mic Key Mode); words stream into the focused app while you speak.

**Speech providers** (selected in `config.json`):

| Provider | Default | Runtime | Model |
|---|---|---|---|
| **`voxtral`** | yes | Python WebSocket server (`server/`) | Voxtral-Mini-4B-Realtime (6-bit MLX) via [voxmlx](https://github.com/awni/voxmlx) — live streaming deltas |
| **`parakeet`** | no | In-process [FluidAudio](https://github.com/FluidInference/FluidAudio) CoreML | [Parakeet TDT 0.6B v3 CoreML](https://huggingface.co/FluidInference/parakeet-tdt-0.6b-v3-coreml) — live text via LocalAgreement streaming (see below) |
| **`parakeet-mlx`** | no | Python WebSocket server (`parakeet-mlx`) | [mlx-community/parakeet-tdt-0.6b-v3](https://huggingface.co/mlx-community/parakeet-tdt-0.6b-v3) — live text via LocalAgreement streaming (see below) |

The menu-bar Swift app (`app/`) always captures audio and inserts text. For `voxtral` and `parakeet-mlx` it supervises the Python speech runtime. For `parakeet` (CoreML) models load in-process (no Python for ASR).

## Install (release download)

Grab the latest `LocalDictation-v*.zip` from [GitHub Releases](https://github.com/omcdowell/local-dictation/releases), verify the checksum (`shasum -a 256 -c LocalDictation-v*.zip.sha256`), unzip, and drag the app into `/Applications`. Downloads are **arm64 / macOS 15+** and **not notarized** — on first launch, **right-click → Open** (or clear quarantine); see [Persistent Launch at Login](#persistent-launch-at-login-one-time-signing-setup) and the release notes for why.

1. Download the zip + `.sha256` from the latest release
2. Verify, unzip, install to `/Applications`
3. Right-click → Open on first launch; finish the Setup Checklist

## Requirements

### Build (development / packaging)

- Apple Silicon Mac (arm64)
- macOS 15 or later
- [uv](https://docs.astral.sh/uv/) (Python package manager)
- Xcode Command Line Tools (`xcode-select --install`) — Swift 6 toolchain

### Packaged runtime (installed `.app`)

- Apple Silicon Mac, macOS 15+
- Network and roughly **4 GB free** for the first model download (or pre-seed with `make model` on a build machine that shares the same HF cache)
- **No** Python, uv, or Xcode required on the end-user machine

## Quick start (development)

```bash
make server   # uv sync (incl. dev tools) in server/
make model    # pre-download ~3.5 GB HF model (optional but recommended)
make app      # swift build -c release
make run      # launch the menu-bar app (raw SwiftPM product)
```

This development path intentionally uses the repo venv (`server/.venv/bin/local-dictation-serve`). On launch the app **resolves** a server launch command (see [Server launch command](#server-launch-command) below). You do not need to run the server in a separate terminal for normal use.

## Packaged app (`make package`)

Build a Finder-launchable app that embeds a relocatable CPython + MLX server runtime:

```bash
make signing-identity  # one-time: stable self-signed identity (see below)
make package           # → dist/LocalDictation.app
make package-check      # layout, signatures, bundled `python3 -m … --help`
```

If you skip `make signing-identity`, the app is signed **ad-hoc** and everything
works **except Launch at Login**, which won't persist (see below).

### Install

```bash
# Finder: drag dist/LocalDictation.app into /Applications
# or:
ditto dist/LocalDictation.app /Applications/LocalDictation.app
open /Applications/LocalDictation.app
```

Released binaries from [GitHub Releases](https://github.com/omcdowell/local-dictation/releases) are signed with the maintainer's self-signed `Local Dictation Signing` certificate, so **Launch at Login** persists across app updates for downloaded copies too.

Grant **Microphone**, **Accessibility**, and **Input Monitoring** to the **installed** `/Applications/LocalDictation.app` (not the raw `make run` binary). TCC grants are signature/path-specific; preferences share the `com.omcdowell.LocalDictation` defaults suite across raw and packaged runs.

**Launch at Login** is offered only from the installed `/Applications` copy and may require approval under **System Settings → General → Login Items**. Raw `make run` builds and uninstalled bundles show “install in /Applications first”.

### Persistent Launch at Login (one-time signing setup)

Launch at Login (`SMAppService.mainApp`) only persists when the app carries a **stable** code signature. An **ad-hoc** signature (the default with no identity) has a designated requirement derived from the build's cdhash, which changes every rebuild — so `backgroundtaskmanagementd` can never re-match its stored login-item record and the toggle silently resets to “unavailable” (`.notFound`).

Create a stable, self-signed code-signing identity once, then package:

```bash
make signing-identity   # prompts for your login keychain password once
make package            # auto-detects and signs with that identity
```

`make signing-identity` (→ `scripts/create-signing-identity.sh`) generates a self-signed **code-signing** certificate named `Local Dictation Signing` in your **login keychain** and authorises `codesign` to use it non-interactively. It's idempotent and **local-only** — not a distribution identity and not tied to an Apple account. `package-app.sh` then signs with an explicit designated requirement anchored to the certificate's Common Name, so rebuilds (and even regenerating the cert under the same name) keep existing Launch-at-Login registrations valid. Because that requirement is anchored only to the Common Name (no certificate-chain anchor clause), any locally-created cert with the same CN also satisfies it — a deliberate tradeoff that keeps registrations stable across cert regeneration; it is a persistence mechanism, not a security boundary. To use a real **Developer ID** instead, pass `CODESIGN_IDENTITY="Developer ID Application: …" make package`.

The package is **arm64** and, by default (without the step above), **ad-hoc signed** and not notarized. A quarantined copy transferred to another Mac may need the normal **right-click → Open** / Open Anyway flow. Do not disable Gatekeeper globally.

### Setup Checklist

On first launch (until you finish), Local Dictation opens an ordered **Local Dictation Setup** checklist:

1. **Microphone** — request access or open Privacy & Security → Microphone
2. **Accessibility** — open Privacy & Security → Accessibility
3. **Input Monitoring** — open Privacy & Security → Input Monitoring and confirm you reviewed it (macOS does not expose a reliable TCC status for the `hidutil` child process; a successful set+readback is the functional test)
4. **Mic-key remap** — **Install/Test Remap**; optionally keep **Reapply at login (recommended)** so a LaunchAgent reapplies the mapping at login
5. **System Dictation shortcut** — open Keyboard → Dictation → Shortcut and turn it Off (or confirm manually)
6. **Siri press-and-hold F5** — open Apple Intelligence & Siri and confirm press-and-hold is Off

Re-open anytime from the menu: **Setup Checklist…**. Closing the window means finish later and it auto-opens again next launch until **Finish Setup** succeeds.

**Remove mic-key remap** clears the active mapping, removes the app-owned LaunchAgent, and suppresses future restore prompts until you install again.

After reboot or sleep, if the app expects the remap and it is missing, you are prompted to **Restore Now** / **Repair Persistence**, **Open Setup**, or **Not Now**. Session-only installs (persistence off, or plain `make remap`) still set an expectation after a verified install, so a reboot can ask to restore for that login.

Manual Makefile commands remain available for troubleshooting:

```bash
make remap    # 🎤 → F13 (session only)
make unremap  # restore stock mapping
```

## Permissions

The Setup Checklist walks these in order. Manual paths if a deep link fails:

| Permission | System Settings path | Why |
|---|---|---|
| **Microphone** | System Settings → Privacy & Security → Microphone | Audio capture |
| **Accessibility** | System Settings → Privacy & Security → Accessibility | Caret location (AX) + text insertion |
| **Input Monitoring** | System Settings → Privacy & Security → Input Monitoring | `hidutil` mic-key remap on macOS 15+ |

After granting, return to the app (or click Refresh) so the checklist updates. A denied microphone may need a relaunch after changing System Settings.

### Required: turn off system Dictation shortcut

Otherwise macOS will steal the mic key:

1. **System Settings → Keyboard → Dictation → Shortcut → Off**
2. Also check **System Settings → Apple Intelligence & Siri** (or Siri) and disable any **press-and-hold F5** / mic-key binding

## Usage

- **Hold to Talk** (Mic Key Mode): hold **🎤** to dictate — a blue mic indicator appears at the caret; release to stop and flush trailing tokens.
- **Press to Toggle** (default): press **🎤** to start; press again to stop and flush.
- **Apps with their own dictation** (menu, default: Henry and Henry Dev): while one of them is frontmost, 🎤 does not start local dictation; each press is handed to that app instead (in either mode, one press = one toggle; the release is ignored). A local session already running keeps the key so you can stop it. The hand-off is a distributed notification any app can adopt without extra permissions: name `com.local-dictation.mic-key-pressed`, object = the app's own bundle id, no userInfo. Add other apps with **Add App…**.
- **⌥⌘D** and the menu Start/Stop item always toggle, regardless of mic-key mode.
- Press **Esc** while active to cancel immediately (already-typed text stays).
- Menu bar: Start/Stop, Mic Key Mode, **Speech Provider** (Voxtral ↔ Parakeet, plus **Choose Parakeet Model Folder…**), **Setup Checklist…**, Remove mic-key remap, Launch at Login, permission status, Quit.
- Switching providers or the Parakeet model folder saves `config.json` and restarts the speech runtime in-place (no full app quit).

### Terminal mode

In terminal-like apps (Terminal, iTerm2, Ghostty, Warp, kitty, Alacritty, and AX-detected shells), text still streams, but newlines/tabs become spaces so a mid-stream newline cannot submit a command.

### How live text works (Parakeet)

Parakeet TDT is an offline model, so both Parakeet providers stream the same way (`LocalAgreementStreamer` in Swift, `local_agreement.py` in the server):

- Every `parakeetChunkSeconds` of new audio, the trailing buffer is re-transcribed with full attention. Words two consecutive passes agree on are **committed**; the last word or two stay **draft**.
- Committed text is append-only and is never backspaced over. Only the draft tail is corrected in place — that's the "small corrections at the end". A correction that would need more than 120 backspaces is never attempted.
- Release runs one final pass over the unagreed tail; it extends the committed text rather than rewriting it.
- Typing stops if focus moves to another app mid-dictation, so corrections can't land in the wrong window.

## Server launch command

The app does **not** hard-code a repo path. At each start/retry it resolves a `ServerLaunchCommand` in this order:

1. **Absolute override** — if `serverExecutable` is set in config, that path wins. It must be absolute (after `~` expansion) and executable. An invalid override **fails authoritatively** (no fallback to packaged/dev candidates).
2. **Packaged bundle helper** — when running from a `.app` bundle:
   ```
   <LocalDictation.app>/Contents/Helpers/LocalDictationServer/bin/python3 \
     -I -B -u -m local_dictation_server.server
   ```
   `make package` installs this helper. A packaged app with a missing/broken helper **does not** fall through to Application Support or a nearby checkout.
3. **Application Support** — `~/Library/Application Support/LocalDictation/server/bin/local-dictation-serve`, then `…/server/.venv/bin/local-dictation-serve`.
4. **Development checkout** — walk ancestors from the running executable for a repo root that contains both `server/` and `app/`, then use `server/.venv/bin/local-dictation-serve`.

### Config override

Config lives at `~/Library/Application Support/LocalDictation/config.json` and is read **at startup** — edits require an **app relaunch**.

A minimal override is enough (port and model default for Voxtral):

```json
{"serverExecutable": "/abs/path/to/serve"}
```

**Parakeet TDT v3 CoreML** (in-process, no Python ASR):

```json
{
  "provider": "parakeet",
  "parakeetModelPath": "~/parakeet-tdt-0.6b-v3-coreml",
  "parakeetChunkSeconds": 0.5
}
```

**Parakeet MLX** (Python server, streaming):

```json
{
  "provider": "parakeet-mlx",
  "parakeetMlxModelPath": "~/parakeet-tdt-0.6b-v3",
  "parakeetChunkSeconds": 0.5
}
```

Or use a Hugging Face id instead of a local path: `"model": "mlx-community/parakeet-tdt-0.6b-v3"`.

- `provider` (default `voxtral`): `voxtral`, `parakeet` (CoreML), or `parakeet-mlx`. Menu **Speech Provider** switches live.
- **Python providers** (`voxtral`, `parakeet-mlx`): `serverExecutable`, `port` (default `8471`), `model` (HF id). An invalid `port` is reported rather than silently defaulted. For Parakeet MLX: `cd server && uv sync --group parakeet --python 3.12` (Python 3.12 recommended; 3.14 is not supported).
- **CoreML keys:** `parakeetModelPath` — optional staged [FluidInference/parakeet-tdt-0.6b-v3-coreml](https://huggingface.co/FluidInference/parakeet-tdt-0.6b-v3-coreml) folder. Auto-discovers `~/parakeet-tdt-0.6b-v3-coreml` or FluidAudio cache. Menu: **Choose Parakeet CoreML Model Folder…**
- **MLX keys:** `parakeetMlxModelPath` — optional staged [mlx-community/parakeet-tdt-0.6b-v3](https://huggingface.co/mlx-community/parakeet-tdt-0.6b-v3) folder (e.g. `~/parakeet-tdt-0.6b-v3`). Passed as `--model` so loads stay offline. Auto-discovers that home path; otherwise falls back to `model` / the default HF id. Menu: **Choose Parakeet MLX Model Folder…**
- **`parakeetChunkSeconds`** (default `0.5`): seconds of new audio between live passes, clamped to 0.4–1.5. Lower = text appears sooner, but passes agree less often; below 0.4 s accuracy drops.
- `idleUnloadMinutes` (default `10`): minutes of inactivity before unload. `0` keeps the runtime always resident.

## Server status, errors, and recovery

The menu bar shows concise server rows: **Warming up…**, **Downloading model…** (with percent when known), **Restarting N/5…**, Ready, **Unloading…** / Dormant (Server stopped), or a short failure reason.

When the server is restarting or failed:

- **Show Server Details…** — launch command/source, port, timing, download progress, exit facts, and a **bounded recent stderr tail**, with **Copy Details**.
- **Retry Server** — re-resolves the launch command and restarts supervision **without** opening the mic.

Port-in-use, launch failure, readiness timeout, and repeated exits each show a concise reason plus a next step. Recent stderr is visible and copyable in-app — you do not need Console.app for normal diagnosis.

### First-download behavior

On first launch (empty Hugging Face cache), the supervised server downloads the default model (~3.5 GB) into `~/.cache/huggingface` (shared with `make model`, raw runs, and packaged runs — no `HF_HOME` override). Interrupted downloads resume from that cache.

Startup is **activity-aware**: before any download output, readiness fails after **10 minutes** of silence or a **1 hour** absolute cap. Once download progress is observed, the absolute window extends to **~2 hours**, but **10 minutes** without output still fails (reported as a stalled-download timeout when the extended cap fires). **`/health` HTTP 200 is the sole readiness signal** — stdout markers are diagnostic only.

Prefer `make model` beforehand on a good network so the first supervised start does not download cold.

## Makefile targets

| Target | What it does |
|---|---|
| `make server` | `uv sync --group dev` in `server/` |
| `make app` | `swift build -c release` in `app/` |
| `make run` | Build if needed, launch `LocalDictation` (app supervises server) |
| `make model` | Pre-download the default Hugging Face model |
| `make package` | Build signed `dist/LocalDictation.app` (arm64, embedded Python/MLX) |
| `make package-check` | Verify package layout, signatures, and bundled server `--help` |
| `make release` | Build, zip, tag and publish a GitHub Release (`RELEASE_FLAGS=--dry-run` to rehearse) |
| `make remap` / `make unremap` | Direct `hidutil` UserKeyMapping set/clear |
| `make smoke` | Generate test WAV, briefly start server, run `ws_smoke.py` |
| `make test` | Swift tests in `app/` + Python `unittest` in `server/tests/` |
| `make lint` | `ruff check`, `ruff format --check`, `ty check` |
| `make clean` | Remove `.build`, `.venv`, `.package-build/`, `dist/`, caches (not the HF model cache) |

### Releasing

Bump `CFBundleShortVersionString` in `app/Resources/Info.plist` and `version` in `server/pyproject.toml` (must match), write `docs/release-notes/v<version>.md`, then `make release RELEASE_FLAGS=--dry-run` to rehearse and `make release` to tag `v<version>` and publish with `gh`. Refuses ad-hoc signing (run `make signing-identity` first) and requires a clean, pushed `main`.

### Testing

```bash
make test
```

Runs both suites and fails if either fails:

- **Swift** — Swift Testing under `app/`. On Command Line Tools–only Macs (no full Xcode), `Testing.framework` is not on `swift test`’s default search path; `make test` sets the developer Frameworks/library paths automatically when that framework is present.
- **Python** — `uv run python -m unittest discover -s tests -v` in `server/` (after `make server`).

### Smoke test (two-terminal alternative)

```bash
# Terminal A
server/.venv/bin/local-dictation-serve --port 8471

# Terminal B (after /health is up)
cd server
uv run python scripts/make_test_wav.py test.wav
uv run python scripts/ws_smoke.py test.wav
```

## Troubleshooting

**Secure input** — Password fields and some elevated prompts enable Secure Input; synthetic keystrokes are dropped. The app refuses to start dictation and warns you. Click out of the secure field and retry.

**Server failed / restarting** — Use **Show Server Details…** (and Copy Details) for the launch command, port, exit facts, and recent stderr. **Retry Server** after fixing the underlying problem (override path, port conflict, `make server`, etc.). In development, confirm `make server` created `server/.venv/bin/local-dictation-serve`.

**Port already in use** — Stop the other process on the configured port, or change `port` in `config.json` and relaunch. The app probes the port before spawning and maps a child `port_in_use` sentinel the same way.

**Model download on first run** — Without `make model`, the first server start downloads ~3.5 GB from Hugging Face. The menu shows Downloading while recognized progress lines appear; silence (or the absolute cap) times out with details. Prefer `make model` beforehand.

**Mic key still opens system Dictation** — Remap not installed, or Dictation shortcut still on. Open **Setup Checklist…**, install/test the remap, set Shortcut → Off, and grant Input Monitoring if `hidutil` fails on macOS 15+.

**Remap lost after reboot** — Prefer **Reapply at login** in Setup (writes `~/Library/LaunchAgents/com.local-dictation.keyremap.plist`). If the app expects the mapping, it prompts to restore after launch/wake. Plain `make remap` is session-only; explicit **Remove mic-key remap** suppresses restore prompts.

## Licenses / attribution

This project builds on MIT-licensed work:

- **[voxmlx](https://github.com/awni/voxmlx)** (MIT) — MLX Voxtral realtime ASR core
- **[voxmlx fork](https://github.com/T0mSIlver/voxmlx)** (MIT) — FastAPI WebSocket server, streaming session, watchdog, encoder-cache bound patterns adapted into `server/`
- **[localvoxtral](https://github.com/T0mSIlver/localvoxtral)** (MIT) — Swift patterns for insertion, terminal detection, audio capture, and process supervision (reimplemented, not copied wholesale)
- **[CursorBounds](https://github.com/Aeastr/CursorBounds)** (MIT) — caret-bounds / AX fallback approach (vendored as approach, not as a dependency)
- **[FluidAudio](https://github.com/FluidInference/FluidAudio)** (Apache 2.0) — optional Parakeet TDT CoreML ASR path
- **[Parakeet TDT 0.6B v3 CoreML](https://huggingface.co/FluidInference/parakeet-tdt-0.6b-v3-coreml)** (Apache 2.0) — FluidInference conversion of NVIDIA Parakeet

See upstream repositories for full license text.
