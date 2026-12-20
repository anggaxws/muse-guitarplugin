# Muse Distortion

A local macOS AUv3 guitar effect for GarageBand. The five studio targets are **Prototype** sounds awaiting listening tests. Reapers Solo and Plug In Baby Intro are separate experiments. No audio leaves the Mac.

## Try it

1. Build with `make` on macOS with Apple Command Line Tools, a recent Swift compiler and Python 3. The deployment target is macOS 13. The Xcode project wraps the same Makefile in an external build target. The build uses ad hoc signing by default. To specify a local identity use `make SIGN="your identity"`.
2. Run `open build/Muse.app` once for registration. Leave the app bundle in place. Start or reopen GarageBand and enable Audio Units in its settings. On a clean guitar track, open Smart Controls and insert **Audio Units → Angw → Muse Distortion**. If missing, run `make validate` and inspect the AU validation output.
3. Use a wired input and headphones. Bypass existing amps and cabinets. If the guitar doubles, check direct and software monitoring. Start with low monitoring volume.
4. Choose **Check input** while monitoring. Mute, play quietly and strum hard for four, three and three seconds respectively. Successful calibration applies a threshold to Auto presets. Adjusting Noise Gate selects manual mode. For gate bypass set Reduction to zero. Repeat calibration after changing guitar, input or trim.
5. Search for **Psycho** and click **Main riff**. Search alone leaves playback alone. Change a control, then toggle **Compare** to hear the starting preset. Switch to **Chorus** and back to recall edits. Use **Suggested** for unlisted parts. For fuzz, try **Modernize** and **Original**.
6. Name and save a personal copy in the extension's local preferences. Save the GarageBand project separately for the selected sound, calibration and per-part edits. Returning to a saved part retains in-session edits until **Reset part**. Use **Performance** to try ±12 semitones or the gated fuzz oscillator. Both default to zero.

## Reducing buzz in v0.4

With track monitoring active, stop playback and mute the guitar strings before clicking **Check input**. Keep the guitar volume at its playing level. Keep the strings muted for four seconds, then follow the prompts for a soft note and hard strum. The gate measures the filtered input after the notches settle. A failed or cancelled check keeps your old settings. The plugin analyzes one second of muted input locally for 50 and 60 Hz mains interference and harmonics. Only the frequency selection and calibration values are saved in project state.

When detected, toggle **Buzz filter** while playing to compare. Set the manual Hum selector to Off to use the learned filter. It follows the input across song changes. Repeat calibration after changing guitars or locations. For broadband hiss the gate can quiet pauses, but noise during playing may remain.

Use **Mute test · 3 s** while monitoring through headphones with the effect enabled. If amplified guitar remains audible, check the interface’s direct monitor mix and other monitored tracks. For a note that cuts off, toggle **Gate** off briefly. If that restores the note, repeat calibration or lower Noise Gate a few dB. For buzz during playing, compare a clean recorded take with Bypass on and off, then try another cable at the same gain and guitar position.

## Verification

| Command | Coverage |
| --- | --- |
| `make test` | Synthetic DSP, impulse and pitch checks, catalog, calibration, snapshot validation, mono/stereo AU rendering, host bypass, switching and reference level |
| `make` | Tests, app and embedded extension, property lists and signature |
| `make stress` | Accelerated mono engine run with 50 alternating 24-second sections at each rate |
| `make validate` | Opens the built app, runs Apple auval and requests the registered editor and document snapshot out of process |

Local checks ran on Mac17,3 with macOS 27.2.1, GarageBand 10.4.14 installed, and no wired guitar interface. The in-process AU test uses 256 frames at 48 kHz. Apple validation exercised multiple block sizes and rates. The synthetic rhythm impulse peaked 13 samples after input at 44.1 kHz and 14 samples at 48 kHz with the gate attenuation disabled. A warmed-up 250 Hz tone at 48 kHz measured 125 and 500 Hz at the sweep endpoints with onset around 4.2 and 6.0 ms. Pitch delay varies with read position over a 32 ms window. These measurements exclude hardware and host latency.

## Before release

- Verify monitoring and offline project reopening in GarageBand with a wired interface. Record pickup, interface, sample rate, buffer, total latency and macOS and host versions. Save My riff, switch parts, reopen, and check trim, gate, levels and edits.
- Replay one clean take through each candidate and generic control. Match levels by ear and measurement. Compare and Modernize use a short synthetic RMS estimate. The cabinet, ambience and oversampling stages are lightweight models. Evaluate aliasing, CPU, low-string separation, pick attack, decay and fizz. Test pitch with tapped notes. Expression controller mapping is pending.
- Run five-player recognition and setup trials before promoting any sound to Curated. Measure idle RMS, soft attacks and sustain on real takes. Run real-time 20-minute sessions with 50 changes at both rates and listen for clicks and dropouts. The accelerated stress test cannot verify those host or listening criteria.
- For distribution, supply production identifiers, signing and notarization. This build is for local evaluation.

The editor and catalog live in `Sources/Editor.swift` and `Sources/Model.swift`. The AU in `Sources/Unit.swift` publishes settings to the preallocated renderer in `Sources/Bridge.mm`. Keep the indexed controls in sync with `Sources/Engine.hpp` and version snapshots when changing the layout.
