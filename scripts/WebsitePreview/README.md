# OnTimely website previews

Run `./scripts/render-website-preview.sh` from the repository root with Xcode installed and a macOS desktop session active. A temporary window appears during capture. The renderer exits automatically and saves both themes in a fresh `Design/WebsitePreview-<timestamp>/` folder. Existing exports are left alone.

Edit `SampleData.swift` to change the fictional photography project, tasks, notes, sections and payments. The screenshot process uses English, USD and a process-local time zone that keeps the example day at lunchtime.

The script builds a separate executable with `WEBSITE_PREVIEW`. The regular OnTimely scheme still opens live data. **Only use the script for sample screenshots.**

- The preview shares the app's SwiftUI views and models. It excludes the regular launch path, persistent container, notifications, shortcut registration, calendar importer, exchange-rate client and updater.
- SwiftData is memory-only with CloudKit disabled. The section store uses a new temporary directory. The process has a separate bundle identifier and home, with sandbox rules denying network connections and access to the normal data directories.
- ScreenCaptureKit selects the preview process's own window by window ID. It never falls back to a screen capture.
- The script stops on failure and removes its temporary app and sample storage on exit. No upload or publishing step is included.
