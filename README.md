# Enterprise Engineering Simulator 2

A cross-platform (Windows, Linux, Android) engineering-station simulator for the USS Enterprise NCC-1701-D
(Galaxy class), with LCARS panels and a systems model based on *Star Trek: The Next Generation Technical
Manual* (Sternbach and Okuda, 1991), the project's single source of truth.

> **Fan-made, not affiliated with Paramount/CBS.** Star Trek and all related names, ships and designs are
> trademarks of their respective owners. This is a non-commercial fan project. It uses original artwork
> and free fonts, and it contains no text or images from the books or shows.

## Status

Playable on desktop; builds for Windows, Linux and Android.

- **Ship:** the 1701-D with 16 stations (panels): MSD, warp core, fuel, EPS, shields, impulse, SIF/IDF, damage control,
  nacelles, deflector, weapons, environment, computer, engineering log, core cutaway and flow map.
- **Play modes:** engineering sandbox (Free Play with starting configurations, fault modes, a clock and an interactive flow map), 9 scenarios (core breach, Borg drain, coolant leak, pod containment loss, SIF/IDF cascade, saucer
  separation at warp, cold start on auxiliary power, Bussard refuel, reduced-power survival) and seeded Free Play.
  Runs can be saved to named slots and loaded again (save format 2; saves of main at 14bc813 are migrated).
- **Verified:** the full test suite and the static checks pass; the Linux and Windows debug exports build and the Linux
  export starts headlessly; CI builds the Android debug APK.
- **Not verified yet:** the Windows build running, installing the APK on a device, real touch input, and a signed
  Android release. The signed release job needs the three `ANDROID_RELEASE_KEYSTORE_*` secrets in the `release`
  environment of the repository; its first step names any that are missing.

The ship data is audited against the manual and the source ledger; see the plan for scope.

## Engineering sandbox (Free Play)

Open the **Sandbox** tab (or the *Sandbox* button on the station menu), then:

1. Choose how the ship starts: **Normal cruise**, **Cold ship** (dark, on auxiliary power: bring the core online with the three start-up steps) or
   **Ready for warp** (core online, in warp mode).
2. Choose the faults: **Seeded** (random faults, same seed gives the same faults), **Quiet** (none) or **Manual** (you introduce them). Optionally type a seed.
3. Press **Start sandbox**. The clock bar appears under the tabs: pause, **Step** one tick while paused, 1x, 2x or 4x. It shows the speed actually reached if the device cannot keep up.
4. Operate the ship from the stations. Select a conduit or system on the **Flow map** (or a tile on any station): the map halos its feeds, loads and idle routes,
   and the panel beside it shows delivered against requested power, trend graphs with your commands and faults marked, and the controls (isolate or restore a conduit,
   allocation and priority, jump to the owning station). A refused command says why.
5. Back on the Sandbox tab, **Cut EPS conduit**, **Coolant leak** and **Injector fault** introduce faults; **Reset experiment** (press twice) restarts with the same
   start and seed. Saves keep the whole experiment, including the options.

Details and decisions: [`docs/decisions/0009-phase10-sandbox.md`](docs/decisions/0009-phase10-sandbox.md).

## Setup, run, test

Needs `bash`, `curl`, `unzip`, `git` and Python 3. Tools are installed outside the repository
(`~/.cache/enterprise-sim2/godot`, or `GODOT_HOME`) at the versions pinned in [`scripts/pins.env`](scripts/pins.env).

```bash
scripts/install_godot.sh        # Godot 4.7.2 and its export templates, checked against pinned SHA-512 values
scripts/install_gdunit4.sh      # GdUnit4 into addons/ (git-ignored)
. scripts/env.sh                # sets GODOT_BIN
"$GODOT_BIN" --path .           # run the game (add --headless --quit-after 120 to smoke-test without a display)
```

```bash
scripts/run_tests.sh [res://tests/...]   # GdUnit4, headless; fails also when the report lacks a test of the given paths
scripts/run_tests_parallel.sh            # the whole suite as the three CI shards at once (about 15 minutes on 4 cores)
scripts/check_sim_purity.sh && python3 -I scripts/check_ship_sources.py && scripts/selftest_checks.sh && scripts/test_shards.sh --check
```

Exports go to `build/` (`scripts/export.sh linux|windows|android [debug|--release]`); Android needs
`scripts/setup_android.sh` first (JDK 17, downloads the SDK). `--release` signs with the keystore named by
`GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `..._USER` and `..._PASSWORD`; check them first with `scripts/check_release_signing.sh`
(the CI secret names are in the script header). `scripts/check_font_license.py <artifact>` proves that an export carries the
Antonio notice and the full OFL text.

## Documents

- [`docs/PLAN.md`](docs/PLAN.md): scope, source of truth, systems model, panels, milestones.
- [`docs/sources.md`](docs/sources.md): the source ledger. Every Star Trek value and engine fact used by
  the project is recorded there with an official source.
- [`docs/decisions/`](docs/decisions/): engine fact sheet and decision records.
- [`docs/progress.md`](docs/progress.md): per-phase work log.

## Licence

Code is released under the [MIT licence](LICENSE). The Antonio font is under the SIL Open Font License 1.1
([`ui/themes/tng/fonts/OFL.txt`](ui/themes/tng/fonts/OFL.txt)); every build carries its copyright notice and the full text.
