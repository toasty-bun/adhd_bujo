---
name: run-adhd-bujo
description: Launch and drive the adhd_bujo Flutter Windows desktop app for manual verification, screenshots, and coordinate-based UI automation. Use whenever asked to run, test, screenshot, or verify a UI change in adhd_bujo actually works on Windows.
---

# Running and driving adhd_bujo (Windows desktop)

This app has no populated accessibility/semantics tree on Windows (see
"Why coordinate-based" below), so verification is screenshot-driven:
take a screenshot, look at it, decide the next click/type target from
what's actually on screen, repeat.

## 1. Build

```bash
cd /c/Users/jrvpa/adhd_bujo
flutter build windows --debug
```

**Known gotcha — OneDrive cache lock**: the Flutter SDK lives under
`OneDrive\Desktop\dev-work\flutter`, and OneDrive's file sync can
transiently lock files the build tries to delete/rewrite, producing:
`Flutter failed to delete a directory at ...windows-x64-debug`. Just
retry the build; it's transient.

The built exe lands at
`build\windows\x64\runner\Debug\adhd_bujo.exe`.

## 2. Launch

**Do not use `flutter run -d windows`** in this environment — this
shell has no interactive stdin, so `flutter run`'s supervisor process
reports "Lost connection to device" and exits immediately after a
successful launch, even though nothing crashed. It's a false alarm
caused by the sandboxed shell, not a real bug — but it also means you
don't get a supervised/hot-reload session this way.

Instead, launch the compiled exe directly, detached, so it survives
independent of the shell that launched it:

```bash
cd /c/Users/jrvpa/adhd_bujo/build/windows/x64/runner/Debug
./adhd_bujo.exe > /dev/null 2>&1 &
disown
sleep 2
tasklist 2>/dev/null | grep -i adhd_bujo   # confirm it's alive
```

If it's already running from a previous session, no need to relaunch —
just rebuild (which overwrites the exe on disk; the *running* instance
keeps executing the old code until you kill and relaunch it) and then
stop the old process (`taskkill /F /IM adhd_bujo.exe` via PowerShell,
or find the PID via `tasklist` and kill it) before starting the fresh
build, or your driver actions will be exercising stale code.

## 3. Why coordinate-based, not accessibility-tree-based

Flutter's Windows embedder only builds its semantics tree when it
detects an active screen reader. Querying it via
`System.Windows.Automation` (`AutomationElement.FromHandle`), even with
a focus-changed event subscription, returns only:

```
[ControlType.Window] Name='adhd_bujo'
  [ControlType.Pane] Name='FLUTTERVIEW'
```

with no children — the semantics bridge simply hasn't activated. The
reliable trigger is toggling Windows Narrator on, but that's audible
(it speaks through the speakers), so unless a user explicitly opts into
that trade-off, drive the app by clicking/typing at known coordinates
within its client area and confirming the result via screenshots
instead.

## 4. The driver: `driver.ps1`

Dot-source it, then call its functions from PowerShell:

```powershell
. C:\Users\jrvpa\adhd_bujo\.claude\skills\run-adhd-bujo\driver.ps1

Get-BujoWindow                                   # finds + foregrounds the window
Invoke-BujoScreenshot -Path C:\scratch\shot.png  # crops to the app's client area
Send-BujoClick -Fx 0.5 -Fy 0.94                  # fractional coords (0..1) within client area
Send-BujoText -Text "Buy milk"                   # types into whatever has focus
Send-BujoKey -Key "{ENTER}"                       # raw SendKeys sequence
```

- `-Fx`/`-Fy` are fractional (0.0–1.0), relative to the app's *client
  area* (title bar/borders excluded) — this means they stay valid
  across window moves/resizes, since they scale with the window.
- `Invoke-BujoScreenshot -FullDesktop` captures every monitor instead,
  useful if you need to see outside the app window.
- Always click into a text field before `Send-BujoText`/`Send-BujoKey`
  — SendKeys goes to whatever currently has OS focus, not to a
  specific widget.
- After every action, screenshot and actually read the image (via the
  Read tool) before deciding the next step — don't chain actions
  blind.

## 5. Known coordinates (Rapid Log tab, at the window's default size)

Re-derive these from a fresh screenshot if the window has been resized
significantly, or for screens not listed here (Timeline, Collections,
Edit Entry, and their sheets/dialogs all have their own layouts — take
a screenshot first, don't assume).

| Target | Fx | Fy |
|---|---|---|
| "Today" nav destination | 0.17 | 0.94 |
| "Timeline" nav destination | 0.50 | 0.94 |
| "Collections" nav destination | 0.83 | 0.94 |
| Quick-add text field (Rapid Log) | 0.30 | 0.86 |

## 6. DPI note

This machine runs at 100% display scaling (96 DPI), so no DPI-awareness
correction was needed for coordinate math. If this ever moves to a
scaled display, re-verify `Get-BujoClientRect` output against a real
screenshot before trusting fractional coordinates.
