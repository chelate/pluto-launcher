# Pluto Launcher

Small native macOS launcher for Pluto notebooks. Finder opens `.jl` notebooks in a
single local Pluto server; each notebook has its own Julia worker. The window
shows paths, private editor links, run progress, and per-notebook controls.

## Download and install

**[Download the latest macOS app](https://github.com/chelate/pluto-launcher/releases/latest)**

1. Download `Pluto-Launcher-…-macOS-universal.zip` from the release assets.
2. Unzip it and drag **Pluto Launcher.app** into **Applications**.
3. Open the app. It detects Julia or offers **Install Julia** to set up Juliaup and Julia automatically.
4. Allow Pluto to finish its first-time setup, then use the folder button to open
   a notebook or **+** to create one.

Requires **macOS 12 or later** and **Julia 1.10–1.x**. The app contains Apple
Silicon and Intel executables. Internet access is needed for initial Pluto setup
and any notebook packages that are not already installed. Julia is not bundled; the first-launch installer downloads it when needed.
A [Windows development preview](Windows/README.md) is being tested separately.
The release above is for macOS; Linux is not yet supported.

### macOS security notice

Release builds are **ad-hoc signed, not Developer ID-signed or Apple-notarized**.
macOS may block a downloaded copy. If you trust the download, follow
[Apple's Open Anyway instructions](https://support.apple.com/en-us/102445) in
System Settings → Privacy & Security. Managed Macs may require IT approval.
Do not disable Gatekeeper. This project is independent of Apple and the Pluto team.

### Double-click notebooks

In Finder, select a `.jl` notebook → **Get Info** → **Open with** → **Pluto Launcher**.
Use **Change All…** if you want this for every `.jl` file. That includes ordinary
Julia scripts, which this launcher deliberately does not execute as notebooks.

## Features

- One local Pluto server with an isolated worker for each notebook.
- Current-run cell progress, error counts, and per-notebook Open, Interrupt, and Stop.
- RAM and all-thread CPU readings every five seconds while the window is visible.
- External notebook edits automatically reload (`auto_reload_from_file = true`).
- Live width, padding, spacing, fonts, colors, and two-column layout preferences.
- Browser selection and native macOS font/color panels.

Open **Settings… (⌘,)** to customize the display. Uncheck **Use Pluto default**
for an override; **Width = 0** uses the full window. Side margins control padding
inside that width. Appearance preferences do not edit notebooks or rerun cells.
Closing the launcher window keeps notebooks running; quitting stops them.

## Screenshots

These screenshots use synthetic demo notebooks. The demo server has been stopped,
so the session links shown below are inactive.

### Notebook sessions

Track progress, RAM, and CPU usage, and open, interrupt, or stop each notebook.

![Notebook sessions with progress and resource usage](docs/screenshots/sessions.jpg)

### Appearance settings

Choose a browser, adjust dimensions, fonts, and colors, or return to Pluto defaults.
Changes appear live without modifying notebook files.

<img src="docs/screenshots/settings.jpg" alt="Native appearance settings" width="600">

### Code and output side by side

![Synthetic sine-wave notebook with a two-column layout](docs/screenshots/notebook.jpg)

## Build

Requires macOS, Python 3, and the Xcode Command Line Tools. No third-party Swift packages.

```sh
python3 build.py
python3 package.py
```

This produces a universal Intel/Apple Silicon `Pluto Launcher.app`, verifies its
ad-hoc signature, and packages a ZIP with colleague-facing instructions in `dist`. It does not
install the app, change file associations, or restart a session. Quit the installed
launcher before replacing it in Applications. Developer ID signing and notarization
are separate steps for distribution.

## Source layout

- `Sources/App.swift`: application lifecycle, menus, file opening, Dock icon.
- `Sources/Window.swift`: native window, toolbar, and notebook cards.
- `Sources/Session.swift`: Julia subprocess and pipe messages.
- `Sources/Usage.swift`: native RSS and all-thread CPU readings and a visibility-gated five-second timer.
- `Sources/JuliaRuntime.swift`: executable discovery and version validation.
- `Sources/JuliaSetup.swift`: first-run UI and saved Julia selection.
- `Sources/JuliaInstaller.swift`: official Juliaup installation and Julia provisioning.
- `Sources/main.swift`: AppKit entry point.
- `Resources/bootstrap.jl`: idempotent setup of the dedicated Pluto environment.
- `Resources/server.jl`: Pluto session, commands, and periodic snapshots.
- `Resources/progress.jl`: current-run cell tracking using Pluto events.
- `Resources/Info.plist`: app identity and file associations.
- `Resources/Pluto.icns`: the original Pluto traffic-light artwork, rendered at macOS icon sizes.
- `Tools/`: optional icon generation and default-file-handler utilities.
- `Tests/`: integration checks using temporary notebooks.

Edit `Sources` and `Resources`, then rebuild. The `.app` is generated output.
The app sets `NSApplication.applicationIconImage` from its bundled icon at launch;
this uses AppKit directly and needs no Finder custom icons or Dock cache commands.

## Runtime assumptions

The launcher detects Juliaup, Homebrew, absolute PATH entries, and Julia app
bundles in system and user Applications folders. A manually chosen executable
is saved in UserDefaults and tried first. Failed or unresponsive candidates are
skipped. Detection runs off the main thread and requires Julia 1.10–1.x.

The bootstrap script activates an app-owned environment under
`~/Library/Application Support/Pluto Launcher/environments/`, separated by Julia
minor version and architecture. Pluto is pinned to 1.0.3 because progress and
worker controls use its internal APIs. `Pkg.instantiate()` installs missing
packages and reuses them thereafter; it never adds Pluto to the default project.
The normal Julia package depot remains shared. Setup retries after interruption
or network failure; changing Julia does not erase older environments.

If Julia is missing, **Install Julia** runs the official installer from
`https://install.julialang.org`, installs Juliaup and its `release` channel,
then prepares Pluto and opens any waiting notebook. No Terminal commands or
administrator password are needed. New installations leave shell startup files
unchanged. Existing Juliaup installations keep their default channel; the launcher
saves the installed release executable for its own use. **Choose Julia…** remains
available for manual installations. Installation failures can be retried.
Quitting during installation waits for Juliaup to finish. No file association is changed
automatically on colleagues' Macs. The package is ad-hoc signed, not notarized.
See `Getting Started.txt` for installation and macOS download-security details.

Runtime-tested on Apple Silicon with Julia 1.11.6 / Pluto 1.0.3. Both CPU slices
are built and checked, but Intel execution and other Julia versions still need
validation on colleagues' machines. Rerun the integration checks before changing
the pinned Pluto version.

Closing the window keeps the session running. Quitting closes Julia's stdin;
the server then shuts down the notebooks and releases their workers. Stop acts
on one notebook; Interrupt uses Pluto's own interrupt operation, which may exit a
worker for some workloads.

## Pipe protocol

Commands are newline-terminated `command<TAB>base64(argument)` records on stdin:
`open`, `new`, `interrupt`, `stop`, `list`, and `appearance`. Base64 protects file paths containing
tabs, newlines, Unicode, or shell characters; paths are never evaluated as code.

Server stdout contains `PLUTO_KIND=payload` messages:

- `SETUP`: base64 first-run status.
- `READY`: authenticated local server URL.
- `OPEN`: authenticated editor URL to open in the browser.
- `STATE`: base64 snapshot; each line contains notebook UUID, base64 path,
  base64 editor URL, status, and worker PID (empty if unavailable), separated by tabs.
- `ERROR`: base64 error text.

Other output is kept in a bounded in-memory diagnostic log. Secret links remain
local; do not publish captured snapshots or diagnostic output containing them.

## Progress semantics

State-change and execution-done events delimit reactive runs. The tracker counts
unique cells queued, running, or producing new output during that run, including
short cells that finish between UI refreshes. Completed includes finished cells
with errors; errors are displayed separately. Unresolved notebook errors remain
visible after the status returns to Ready. A later partial run gets a fresh total.

## Validation

From this directory:

```sh
julia --project=Tests -e 'using Pkg; Pkg.instantiate()'
python3 Tests/test_server.py
python3 Tests/test_controls.py
julia --startup-file=no --project=Tests Tests/test_progress.jl
julia --startup-file=no --project=Tests Tests/test_appearance.jl
```

These start isolated temporary notebooks and check authenticated opening, path
encoding, duplicate-open reuse, worker isolation, interrupt/stop, shutdown, full
and partial run counts, fast cells, and errors. They do not stop the installed app.

Additional portability tests:

```sh
python3 Tests/test_setup.py
PLUTO_TEST_CLEAN_DEPOT=1 python3 Tests/test_setup.py
xcrun swiftc Sources/JuliaRuntime.swift Tests/Discovery/main.swift -o /tmp/pluto-discovery-test
/tmp/pluto-discovery-test
xcrun swiftc Sources/JuliaRuntime.swift Sources/JuliaInstaller.swift Tests/Installer/main.swift -o /tmp/pluto-installer-test
/tmp/pluto-installer-test
```

The clean-depot test downloads packages into a disposable directory, then checks
an offline relaunch using the same manifest. Discovery tests cover Juliaup, app
bundles, custom paths, saved preference priority, failed executables and timeouts.
Installer tests simulate fresh and existing Juliaup installations, verify that
existing defaults are preserved, and check failure propagation and temporary-file
cleanup. They do not download Julia or modify your installation.

## Memory sampling

The Julia adapter includes an existing worker PID in normal status snapshots;
it never starts a worker or makes a remote Julia call to obtain it. The app reads
RSS with `proc_pidinfo` every five seconds, checking that the PID belongs to a
child of its own Julia server. Missing or exited workers have no memory figure.

The sampling timer is invalidated while the window is closed, minimized, hidden,
or fully occluded. Showing the window triggers one immediate sample. Sampling
updates just the memory labels and does not rebuild notebook cards. There are
no shell commands or additional processes involved. RSS excludes subprocesses
and is not the same as Activity Monitor's Memory figure.

The native-memory and timer tests are in `Tests/Usage/main.swift`; compile them
with all `Sources/*.swift` files except `Sources/main.swift`. The control tests
also compare reported worker PIDs against PIDs written by the notebook workers.

CPU uses the cumulative `pti_total_user + pti_total_system` counters from the same
`PROC_PIDTASKINFO` response as RSS. `hw.tbfrequency` converts their native ticks to
seconds (also correct under Rosetta); a monotonic clock measures each interval.
100% represents one core, so multicore work can exceed 100%. The first sample and
first sample after resuming show `CPU —` until a second sample is available.
Pausing clears CPU baselines; PID and process birth time prevent reuse errors.
No additional timer, subprocess, worker call, or per-thread enumeration is used.
CPU includes user and system time of all worker threads, including exited threads,
but excludes separate child processes and GPU usage.

The usage test runs two busy background threads with a sleeping main thread and
checks CPU totals against `getrusage`, including platform timebase conversion.
Implementation reference for the native counter units:
https://github.com/giampaolo/psutil/blob/master/psutil/arch/osx/proc.c

## Notebook appearance

Choose Settings… (⌘,) in the app menu. Width, text/code sizes, cell spacing,
and side margins apply live to all notebooks opened through this launcher.
Numeric values are editable; each appearance override has a Use Pluto default
checkbox. Native font/color pickers and two-column layout are also available.
Two columns preserve folded cells and stack below 900 px. Browser selection
applies to new/opened tabs, including the per-session Open action.
Preferences stay on this Mac; Reset to Defaults removes every launcher override.
Notebook source files, cells, and execution state are never changed by styling.
Print/export styling is not overridden.

`Appearance.swift` owns the native controls and AppKit font/color panels.
`AppearanceSettings.swift` handles backward-compatible preferences, bounded CSS
generation, and opening notebook links in the selected browser. `appearance.js` installs one screen-only stylesheet using Pluto's
`injected_javascript_data_url` hook. `appearance.jl` registers a read-only
subscription on Pluto's authenticated WebSocket. Each tab holds one request;
a settings change resolves it with the latest revision, then the tab subscribes
again. There is no browser polling timer or additional server. Disconnected
subscriptions are pruned by the existing status loop. Settings changes enter
only through the launcher's stdin command pipe (`appearance`, base64 CSS).
These internal Pluto APIs are covered by the pinned 1.0.3 environment and should
be checked when updating Pluto.

Run `Tests/test_appearance.jl` in the Pluto environment to check initial state,
held subscriptions, update delivery, unchanged-value suppression, reset and
closed-client cleanup. Browser validation checks computed styles after native
control changes and reload, then verifies reset removes the stylesheet.

Settings model checks: compile `Tests/Appearance/main.swift` with all Swift
sources except `Sources/main.swift`. These cover migration, bounds, CSS escaping
and color validation, layout direction, persistence, and reset.

## License and attribution

Launcher code is available under the [MIT license](LICENSE).
The Pluto traffic-light artwork is from [Pluto.jl](https://github.com/JuliaPluto/Pluto.jl)
and remains covered by the [upstream MIT license](Resources/Pluto-LICENSE.txt).
This is an independent launcher, not an official Pluto.jl distribution.

Public builds use the bundle identifier `io.github.chelate.pluto-launcher`.
Preferences from earlier private builds use a separate macOS preference domain;
set your Julia/browser and appearance preferences again when switching builds.
