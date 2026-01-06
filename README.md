# Acapella Matcher (prototype)

SwiftUI macOS utility that pairs acapellas with instrumentals by comparing BPM and musical key metadata. This first cut focuses on quick experiments without needing DJ service credentials.

## Features

- Folder-based import for separate Acapella and Instrumental libraries (MP3/WAV/AIFF/FLAC/M4A).
- Lightweight heuristics that read filenames for BPM (e.g., `124BPM`, `- 125 -`) and key hints in either Camelot (`8A`) or spelled notes (`Am`, `C# major`).
- Match engine that scores compatible instrumentals, considering direct BPM matches, half/double-time pairings, and key relationships (parallel/relative/fourth-fifth).
- Simple Finder reveal buttons so you can jump straight to the audio files.
- Mock-data loader so you can preview the UI without any local files.
- Built-in Library of Congress browser so you can pull in royalty-free speeches/music as raw material.
- Archive.org browser for digging through classic speeches, radio airchecks, and public-domain recordings.
- Inline mix previewer: click any match to hear the acapella + instrumental blended together with auto tempo/pitch adjustments.
- Per-track mute controls with latch + “tap mute” buttons so you can drop vocals or instrumentals in/out live while previewing.
- Independent scrub bars and gain sliders for each deck so you can line up vocals vs instrumentals and rebalance levels without touching a DAW.
- Automatic BPM/key enrichment: instrumentals are cross-referenced against TheAudioDB to fill missing metadata, improving match accuracy even when filenames are messy.

> ⚠️ Metadata scraping and actual audio analysis are not wired up yet; this build only inspects filenames. Add BPM/key markers to your files (e.g., `Artist - Track 124BPM 8A.mp3`) for best results.

## Requirements

- macOS 13.0 Monterey or newer.
- Swift toolchain 6.2+ (Xcode 16.2 or corresponding Swift toolchain, already set up in this environment).

## Running the App

```bash
cd acapella-matcher
swift run
```

SwiftPM will launch the SwiftUI app. Pick your Acapella and Instrumental folders, wait for the scan to finish, and select any vocal to see suggested backing tracks.

> The app remembers the last folders you selected, so the next launch automatically reloads those libraries unless you choose different directories.

### Library of Congress Browser

- Click **Browse Library of Congress** in the sidebar panel.
- Type a keyword (e.g., “state of the union”, “ragtime”) and run the search—the app calls the public LOC audio API and lists speech/music artifacts with direct download links.
- Use **Open Detail Page** or **Download Audio** to pull assets into your browser, then place them inside your Acapella/Instrumental folders and refresh the library.
- The feature only hits the LOC endpoints; no credentials are required, but you must be online.

### Archive.org Browser

- Click **Browse archive.org** to open a similar search sheet backed by the Internet Archive advanced search API (filtered to audio media).
- Query by artist, genre, or topic; the UI surfaces metadata plus quick links to the item page and the downloadable file list.
- Drop any downloaded MP3/WAVs into your folders and rescan to let the matcher pick them up.

### Auditioning Mixes

- After selecting an acapella, scroll through the suggested matches on the right.
- Hit **Preview Mix** on any row to launch the built-in AVAudioEngine blend; the app time-stretches and pitch-shifts the vocal to align with the instrumental, then plays both together.
- Use the Mix Preview card at the top of the detail pane to monitor status and stop playback at any time. Adjustment notes (tempo rate, pitch shift) are shown so you can recreate the settings elsewhere if needed.
- Mute either side from the **Mix Preview** panel or hold the **Tap Mute** buttons for quick “drop out/drop in” effects (perfect for auditioning transitions).
- Use the per-track scrub bars to jump to any point in each file (great for checking choruses vs intros), tweak the gain sliders to rebalance levels, and nudge pitch ±10% in 0.1% increments when you want manual detune beyond the auto key match.
- Finder buttons still work while the mix runs, so you can reveal the files and drag/drop into other apps if you want to refine further.

### Creating a Shareable .app Bundle

1. Run the bundler script:
   ```bash
   cd acapella-matcher
   ./scripts/build_app_bundle.sh
   ```
2. The script compiles a release build and writes `dist/AcapellaMatcher.app`.
3. Zip it up to share: `cd dist && zip -r AcapellaMatcher.zip AcapellaMatcher.app`.
4. Recipients can unzip and double-click the app like any other unsigned macOS app (they may need to right-click → Open the first time to bypass Gatekeeper).

## Next Steps

- Integrate true BPM/key detection using AVAudioEngine + Accelerate or external analyzers (Aubio/Essentia).
- Add metadata connectors for Beatport/Traxsource/Spotify Audio Analysis once API credentials are available.
- Persist track libraries + user overrides to Core Data / SQLite instead of in-memory arrays.
- Expose fine-grained match filters (confidence thresholds, tolerance tweaks, sort by manual overrides).
