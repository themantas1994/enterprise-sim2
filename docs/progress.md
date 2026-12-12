# Progress log

## Phase 1: research, engine decision, skeleton (2026-11-25)

Goal: source ledger for the 1701-D, the engine decision, and a project skeleton that builds for Windows,
Linux and Android in CI.

### Spawn log

One line per spawned worker: agent, task, model, effort, result.

| agent | task | model | effort | result |
|---|---|---|---|---|
| Iris (R1) | 1701-D source ledger: every Appendix A value checked against the TNG Technical Manual OCR text | sonnet | medium | 171 ledger rows (170 verified, 1 unverified: D-IMP-004, OCR unreadable); 6 differences from the plan appendix reported, phaser value corrected in PLAN |
| Iris (R2) | engine fact sheet (Godot, Flutter, Unity, Bevy/egui) | sonnet | medium | docs/decisions/engine-facts.md, 79 lines; build sizes and several items marked "not verified" |
| Dara (A1) | engine decision from the fact sheet and PLAN only | opus | high | ADR 0001: Godot 4.7.2, GDScript, Compatibility renderer, GdUnit4; unknowns C1 to C6 listed |
| Kit (K1) | project skeleton, headless test runner, CI workflow | sonnet | medium | skeleton built; Linux, Windows and Android debug exports and tests ran locally; C1 to C4 closed (see notes) |
| Nora (N1) | CI, keystore and signing review of the K1 commit | sonnet | high | no high findings; 2 medium, 4 low confirmed, 3 plausible; all 5 action pins matched their tags |
| Kit (K1 fixes) | fix confirmed N1 findings (same worker resumed) | sonnet | medium | fixes 1 to 6, 8, 9, 10 applied plus SDK root change; re-run from clean state |

### Notes

- Opus use (Dara): the engine choice fixes the whole project on three platforms and is costly to reverse; it was one bounded call on a prepared fact sheet.
- Agent types: the plan names `implementer` and `reviewer` types. This session only offers `general-purpose` (an `implementer` call was rejected as not found), so Kit and Nora ran as `general-purpose` with the model and effort of the plan.
- Source gate: the engine decision cites ENG ids from the fact sheet; the engine facts the skeleton uses were copied into `docs/sources.md` as `ENG-GODOT-*` rows, and Kit appended `ENG-CI-*` rows for action pins and tool downloads.
- Open from N1 (not fixed): finding 7 (cached download marker; covered by the pinned checksums) and CODEOWNERS (needs a named owner).

### Verification (run 2026-11-25 from a clean state, fresh tool directory, build/, addons/ and .godot/ removed)

Each step ran with `set -uo pipefail`, its own log, and its real exit status.

| step | exit |
|---|---|
| install Godot 4.7.2 editor and templates (checksums pinned in scripts/pins.env) | 0 |
| install GdUnit4 (pinned commit) | 0 |
| scripts/check_sim_purity.sh | 0 |
| scripts/check_ship_sources.py | 0 |
| scripts/selftest_checks.sh (both checks fail on bad input) | 0 |
| scripts/run_tests.sh: 3 test cases, 0 errors, 0 failures (JUnit XML) | 0 |
| export Linux / Windows / Android debug (0 ERROR lines in each log) | 0 / 0 / 0 |
| Android SDK and debug keystore setup (scripts/setup_android.sh) | 0 |

Artifact sizes: Linux 73,710,816 B; Windows exe 103,183,728 B; Android APK 56,968,369 B.
No keystore, tool directory or build output is tracked in git.

Not verified: the GitHub Actions workflow has not run on GitHub (YAML parse only); the exports were not run
on a real Windows machine or an Android emulator; the Android APK has not been installed on a device.

### ADR 0001 checks

- C1 GdUnit4 on Godot 4.7.2: passes with v6.2.3 (README lists 4.7 and 4.7.1 only); no fallback to 4.7.1.
- C2 and C3 (scanline shader on Compatibility, `_draw()`): drawn correctly on Linux in a software-GL screenshot;
  not yet run on Windows or Android.
- C4 debug keystore in CLI export: the export generated its own when the variables were unset; CI still creates one.
- C5 workflow: unrun on GitHub. C6 sizes: recorded above.

### Plan check

Spawns match the model and effort of the agent plan (Orson sonnet/high confirmed at session start; Iris sonnet/medium;
Dara opus/high; Kit sonnet/medium; Nora sonnet/high). One mismatch: Kit and Nora ran as the `general-purpose` agent type
because `implementer` and `reviewer` are not available in this session. One spawn beyond the plan: Kit was resumed once
to fix the confirmed review findings, as requested.

## Phase 2: simulation core (2026-11-25)

Goal: the ship-independent simulation core with tests, no UI (PLAN.md section 3, milestone 2).
Accept: GdUnit4 tests cover power shortage shedding, conduit cut and reroute, reactor overload to breach,
ejection, and same seed gives the same run; all CI jobs on the PR are green.

Orson's session check at start: `get_session` reported model claude-sonnet-5-5, effort high.

### Spawn log

One line per spawned worker: agent, task, model, effort, result.

| agent | task | model | effort | result |
|---|---|---|---|---|
| Kit (K2) | sim core in sim/core with tests first (shedding, reroute, overload to breach, ejection, determinism, save/load) | sonnet | medium | 33 test cases pass; purity, selftest and ship-source checks exit 0; no real ship values in sim/ or tests/ |
| Mae (M1) | full headless suite twice, same seed; snapshot comparison across two processes, different seed, save/load continuation (no code changes) | sonnet | medium | all four comparisons PASS (identical JUnit results, byte-identical 600-tick snapshot hashes, different seed differs, save/load and JSON round trip continue identically) |
| Greta (G1) | review of `git diff main...HEAD` (commit 02f7120) | sonnet | high | no blockers, 2 major, 7 minor (4 more dropped); 6 confirmed and fixed, 3 not acted on (see notes) |
| Kit (K2 fixes) | fix confirmed G1 findings 1 to 6, tests first (same worker resumed) | sonnet | medium | 45 test cases pass; purity, selftest and ship-source checks exit 0 |

### Notes

- Agent types: the plan names `implementer` and `reviewer` types. This session only offers `general-purpose`, so Kit and Greta ran as `general-purpose` with the model and effort of the plan (same mismatch as Phase 1). Mae is `general-purpose` in the plan.
- Order: the checks, Mae and Greta ran serially on the committed diff; Kit was resumed once for the confirmed findings, as requested.
- G1 findings fixed: (1) dead or ejected nodes still passed power along a path; (2) `from_save` validated only top-level keys; (3) `set_priority`, `set_output` and `set_demand` accepted huge values and `set_output` overwrote the hard maximum (now a separate `output_limit`); (4) loader coerced wrong types; (5) startup countdown not pinned by its test; (6) breach damage "applied once" test too weak.
- G1 findings not acted on: destroyed conduit reports state "cut" (documented ambiguity, cosmetic); path-search iteration guard on very lossy or very large graphs (unconfirmed); the remark about this log naming agents (this file is the one place the spawn log lives).
- Eject question from Mae's run: the scripted `reactor_eject` at tick 450 was correctly rejected because the reactor had already reached breach at tick 23; an accepted eject before the breach tick ends in `ejected` with no breach (probe-confirmed by G1).
- Solver limitation (documented in `sim/core/power_solver.gd`): greedy nearest-source allocation in priority order, not a global max-flow. Fine for the Phase 2 criteria; revisit in Phase 3 if a real ship graph needs optimal routing.
- Source gate: no Star Trek or platform values were used; the fixtures are invented placeholders. Real ship values stay for Phase 3 via `docs/sources.md`.

### Verification (run 2026-11-25 by the main session, after the fixes)

Each step ran with `set -o pipefail`, its own log, and its real exit status.

| step | exit |
|---|---|
| install Godot 4.7.2 editor and templates, install GdUnit4 (pinned) | 0 / 0 |
| scripts/check_sim_purity.sh | 0 |
| scripts/run_tests.sh: 45 test cases, 0 errors, 0 failures, 0 orphans | 0 |
| scripts/selftest_checks.sh | 0 |
| scripts/check_ship_sources.py | 0 |

Baseline before the phase: 3 test cases, all passing. After Kit's first pass: 33. After the review fixes: 45.

Not verified: the GitHub Actions run on the PR (see the PR for its status); cross-platform float determinism is not claimed (same-platform claim from ADR 0001).

### Plan check

Spawns match the model and effort of the agent plan (Orson sonnet/high confirmed at session start; Kit sonnet/medium; Mae sonnet/medium; Greta sonnet/high). One mismatch: Kit and Greta ran as the `general-purpose` agent type because `implementer` and `reviewer` are not available in this session. One spawn beyond the plan: Kit was resumed once to fix the confirmed review findings.

## Phase 3: NCC-1701-D playable (2026-11-25)

Goal: ship data, TNG LCARS widget kit, panels for MSD, warp core, fuel, EPS grid, shields, impulse, SIF/IDF and
damage control, and 3 scenarios: core breach, Borg drain, coolant leak (PLAN.md section 8, milestone 3).
Accept: each scenario can be won and lost (headless GdUnit4 tests for both paths); panels readable at 1280x720
and on a 6-inch phone; all CI jobs on the PR green.

Orson's session check at start: `get_session` reported model claude-sonnet-5-5, effort high.

### Spawn log

One line per spawned worker: agent, task, model, effort, result.

| agent | task | model | effort | result |
|---|---|---|---|---|
| Iris (R1) | ledger gaps for the 1701-D ship data, 3 scenarios, font licence and platform facts | sonnet | medium | 22 rows (Borg, coolant, core breach on-screen canon; Antonio and Oswald OFL 1.1; 48 dp; Godot 4.7 UI facts). EPS, core output, impulse reactors and damage control could not be sourced: the manual text is lending-restricted (HTTP 401), nothing bypassed |
| Orson (inline) | 9 `estimate` ledger rows for the unsourced groups (D-EPS-001..003, D-CORE-004/005, D-IMP-009/010, D-COOL-003, D-DMG-001) and the component contract (ADR 0002) | sonnet | high | rows labelled estimate with the reason; ADR 0002 written before Kit and Lyra started |
| Kit (K3) | ships/1701d.json, sim/systems, 3 scenarios, tests (own worktree) | sonnet | medium | 135 components, ShipRuntime, 3 scenarios, 126 tests; one generic core change (`add_heat`, 3 tests); greedy solver sufficient |
| Lyra (L1) | tng kit, 8 panels, station menu, scenario select and status, SimHost (own worktree, parallel with Kit) | sonnet | medium | 15 UI tests; Antonio font from the pinned commit, checksum matches; UI built against a fake runtime |
| Mae (M2) | tests, real-runtime run, panel screenshots at both sizes, panel-to-sim check, Android | sonnet | medium | 141 cases pass twice; all 3 scenarios lost with no input; found no UI controls for ship commands, scenario state carried over, phone layout cut off; APK builds, emulator not verified (no KVM, no emulator binary, no system image) |
| Greta (G1) | review of `git diff main...HEAD` | sonnet | high | 3 major (UI cannot win 2 scenarios; raw repair bypasses damage control; second scenario inherits a destroyed ship), 6 minor; all confirmed, fixed |
| Nell (S1), first run | realism review | fable | high | failed at start: API 429, fable usage credits exhausted; no result |
| Nell (S1), stand-in | realism review | sonnet | high | 1 high (shield level below Alert minimum), 4 medium, 8 low, read-only (Godot not run); 12 acted on, 3 documented as simplifications |
| Kit (K3 fixes) | confirmed findings from Greta and Nell, tests first (same worker resumed) | sonnet | medium | 158 cases; send() rejects raw repair, damage, add_heat; scenario start resets the ship in place; shield level 0.85..1; per-hull SIF/IDF rule |
| Lyra (L1 fixes) | confirmed UI findings (same worker resumed) | sonnet | medium | ship-command controls on every panel, layout fixes, SimHost validity and dispose, UI-driven win tests for all 3 scenarios; 173 cases |
| Mae (M2 re-run) | second QA pass and new screenshots (same worker resumed) | sonnet | medium | 173 cases twice, 0 failures; all 3 scenarios lost with no input and a second scenario starts on a healthy ship; every new ship command accepted, raw repair/damage/add_heat rejected; APK builds (57.2 MB); emulator not verified; 3 low layout leftovers |
| Lyra (L1 layout round) | untruncated captions, text floor, re-shot screenshots (same worker resumed) | sonnet | medium | 174 cases; truncation and text-floor tests added; 18 screenshots re-shot and viewed |

### Notes

- Agent types: the plan names `implementer` and `reviewer` types; this session offers `general-purpose` (and a few unrelated ones). Kit, Lyra, Greta and Nell ran as `general-purpose` with the model and effort of the plan (same mismatch as Phases 1 and 2).
- Model deviation: Nell is planned as fable/high. Her fable run died on an API usage-credit error before producing anything, so the review was re-run on sonnet/high. This is a deviation from the plan table; a fable review of ships/1701d.json is still outstanding.
- Source gate: the TNG Technical Manual text could not be read in this session (the only online text copy is lending-restricted). Everything the ship file takes from EPS, core and nacelle power, impulse reactors, backup generators, coolant loops and damage control is `estimate` (rows D-EPS-*, D-CORE-004/005, D-IMP-009/010, D-COOL-003, D-DMG-001). D-IMP-004 stays unverified and unused. These rows should be checked against a readable copy of the manual.
- Power unit is MW. Canon-scale rows (D-IMP-003, D-SHLD-016, D-NAVD-009) do not drive live values. Cruise shield draw is the ledger's 1,152 MW (D-SHLD-011).
- Core change: `add_heat` command in sim/core (generic; coolant needs to add and remove heat), with tests.
- Solver: the greedy priority allocator was sufficient for the 1701-D graph (trunk cut reroutes through `eps_cross_link`, shedding follows priority). Known side effect: the nearest source is always preferred, so load balancing between reactors is done with setpoints.
- Documented simplifications: core ejection is manual only (D-SAFE-003..005); no shield backup service timer (D-SHLD-009); Borg shield adaptation is a gameplay mapping of D-BORG-001/002 and the power drain is a gameplay invention (D-BORG-004, estimate); Separated Flight and diagnostics (D-MODE-009/010, D-DIAG) are not modelled; runtime and system state have no save/load.
- Open: theme is built once at startup (no rebuild on window resize or rotation); tank fill bars scale against the highest level seen because the snapshot has no tank capacity; the Android emulator smoke test is not verified.
- Repo hygiene: the existing Phase 1 convention names agents in this file and in the `verified_by` column of older ledger rows; no new file outside this log names an agent, memory or the config repo.

### Verification (run 2026-11-25 and 2026-11-26 by the main session on the merged tree)

Each step ran with `set -o pipefail`, its own log, and its real exit status.

| step | exit |
|---|---|
| install Godot 4.7.2, GdUnit4 (pinned) | 0 / 0 |
| scripts/check_sim_purity.sh | 0 |
| scripts/check_ship_sources.py (ships/1701d.json) | 0 |
| scripts/selftest_checks.sh | 0 |
| scripts/run_tests.sh: 174 test cases, 0 errors, 0 failures, 0 orphans | 0 |
| QA: scripts/run_tests.sh twice, same counts (173 cases at the time) | 0 / 0 |
| QA: main scene with the real runtime, 300 ticks, no errors | 0 |
| QA: scripts/export.sh android debug (APK 57,212,892 B) | 0 |

Test growth: 45 cases before the phase; 141 after the first merge; 158 after the runtime fixes; 174 final.
Scenario win and loss paths are tested headless by command (tests/scenarios) and by panel buttons (tests/ui).
Screenshots: docs/screens/1701d/ (station menu and 8 panels, each at 1280x720 and phone landscape 2160x1080 px
at 402 dpi, 864x432 dp, with a UiScale override because xvfb has no 402 dpi). All 18 were looked at; the only
truncated text left is the scenario title in the phone status strip.

Not verified: the Android emulator smoke test (no /dev/kvm, no emulator binary, no system image in the
container; the APK was built but never installed or run); the GitHub Actions run on the PR (see the PR for its
status); the Windows export was not run on a real Windows machine; the manual-derived values listed in the notes
are estimates; the 3 "decode Variant" error lines in the test log come from a deliberate bad-data from_save test
and do not fail the suite.

### Plan check

Orson sonnet/high confirmed at session start. Spawns match the agent plan table (Iris sonnet/medium, Kit
sonnet/medium, Lyra sonnet/medium, Mae sonnet/medium, Greta sonnet/high) with these mismatches: (1) Kit, Lyra,
Greta and Nell ran as `general-purpose` because `implementer` and `reviewer` are not available in this session;
(2) Nell is planned as fable/high, her fable run failed on an API usage-credit error and the review ran on
sonnet/high instead; (3) spawns beyond the plan: Kit, Lyra and Mae were each resumed for fix rounds, Lyra twice;
(4) Iris could not source four value groups, so the main session wrote the estimate rows; (5) Lyra was hired for
this phase (roster entry in the config repo).

## Phase 4: NCC-1701-A (2026-11-26): partial, ship data held

Goal (PLAN.md section 8, milestone 4): the NCC-1701-A playable: ship data, film-era (tmp) widget kit with CRT
shader, panels and 3 scenarios (intermix imbalance, emergency manual restart, battle damage with the warp-fed
phaser rule). Accept: each scenario won and lost by command and by panel buttons; panels readable at 1280x720 and
on a 6-inch phone; all CI jobs green.

Status: NOT met. Under the new source rule (docs/sources.md, Rules) no Star Trek ship value may be used until it is
found and confirmed canon. The three 1701-A books could not be read, so ship data, panels and scenarios are held
and not built. Only the parts that use no ship value were built: the film-era kit and the CRT shader.

Orson's session check at start: `get_session` reported model claude-sonnet-5-5, effort high. The working branch was
at the Phase 1 commit; it was fast-forwarded to `main` (Phases 2 and 3 merged) before any work.

### Spawn log

One line per spawned worker: agent, task, model, effort, result.

| agent | task | model | effort | result |
|---|---|---|---|---|
| Iris (R1) | 1701-A source gate: ship values, 3 scenarios, font, Godot Compatibility facts | sonnet | medium | 45 rows: 3 scenarios, phaser/shield/torpedo/power/alert film rows, Exo 2 font (ENG-FONT-006..008), Godot rows (ENG-GODOT-019..022). All three books unreadable (lending-restricted, HTTP 401, or no copy online); StarTrek.com has no text; nothing bypassed; every book-only value NOT RECORDED |
| Orson (inline) | source rule in the ledger, ADR 0003 (partial contract), refit labels and transcript note after review | sonnet | high | ADR 0003 written before Lyra started; held systems listed in it |
| Lyra (L1) | tmp widget kit, Exo 2 font, CRT shader, kit gallery, tests, Compatibility screenshots (no panels) | sonnet | medium | 12 widget files, shader, gallery, 9 tests; font checksums match the ledger; 183 cases |
| Greta (G1) | review of `git diff origin/main...HEAD` | sonnet | high | 3 medium, 5 low; 8 of 8 film rows spot-checked match; all confirmed except two items left as documented (see notes) |
| Lyra (L1 fixes) | confirmed G1 findings (same worker resumed) | sonnet | medium | BackBufferCopy per overlay, drawn-size text-floor tests for all widgets, resize handling, token and banner fixes; 189 cases |
| Kit (K3) | not spawned | n/a | n/a | held: no confirmed canon for any ship system |
| Mae (M2) | not spawned | n/a | n/a | held: no panels to screenshot; emulator not possible here (no /dev/kvm, no emulator) |
| Nell (S1) | not spawned | n/a | n/a | held: no ships/1701a.json or 1701-A systems to review |

### Notes

- Agent types: `implementer` and `reviewer` are not available in this session, so Lyra and Greta ran as `general-purpose` with the planned model and effort (same mismatch as Phases 1 to 3).
- Source gate result: values RECORDED: phaser power through the main engines and cut off in an imbalance (A-PHAS-001), shield lower and re-raise time (A-SHLD-004), the wormhole, manual restart and Reliant battle sequences (A-SCN1/2/3-*), alert sequences, auxiliary power sequences. NOT RECORDED (books only): reactor layout, intermix chamber and shaft, dilithium frame role, reactor output, nacelle and conduit counts, reactor procedures; impulse engine count, location, output; phaser bank count, locations, output; torpedo tube count and stowage; shield layout, facings, output; navigational deflector location and rating; deuterium and antimatter storage, dilithium reserve; battery capacity; life support and gravity; damage control parties; green alert rule.
- The impulse half of the project rule ("phasers and impulse lose power when the warp reactor is in trouble") has no primary support: TMP shows phaser power cut in an imbalance while impulse stays usable (A-IMP-001); TWOK ties impulse only to restored auxiliary power (A-IMP-002). The phaser half is confirmed (A-PHAS-001). Needs the owner's decision or a book.
- Film rows were read from public fan-made transcripts (film not viewed, no timestamps); TMP, TWOK and TSFS rows show the refit NCC-1701 and say so; that the 1701-A carries the same design is a project assumption.
- G1 findings: fixed: overlays sharing the screen copy (BackBufferCopy per overlay; copy mode is viewport because rect mode rendered black on Compatibility under software GL), text-floor tests that did not pin the drawn sizes, stale scanline period after resize, weak shader and determinism tests, font cache, banner overdraw, missing refit labels in the ledger, transcript not named. Left as is: `TmpTokens.fit()` with width 0 or less returns the text uncut (same as the 1701-D kit, only at absurd widths).
- CRT shader on Compatibility: drawn correctly in a Linux software-GL run (gl_compatibility); Windows and Android Compatibility not run. Flicker not judged in motion. Headless tests cannot show the BackBufferCopy refreshing the screen texture; the screenshots do.
- Phase 3 backlog (1701-D rows D-EPS-001..003, D-CORE-004, D-IMP-009, D-IMP-010, D-COOL-003, D-DMG-001, D-IMP-004): no readable copy of the TNG Technical Manual was supplied, so they stay estimates or unverified and the 1701-D ship data is unchanged.
- No sim/core change, no change to ships/.

### Verification (run 2026-11-26 by the main session on the final tree)

Each step ran with `set -o pipefail`, its own log, and its real exit status.

| step | exit |
|---|---|
| install Godot 4.7.2, GdUnit4 v6.2.3 (pinned) | 0 / 0 |
| scripts/check_sim_purity.sh | 0 |
| scripts/selftest_checks.sh | 0 |
| scripts/check_ship_sources.py (ships/1701d.json) | 0 |
| scripts/run_tests.sh: 189 test cases (174 before the phase), 0 errors, 0 failures, 0 orphans | 0 |
| headless project start, `--quit-after 30`, 0 ERROR lines (run by the UI worker) | 0 |

Screenshots: docs/screens/1701a/ (kit gallery at 1280x720 and phone landscape 2160x1080 px at 402 dpi, 864x432 dp with a UiScale override); both viewed.

Not verified: the Android emulator smoke test (no /dev/kvm, no emulator binary); Windows and Android rendering of the CRT shader; the GitHub Actions run on the PR (see the PR for its status); everything about the 1701-A ship data, panels and scenarios, which are not built.

### Plan check

Orson sonnet/high confirmed at session start. Spawns match the agent plan table (Iris sonnet/medium, Lyra sonnet/medium, Greta sonnet/high). Mismatches: (1) Lyra and Greta ran as `general-purpose` because `implementer` and `reviewer` are not available; (2) Kit (K3), Mae (M2) and Nell (S1) were planned and not spawned, for the reasons in the log; (3) Lyra was resumed once for the fix round, beyond the plan; (4) the Phase 3 backlog was not touched (no readable copy).

## Phase 4b/5: NCC-1701-A and NCC-1701-E (2026-11-26): both tracks stopped after the source investigation

Goal: finish milestone 4 (1701-A: ship data, panels, 3 scenarios) and build milestone 5 (1701-E: ship data, late-LCARS
kit, panels, 3 scenarios), under the source rule in docs/sources.md (every Star Trek value found and confirmed canon
in an official source first).

Status: NOT built. Step 2 (source investigation) found no scenario of either ship with all its systems covered by a
readable source, so the stop rule applied to both tracks: only the two search reports and this entry are committed.
No change to ships/, sim/, ui/ or tests/.

Orson's session check at start: `get_session` reported model claude-sonnet-5-5, effort high. The working branch was at the
Phase 1 commit; it was fast-forwarded to `main` (ba99356, Phase 4 merged) before any work. Base commit for the track diffs: ba99356.

Inputs used: the manuals folder in the private config repo was empty (only placeholder files, index says nothing supplied),
so no book was readable. The prompt's input fields were unfilled placeholders, so defaults were used: scenarios as in the
plan; impulse rule held (not confirmed, not approved; the phaser half A-PHAS-001 stays usable); -E structure reuses the -D
only where an -E source says so; the 1701-D backlog left alone (rows D-EPS-001..003, D-CORE-004, D-IMP-009, D-IMP-010,
D-COOL-003, D-DMG-001, D-IMP-004 stay estimates or unverified; the 1701-D ship data is unchanged).

### Spawn log

One line per spawned worker: agent, task, model, effort, result.

| agent | task | model | effort | result |
|---|---|---|---|---|
| Iris (books) | books and official text for the held 1701-A values and the 1701-E systems: titles, editions, ISBNs, access status, value-to-source map (read-only) | sonnet | medium | 11 sources catalogued; 0 books readable (no supplied copy, lending-restricted or no preview); 2 StarTrek.com pages readable with no systems values; ISBN conflict for Mr. Scott's Guide noted |
| Iris (canon) | on-screen canon: new scenes for TMP to TUC and FC, INS, NEM, second reading per scene (read-only) | sonnet | medium | about 20 new 1701/1701-A rows and 26 FOUND plus 4 partial 1701-E rows from two transcript readings; film not viewed, no timestamps; 5 disagreements recorded |
| Orson (inline) | merged both reports into docs/decisions/1701a-source-search.md and 1701e-source-search.md; stop-rule decision | sonnet | high | both tracks stop; docs-only commit |
| Kit, Lyra, Mae, Greta, Nell (Tracks A and E) | not spawned | n/a | n/a | held by the stop rule: no ship data can be sourced |

### Notes

- Agent types: `implementer` and `reviewer` were not needed; both workers ran as `general-purpose` with the planned model and effort.
- Source gate result: no new ledger rows (R1 not run; the ledger changes only when a source has been read). The scene findings are in the two search reports under search ids (A-SRCH-n, E-SRCH-n).
- Held (needs a readable copy): 1701-A reactor and intermix layout, outputs, impulse, phaser, torpedo, shield and deflector data, fuel, batteries, life support, damage control, green alert; 1701-E warp core and its override, EPS, impulse, shields and armour behaviour, deflector, weapons, life support, damage control, computer, Main Engineering layout, alerts.
- Owner decisions still open: impulse rule (keep as a gameplay rule recorded as a design decision, drop, or source it); manual-restart procedure and numeric outputs for the -A; metaphasic effects on ship systems, armour behaviour and the -E structure choice; the disagreements listed in the two reports.
- PLAN.md was not updated (the stop rule limits this commit to the reports and this entry). Its -E line "more values will be marked estimate" is withdrawn by the source rule; milestone lines 4 and 5 and the sources note should be revised when a track builds.

### Verification (run 2026-11-26 by the main session)

Each step ran with `set -o pipefail` and its real exit status.

| step | exit |
|---|---|
| scripts/check_sim_purity.sh | 0 |
| scripts/check_ship_sources.py (ships/1701d.json) | 0 |
| scripts/selftest_checks.sh | 0 |

Not run: scripts/run_tests.sh and the Godot install (the commit changes only docs, no code or data; the 189 test cases of
Phase 4 are unchanged); the GitHub Actions run on the PR (see the PR for its status). No scenario, panel, ship file or
screenshot exists for either ship, so nothing about them is verified.

### Plan check

Orson sonnet/high confirmed at session start. The two Iris workers ran at sonnet/medium, matching the agent plan table. Mismatches: (1) the workers ran as `general-purpose` as planned for Iris; no `implementer` or `reviewer` types were used; (2) Kit, Lyra, Mae, Greta and Nell were planned for Tracks A and E and not spawned (stop rule); (3) the Android emulator and all build steps are not applicable.

## Phase 5: scope change to 1701-D only and manual audit (2026-11-28)

Goal (PLAN.md section 8, milestone 5): drop the NCC-1701-A and NCC-1701-E tracks and check every `D-*` ledger row
against the TNG Technical Manual (Sternbach and Okuda, 1991), the single source of truth. The manual wins over
dialogue and earlier ledger rows. Corrected values go into `ships/1701d.json` and `sim/systems/`.

Orson's session check at start: `get_session` reported model claude-sonnet-5-5, effort high. The working branch was
at the Phase 1 commit (33 commits behind, no unique work) and was fast-forwarded to `main` (9748b64) before any work.

### Acceptance criteria

1. No 1701-A or 1701-E file or reference is left. This progress file (old entries are history) and docs/PLAN.md
   (states the dropped scope) are excluded; the command must print no file name:
   `grep -rliE "1701-?a\b|1701-?e\b|themes/(tmp|fc)|tmp_kit|\| A-[A-Z]+-[0-9]{3}|Sovereign|Constitution|Haynes|Mr\. Scott" . --exclude-dir=.git --exclude=progress.md --exclude=PLAN.md`
2. Every `D-*` row in docs/sources.md cites the manual section and book page, or says "not in the manual" with
   the reason. Numbers taken from the manual were checked on the page image. No `A-*` row and no A/E source rule
   is left; the rules section follows PLAN.md section 1 (manual first).
3. Rows that were `estimate` or `unverified` and that the manual covers (D-EPS-001..003, D-CORE-004, D-IMP-004,
   D-IMP-009, D-IMP-010, D-COOL-003, D-DMG-001) hold the manual value, or state "not in the manual".
4. Every changed value is carried into `ships/1701d.json` and `sim/systems/` (tests first where behaviour
   changes); every ship value cites a ledger id that exists.
5. All of these exit 0, each run with `set -o pipefail`, its own log and its real exit status:
   - `scripts/install_godot.sh` and `scripts/install_gdunit4.sh`
   - `scripts/check_sim_purity.sh`
   - `python3 -I scripts/check_ship_sources.py`
   - `scripts/selftest_checks.sh`
   - `scripts/run_tests.sh` (0 errors, 0 failures, 0 orphans)
   - `scripts/export.sh` for linux, windows and android (debug)
6. Reviews: Greta (G1, `git diff main...HEAD`) and Nell (S1, ships/1701d.json and sim/systems against the updated
   ledger, manual pages spot-checked); confirmed findings fixed and step 5 re-run.
7. PR against `main` opened and CI green. README status line has no A/E mention.

### Spawn log

One line per spawned worker: agent, task, model, effort, result.

| agent | task | model | effort | result |
|---|---|---|---|---|
| Kit (K-clean) | remove every 1701-A/E file and reference (ui/themes/tmp and fc, test_tmp_kit, docs/screens/1701a, ADR 0003, two source-search reports); run the suite | sonnet | medium | all deleted, nothing from the 1701-D kit needed keeping; 174 test cases (189 minus the 15 in the removed kit test), 0 errors, 0 failures, 0 orphans; ran as `general-purpose` (no `implementer` type) |
| Iris (R1a) | manual check of chapters 1-4: D-DESIGN, D-SIF, D-IDF, D-ENG, D-DIAG, D-COMP (58 rows) | sonnet | medium | 58 match, 0 corrected; several ledger page numbers wrong (fixed); 51 new rows (D-SEP, D-COMP, D-SIF, D-IDF, D-DESIGN, D-ENG, D-DIAG); every number read on a page image |
| Iris (R1b) | manual check of chapter 5: D-WARP, D-NAC, D-FUEL, D-SAFE plus D-CORE-001/002/004/005, D-COOL-003, D-DMG-001 (55 rows) | sonnet | medium | 49 match, 6 not in the manual (core output, breach time and threshold, coolant, damage-control teams); 39 new rows (D-WARP, D-NAC, D-BUSS, D-FUEL, D-SAFE) |
| Nell (S1) | review of ADR 0006, the report, ledger rows and the code behind the claims (opened 10 page images) | opus | high | 12 findings, most CONFIRMED: missed contradiction (SIF and IDF generators run at full draw at Alert instead of hot standby, D-SIF-021, D-IDF-018), alignment loss as a cause, Yellow shield draw is 1,152 not 979, SIF 2.4 against 2.6 is no conflict, rating-versus-load verdicts, measurement table errors, unsupported ejection claim |
| Kit (K1) | per-engine reactor state: ReactorBankSystem, junction components, ship.reactors, D-REACT rows | sonnet | medium | worktree branch; the first run was lost to a container restart, but its two commits survived; I re-ran the targeted tests (42 cases) and merged |
| Kit (K2) | audit fixes: SIF/IDF hot standby at Alert, impulse max 1,380 (D-IMP-015), comms consumer, re-pinned budget | sonnet | medium | items 1 to 4 committed; final suite pending |
| Lyra-1 (L1 part 1) | A1 shields (+ MSD), A5 SIF/IDF field, A6 nacelles | sonnet | medium | 3 animations, tests/ui 294 cases green in her worktree, 6 PNGs opened |
| Lyra-2 (L1 part 2) | A7 deflector beam, A8 phaser and torpedo charge, A9 pod containment | sonnet | medium | 3 animations, tests/ui 294 cases green in her worktree, 4 PNGs opened |
| Mae (M2, round 1) | review of the first 262 screenshots: desktop half and phone half | sonnet | medium | desktop half 122 of 122 opened; phone half only 36 of 140 (media request limit); findings fixed: shot driver (core views, strips below the fold), clipped hatching, EPS shots, containment fault cue, pods lost shot |
| Mae (M2, round 2) | four batches of the re-rendered 264 images | sonnet | medium | desktop 61 of 61 and 62 of 62; phone 34 of 70 and 31 of 71 (media limit again, 76 phone images and 15 changed ones left for round 3) |
| Mae (M2, round 3) | five batches of 15 to 19 images: every phone image not yet seen and every image changed by later fixes | sonnet | medium | 91 of 91 opened; no BLOCKING finding; MEDIUM items fixed (shield digits, Borg readout, fault cue) |
| Greta (G1) | review of `git diff origin/main...HEAD` | sonnet | high | first run stopped by the usage limit (HTTP 429), resumed; 12 findings, 8 CONFIRMED and fixed (alert-mode SIF/IDF uncovered rule, vacuous eps assertion, tautology, stale ledger references, AnimView reconnect and virtual call in `_init`, FlowLine flicker), duplication of two draw helpers and dead steering input left as notes |
| Nora (N1) | review of the export preset, release script, template installer and workflow | sonnet | high | no HIGH; fixed: pinned Gradle distribution checksum, mutable snapshot repository removed, masked `--import`, non-empty keystore check, optional certificate pin, non-cancelling release group, 3-day artifact retention; left and listed: no Maven dependency verification, signing secrets visible to Gradle |
| Iris (R1c) | manual check of chapters 6, 7, 11, 12, 15, 16: D-IMP, D-EPS, D-NAVD, D-TRAC, D-PHAS, D-TORP, D-SHLD, D-MODE (69 rows) | sonnet | medium | 61 match, 3 corrected (D-IMP-009, D-TORP-002, D-MODE-009), 2 new values for estimates (D-IMP-004 = 10^8 MW, D-EPS-001), 3 not in the manual (D-EPS-002, D-EPS-003, D-IMP-010); 93 new rows proposed, 92 added (D-EPS-007 repeated D-EPS-001 and was dropped) |
| Kit (step 4) | carry the ledger changes into ships/1701d.json and sim tests (same worker resumed) | sonnet | medium | D-IMP-009 engine counts as data; emergency battery removed (not an EPS source, D-EPS-001), tests now raise the core setpoint for warp; 175 cases, 0 failures |
| Greta (G1) | review of `git diff origin/main...HEAD` | sonnet | high | 10 findings (2 medium, 6 low, 2 nit); fixed: stale ADR 0002, ship-source check scope and strictness, stale ledger prose, stale test, log count; the missing UI path to raise the core setpoint was confirmed and fixed through Nell's finding 3 (cruise preset follows the ship). Her memory read returned "not found" although the file exists (path given in the brief); she reviewed without it |
| Nell (S1) | realism review of ships/1701d.json and sim/systems against the ledger, 10 manual pages spot-checked | opus | high | 16 findings, 2 high confirmed (ratio curve contradicted p.62; inertial cap clamped speed instead of limiting acceleration), 1 high plausible (cruise preset reset to 0.3 at warp); no model failure, no re-run needed |
| Kit (step 7) | fix the confirmed review findings, groups A to I (same worker resumed) | sonnet | medium | cruise preset follows the ship (core sized for Warp 6), 10:1 to 1:1 ratio curve, inertial cap scales the slew rate, Reduced Power 1 SIF + 1 IDF generator, no fractional warp in Reduced Power, one shield generator per section, saucer fuel 32 x 113 m3, ship-file ids and counts corrected, test cleanups; 189 cases, 0 failures. Hit a usage limit (HTTP 429) once and continued after the reset on the same model |

### Notes

- Agent types: `implementer` and `reviewer` are not available in this session, so Kit, Greta and Nell ran as `general-purpose` with the planned model and effort (same mismatch as earlier phases). Kit was resumed twice (steps 4 and 7), beyond the plan; it also re-sent its first report many times after finishing (no effect on the work).
- Ledger: 38 `A-*` rows and 7 `ENG-*` rows that only served the dropped film-era kit (Exo 2 font ENG-FONT-006..008, CRT shader facts ENG-GODOT-019..022) were removed; git history keeps them. Every D-* row now carries its manual section and book page, or says "not in the manual". 182 rows were added from the audit (R1a 51, R1b 39, R1c 92 of 93 proposed).
- Value changes from the manual (all page images checked): D-IMP-009 (4 main + 2 groups of 2 saucer impulse engines, 3 reaction chambers each; was 1 + 2), D-TORP-002 (3 launchers; was 2), D-MODE-009 (at least 90 percent; was above), D-IMP-004 (10^8 MW, was unreadable), D-EPS-001 (no emergency battery source), and wrong book pages on many rows.
- Not in the manual (kept as `estimate` game tuning, never contradicting the manual): core output in MW (D-CORE-004), breach time and containment threshold (D-CORE-001, D-CORE-002, D-CORE-005), coolant type, capacity and loops outside the SIF (D-COOL-003), damage control teams and repair times (D-DMG-001), EPS trunk capacities and loss (D-EPS-002), shed order (D-EPS-003), auxiliary fusion generator count (D-IMP-010). D-IMP-004 as 10^5 "from Appendix A" cannot be confirmed: this copy has no Appendix A.
- Balance change from removing the battery (D-EPS-001): warp needs the core sized for Warp 6. Fixed by making the Cruise preset follow the ship (0.65 x max at warp, 0.3 below), after Greta found no UI path to raise the setpoint and Nell found the reset to 0.3 at warp.
- Recorded, not changed (design decisions for Paulo; entries in ships/1701d.json notes, `documented_simplifications`): automatic core ejection (manual 5.10), losing a nacelle at warp (5.3), the 32 percent shield coupling loss at Red Alert (11.8), main impulse online at warp and after ejection, fuel burn model, core rated 4000 vs Separated Flight at least 90 percent (D-MODE-009), backup reactor naming in mode_system, per-engine impulse outputs. Alert-mode SIF/IDF hot standby is not modelled (no ledger row gives a standby draw).
- The engine counts of D-IMP-009 live in the ship file only; no sim code reads them yet (Phase 6 impulse work).

### Verification (run 2026-11-28 by the main session on the final tree, 0e63596)

Each step ran with `set -o pipefail`, its own log and its real exit status.

| step | exit |
|---|---|
| scripts/install_godot.sh, scripts/install_gdunit4.sh (pinned) | 0 / 0 |
| scripts/check_sim_purity.sh | 0 |
| python3 -I scripts/check_ship_sources.py (now also checks cited ids against docs/sources.md) | 0 |
| scripts/selftest_checks.sh | 0 |
| scripts/run_tests.sh: 189 test cases, 0 errors, 0 failures, 0 orphans | 0 |
| scripts/setup_android.sh (SDK and throwaway debug keystore, outside the repo) | 0 |
| scripts/export.sh linux / windows / android (debug) | 0 / 0 / 0 |
| cleanup grep of criterion 1 | prints no file (exit 1) |

The cleanup grep was run after deleting `build/`: the exported engine binaries contain the word "Constitution" (third-party text inside the Godot runtime), which is not project content and is gitignored.

Not verified: the GitHub Actions run on the PR (see the PR); the Android emulator smoke test (no /dev/kvm here); Windows and Android runtime behaviour (exports only); the sim changes of step 7 beyond the headless test suite (no panel was changed, so no new screenshots).

### Plan check

Orson sonnet/high confirmed at session start (`get_session`: claude-sonnet-5-5, effort high). Spawns match the AGENTS.md table: Iris sonnet/medium (3), Kit sonnet/medium, Greta sonnet/high, Nell opus/high. Mismatches: (1) Kit, Greta and Nell ran as `general-purpose` because `implementer` and `reviewer` are not available; (2) Kit was resumed twice; (3) Lyra and Mae were not spawned (no UI work, no emulator in this environment); (4) no model call failed, so the re-run rule was not used.

## Phase 6: complete the 1701-D systems (2026-11-28)

Goal (PLAN.md section 8, milestone 6): the Phase 6 rows of PLAN sections 3 and 4 (nacelles, Bussard and antimatter
generation, cold start, RCS, deflector, tractor, saucer separation, computer and diagnostics, weapons power with 3
torpedo launchers, environment, fire suppression, all operating modes), their new panels, and six scenarios. The TNG
Technical Manual (Sternbach and Okuda, 1991) wins wherever it gives a value; values it does not give stay `estimate`
game tuning that never contradicts it.

Orson's session check at start: `get_session` reported model claude-sonnet-5-5, effort high. The working branch was
at `origin/main` (d859b94, 0 ahead, 0 behind), so no reset was needed.

### Decisions (Paulo, 2026-11-28; all five answered "as the manual says")

| id | decision | manual basis |
|---|---|---|
| D1 | Core ejection is automatic when the safety forcefield fails and the ejection system is powered; the manual command stays; with the ejection system unpowered nothing fires | 5.10 (D-SAFE-003, D-SAFE-004, D-SAFE-009) |
| D2 | Losing a nacelle at warp tears the ship apart: scenario loss (saucer separation first is the way out) | 5.3 (D-NAC-014) |
| D3 | Software compensation of the shield/warp coupling at warp: no extra nacelle load at Red Alert; the 32 percent loss applies only if compensation is off or fails | 11.8 (D-SHLD-020) |
| D4 | Main impulse engine drops to hot standby while the core carries the load at warp; it takes over again on core loss or ejection | 15.4, 5.9 (D-MODE-016, D-SAFE-002) |
| D5 | SIF/IDF backup generators sit at hot standby in Yellow and Red Alert; the draw is an `estimate` row (the manual gives none) | 2.5, 2.6, 15.5, 15.6 (D-IDF-018, D-MODE-003, D-MODE-008) |

### Acceptance criteria

1. Cleanup grep prints no file (delete `build/` first: the exported engine binary contains a word the grep matches):
   `grep -rliE "1701-?a\b|1701-?e\b|themes/(tmp|fc)|tmp_kit|\| A-[A-Z]+-[0-9]{3}|Sovereign|Constitution|Haynes|Mr\. Scott" . --exclude-dir=.git --exclude=progress.md --exclude=PLAN.md`
2. Source gate: every value used by ship data, systems and scenarios is a ledger row (manual section and book page, number
   read on the page image) or an `estimate` row with a reason. Needed gaps are recorded as `estimate`: Bussard collection
   rate and tank capacity, fuel use per warp factor, EPS trunk capacities and shed order, core output in MW, coolant
   outside the SIF, damage control teams and repair times, SIF/IDF hot standby draw (D5).
3. Systems (each with tests written first, headless, no UI imports): nacelles (18 coils, injector frequency and open time
   by warp factor, ejection, loss at warp = D2), antimatter storage and onboard generation, Bussard ramscoop refuel,
   cold start (3 steps, D-WARP-032), RCS, navigational deflector (3 generators, output with speed, sensor blind zone),
   tractor beam, saucer separation (18 latches, umbilicals, power graph splits in two), computer cores and failover,
   diagnostics Levels 1 to 5, phasers (EPS fed), 3 torpedo launchers, auto-destruct end state, environment (life support,
   atmosphere, gravity, reserve time), fire suppression, operating modes Cruise, Yellow, Red, External Support, Separated
   Flight, Reduced Power (D4, D5 applied).
4. Scenarios, each winnable and losable, tested headless by sim command and by panel button (tests/scenarios,
   tests/ui): antimatter pod containment loss; SIF/IDF generator cascade; saucer separation at warp; cold start from
   auxiliary power; Bussard emergency refuel; Reduced Power Mode survival.
5. New panels (nacelles; deflector, tractor and sensors; weapons power; environment; computer and diagnostics;
   engineering log) bound only to the sim interface, original artwork, touch targets at least 48 dp, readable at 1280x720
   and on a 6-inch phone; screenshots in docs/screens/1701d/ (emulator run only if /dev/kvm exists, else "not verified"
   with the reason).
6. All exit 0, each with `set -o pipefail`, its own log and its real exit status:
   `scripts/install_godot.sh`, `scripts/install_gdunit4.sh`, `scripts/check_sim_purity.sh`,
   `python3 -I scripts/check_ship_sources.py`, `scripts/selftest_checks.sh`, `scripts/run_tests.sh` (0 errors, 0 failures,
   0 orphans), `scripts/setup_android.sh` once, then `scripts/export.sh linux|windows|android` (android: source
   `~/.cache/enterprise-sim2/godot/android-env.sh` first).
7. Reviews: Greta (G1, `git diff main...HEAD`) and Nell (S1, ships/1701d.json and sim/systems against the ledger, manual
   pages spot-checked); confirmed findings fixed and criterion 6 re-run on the final tree.
8. PR against `main` opened and CI green; README has no A/E mention.

### Spawn log (Phase 6)

One line per spawn: agent, task, model, effort, result. All ran as `general-purpose` (no `implementer` or `reviewer` type here).

| agent | task | model | effort | result |
|---|---|---|---|---|
| Iris (R1) | manual check of 4 open values: D-PHAS-006, latch pairs (D-SEP-001/004), D-DEST-004/005, section 3.5 | sonnet | medium | all four read on page images; D-PHAS-006 and the latch pairing stay ambiguous in the manual; D-DEST exponents confirmed (15 and 9); 3.5 is Ops priority and load shedding, text only (book p.37-38). Her two "new" phaser rows duplicated D-PHAS-001 and D-PHAS-007 and were not added; new rows D-OPS-001 and estimate rows D-PHAS-013, D-SEP-014 and others |
| Kit (K3 part A) | interface note docs/decisions/0003-phase6-sim-interface.md | sonnet | medium | note written (131 lines), all cited ids exist; found that my new D5 rows duplicated D-SIF-020 and D-IDF-020 (renumbered to D-SIF-027 and D-IDF-022) |
| Kit (K3 part B) | ship data, six systems, six scenarios, tests first; D1 to D5 applied | sonnet | medium | all targeted runs green (systems 178, scenarios 57, sim tests 45); resumed, same worker |
| Lyra (L1) | six panels, SegBar widget, confirm and toggle helpers, UI tests | sonnet | medium | 29 new UI cases; real-runtime scenario variants left pending until Kit's scenarios existed |
| Lyra (turn 2) | real-runtime button tests for the six scenarios; cold start, Bussard, mode and compensation controls; clip checks | sonnet | medium | 74 UI cases green; 14 button-driven scenario tests; one real clip found and fixed |
| Mae (M2) | full headless suite, emulator, screenshots of all panels | sonnet | medium | suite 354 cases, 0 errors, 0 failures, 0 orphans (9 min 41 s, not 2); emulator not verified (no /dev/kvm); 30 screenshots rendered windowed under Xvfb (no earlier driver existed) |
| Greta (G1) | review of `git diff main...HEAD` | sonnet | high | 14 findings (1 high, 4 medium, rest low and nit); no model failure |
| Nell (S1) | realism review of ships/1701d.json and sim/systems against the ledger, 17 manual pages read | opus | high | 12 findings (1 high, 5 medium, 6 low) plus a list of unconfirmed values; no model failure, no re-run needed |
| Kit (fix round) | the confirmed findings of Greta and Nell (items A to P) | sonnet | medium | all fixed or documented; 207 + 66 + 45 targeted cases green; interrupted once by a usage limit (HTTP 429), the edits of that turn were lost and redone after the reset on the same model |
| Lyra (fix round) | UI findings and screenshot findings | sonnet | medium | 79 UI cases green; same usage-limit interruption and redo |
| Mae (screenshots again) | screenshots of the fixed UI | sonnet | medium | see Verification |

### Notes (Phase 6)

- Paulo's decisions D1 to D5 were answered "as the manual says" in the session (the lines in the prompt were not filled in, so I asked). Applied: D1 automatic core ejection when the safety forcefield fails and the ejection system is powered; D2 a lost nacelle at warp is fatal; D3 compensation on by default (32 percent only if off or failed); D4 main impulse to hot standby only when the core covers every demand (at the default Warp 6 preset it does not, so the engine stays active until the core setpoint is raised; documented); D5 SIF/IDF backups at 20 percent standby in Yellow and Red (D-SIF-027, D-IDF-022, estimates).
- D2 correction: my brief to Kit said saucer separation first was the way out of a nacelle loss. The manual does not say that (5.3 p66, D-NAC-014: the retune after separation is for the new ship shape; any nacelle loss at warp dissociates the ship), so the survival path was removed. A nacelle starved below half power still drops the ship out of warp instead of destroying it; Paulo may want that fatal too.
- Value changes carried: saucer impulse reactors 800 MW each (were 500, game-sized estimate, so the saucer carries its own fields in Separated Flight); SIF, IDF and shield grids are one consumer per hull (the saucer has them after separation, 2.7 p28).
- Ledger additions: D-OPS-001 (verified, 3.5) and estimate rows for the game-tuning gaps (D-BUSS-007, D-FUEL-021, D-NAC-017, D-FIRE-005, D-ENVS-012, D-COMP-014, D-DIAG-009, D-TORP-013, D-RCS-009, D-TRAC-009, D-NAVD-015, D-PHAS-013, D-SEP-014..016, D-SIF-027, D-IDF-022, D-DEST-007, D-SAFE-013). No manual value was changed.
- Not in the manual (searched): Bussard collection rate and tank (5.6), core and phaser power in MW (5.2, 11.1), fuel use per warp factor (5.4, 5.5), EPS trunk capacities and shed order (7.1, 3.5), coolant outside the SIF, damage control teams and repair times, torpedo load and reload times (11.4), tractor draw (7.5), auto-destruct countdown limits (11.9), SIF/IDF standby draw (2.5, 2.6, 15.5, 15.6), whether the two lateral phaser arrays are inside the twelve (11.1), the latch pairing (2.7). D-DEST-004/005 print torpedo equivalents that do not scale with the MJ figures; the sim uses neither.
- Documented, not modelled (entries in `documented_simplifications`): Level 3 and 4 diagnostics at alert, torpedo priming per alert, Level 5 at the start of Reduced Power, SIF-threat ejection trigger (D-SAFE-004), cold core not started by an alert, auto-destruct authority order, evacuation time compressed to 30 s game time, ShipRuntime save/load (Phase 7).
- Process: the full headless suite takes about 10 minutes (9 min 41 s in Mae's run), not 2 as in earlier notes. A usage limit (HTTP 429) interrupted Kit and Lyra once during the fix round; their unsaved edits were redone from the written brief.

### Verification (Phase 6, run 2026-11-29 by the main session on the final tree, c280e99)

Each step ran with `set -o pipefail`, its own log and its real exit status.

| step | exit |
|---|---|
| scripts/install_godot.sh, scripts/install_gdunit4.sh (pinned) | 0 / 0 |
| scripts/check_sim_purity.sh | 0 |
| python3 -I scripts/check_ship_sources.py | 0 |
| scripts/selftest_checks.sh | 0 |
| scripts/run_tests.sh: 398 test cases, 0 errors, 0 failures, 0 flaky, 0 skipped, 0 orphans | 0 |
| scripts/setup_android.sh (SDK and throwaway debug keystore, outside the repo) | 0 |
| scripts/export.sh linux / windows / android (debug) | 0 / 0 / 0 |
| cleanup grep of criterion 1 (build/ deleted first) | prints no file (exit 1) |

Screenshots: 30 PNGs (14 panels plus the station menu, at 1280x720 and at the phone size 2160x1080 px, density 2.5) in docs/screens/1701d/, rendered by the desktop build windowed under Xvfb with the Compatibility renderer, after the UI fixes (no earlier driver existed; the throwaway driver lives outside the repo). They show the top screen of each panel only: long panels (nacelles, weapons, deflector, computer, environment) have readouts below the fold that were not imaged. Touch-target size and clipping are checked by code in tests/ui (48 dp, `is_clipped`, no truncated captions at 1280x720 and 864x432 dp), not only by eye. Remaining visual notes from Mae: the tab strip scrolls and is cut at the right edge by design; the Bussard and Generator buttons render as dim "OFF" buttons that read as disabled; shield strength reads 6 percent after only 6 s of sim time in the screenshot.

Not verified: the Android emulator smoke test (no /dev/kvm here; Phases 4 and 5 were the same), Windows and Android runtime behaviour (exports only), the GitHub Actions run on the PR (see the PR), the lower parts of long panels in screenshots, and the sim at runtime save/load (Phase 7).

### Plan check (Phase 6)

Orson sonnet/high confirmed at session start (`get_session`: claude-sonnet-5-5, effort high). Spawns match the AGENTS.md table: Iris sonnet/medium, Kit sonnet/medium (resumed twice), Lyra sonnet/medium (resumed twice), Mae sonnet/medium (resumed once), Greta sonnet/high, Nell opus/high. Mismatches: (1) Kit, Lyra, Mae, Greta and Nell ran as `general-purpose` because `implementer` and `reviewer` are not available; (2) Kit, Lyra and Mae were resumed more than the plan assumed, and a usage limit (HTTP 429) interrupted the fix round once; (3) the suite takes about 10 minutes, not 2; (4) the emulator step is not verified; (5) no model call failed, so the re-run rule was not used; (6) Mae and Greta did not find their memory slugs (no memory folder for them), Nell read agent-realsim-reviewer as persona only.

## Phase 7: polish and platforms (2026-11-29)

Goal (PLAN.md section 8, milestone 7): runtime save/load, theme rebuild on resize and rotation, audio, accessibility
options, free-play mode with random faults, Android emulator smoke test, Windows check. The TNG Technical Manual
(Sternbach and Okuda, 1991) wins wherever it gives a value; audio levels and free-play fault rates are not in it and
stay `estimate` rows.

Orson's session check at start: `get_session` reported model claude-sonnet-5-5, effort high. The working branch was at
`origin/main` (6e61f7c, 0 ahead, 0 behind), so no reset was needed.

### Decisions (Paulo, 2026-11-29; the lines in the prompt were not filled in, so I asked)

| id | decision | effect |
|---|---|---|
| D6 | A nacelle starved below half power at warp drops out of warp (kept); only a lost nacelle is fatal | no change in `sim/` |
| D7 | The Cruise preset is not changed: main impulse hot standby at warp still needs the core setpoint raised | no change; ADR 0003 section 7 stands |
| D8 | Free-play random faults: coolant leak, SIF/IDF generator loss, computer core loss, fire, nacelle injector fault; never a nacelle loss or a core breach without warning | free-play fault table, see the Phase 7 ADR |

### Acceptance criteria

1. Cleanup grep prints no file (delete `build/` first):
   `grep -rliE "1701-?a\b|1701-?e\b|themes/(tmp|fc)|tmp_kit|\| A-[A-Z]+-[0-9]{3}|Sovereign|Constitution|Haynes|Mr\. Scott" . --exclude-dir=.git --exclude=progress.md --exclude=PLAN.md`
2. Source gate: every new value (audio levels, free-play fault rates and warning times, diagnostic intervals not in the
   ledger) is an `estimate` row with a reason; only values the manual states go to Iris. `python3 -I scripts/check_ship_sources.py` exits 0.
3. Save and load (tests first): `ShipRuntime.save()` and `ShipRuntime.from_save()` cover the core sim, every ship system,
   `rt.rng.state`, setpoints, the log, scenario state and counters, and survive a JSON round trip; a malformed or
   wrong-version save returns null and touches nothing. For each of the nine scenarios and for free play: save at tick N,
   load, step M, and every snapshot equals the uninterrupted run (same seed, same command log).
4. Free play: `ShipRuntime` runs a seeded free-play mode with the D8 fault families; the same seed gives the same faults;
   every fault raised has a documented player response, and a scripted player survives a long run (at least 1 simulated
   hour per seed over several seeds) with no destruction; faults that could destroy the ship are announced first.
5. Carry-over closed (tests first, entries removed from `documented_simplifications`, `save_load_phase6` removed): Level 3
   and 4 diagnostics at alert (D-MODE-002, 006, 007), torpedo priming per alert (D-MODE-019, 020), Level 5 at the start of
   Reduced Power (D-MODE-027), the cold core started by an alert, auto-destruct authority order (D-DEST-001, 002).
6. UI: panels and the theme rebuild on window resize and on phone rotation without losing state or clipping (tests/ui, 1280x720
   and 864x432 dp, both orientations); procedural touch chirps with master volume and mute; options for reduced motion,
   colour-blind-safe alerts (shape and blink, never colour only) and text size, saved in `user://`; save, load and free-play
   menus; touch targets at least 48 dp; no copied audio or artwork.
7. Screenshots in docs/screens/1701d/: long panels (nacelles, weapons, deflector, computer, environment) also scrolled to the
   bottom; Bussard and Generator buttons no longer read as disabled; the station menu has no bare "-". Windowed Godot under
   Xvfb (Compatibility renderer). Android emulator: only if /dev/kvm exists, else "not verified" with the reason. Windows: export
   check only, runtime "not verified" unless a Windows host exists.
8. All exit 0, each with `set -o pipefail`, its own log and its real exit status: `scripts/install_godot.sh`,
   `scripts/install_gdunit4.sh`, `scripts/check_sim_purity.sh`, `python3 -I scripts/check_ship_sources.py`,
   `scripts/selftest_checks.sh`, `scripts/run_tests.sh` (0 errors, 0 failures, 0 orphans; about 10 minutes), `scripts/setup_android.sh`
   once, then `scripts/export.sh linux|windows|android` (android: source `~/.cache/enterprise-sim2/godot/android-env.sh` first).
9. Reviews: Greta (G1, `git diff main...HEAD`) and Nell (S1, save and free-play code and ships/1701d.json against the ledger);
   confirmed findings fixed and criterion 8 re-run on the final tree.
10. PR against `main` opened and CI green; Phase 8 prompt written to claude-config and synced.

Workers run only targeted directories: one directory at a time (`res://tests/systems`,
`res://tests/scenarios`, `res://tests/ui`); the full suite runs once on the final tree by Mae and by the main session.

### Spawn log (Phase 7)

One line per spawn: agent, task, model, effort, result. All ran as `general-purpose` (no `implementer` or `reviewer` type here); the
models and efforts match the AGENTS.md table (Orson sonnet/high, Kit, Lyra, Mae sonnet/medium, Greta sonnet/high, Nell opus/high).

| agent | task | model | effort | result |
|---|---|---|---|---|
| Iris (R1) | not spawned | n/a | n/a | no value from the manual was needed; every new value is an `estimate` row |
| Kit (K3 part A) | interface note docs/decisions/0004-phase7-save-and-freeplay.md | sonnet | medium | note written (120 lines), measured thresholds added later |
| Kit (K3 part B) | tests first, save/load, free play (five D8 families), carry-over items, ledger rows | sonnet | medium | targeted runs green; resumed once; report said two test files were not re-run in full, Mae's full run covered them |
| Lyra (L1) | settings, audio, resize and rotation rebuild, save/load and free-play screens | sonnet | medium | tests/ui green; found that `orientation=0` blocked rotation (I changed it to 6) |
| Mae (M2) | full headless suite, 50 screenshots, emulator | sonnet | medium | 455 cases, 0 failures, 0 orphans; emulator not verified (no /dev/kvm); found text size 1.6 unusable on the phone |
| Greta (G1) | review of `git diff main...HEAD` | sonnet | high | 16 findings (2 medium, rest low), no high |
| Nell (S1) | save and free-play code and ships/1701d.json against the ledger | opus | high | 18 findings (1 high, 5 medium, rest low); manual not available to her (claude-config was out of her scope), ledger comparison only |
| Kit (fix round A to I) | confirmed findings of Greta and Nell | sonnet | medium | interrupted once by a usage limit (HTTP 429, no work lost to commits, redo from the list); all done or documented; tests/systems 256, tests/scenarios 69 green |
| Lyra (fix rounds 1 to 3) | UI findings, Mae's screenshot findings, new authority rules, load error, text 1.6 captions | sonnet | medium | interrupted once by the same limit; tests/ui 117 cases green |
| Mae (screenshots again) | re-render after the UI fixes | sonnet | medium | 60 PNGs viewed; one fail (text 1.6 captions), fixed by Lyra and re-shot |

No model call failed, so no rerun on a lighter model was needed. The ledger checker `scripts/check_ship_sources.py` does not detect duplicate ids
(three engine ids collided once, found by hand): not changed in this phase, listed for Phase 8.

### Notes (Phase 7)

- Paulo's decisions D6 to D8 were answered in the session (the prompt lines were empty, so I asked): D6 keep dropping out of warp, D7 no
  change to the Cruise preset, D8 all five families.
- Deviation from PLAN.md: `project.godot` now has `display/window/handheld/orientation=6` (SCREEN_SENSOR, ENG-GODOT-021) so phones
  rotate; PLAN.md section 6 is amended. Option "lock to landscape" (default off) applies `DisplayServer.screen_set_orientation`
  on Android only.
- Kit's free-play answer for a coolant leak is `assign_team` plus `coolant_refill`. Nell found that the isolate-first answer in the
  first ADR text overheats the core (measured: past 150 about 30 ticks after isolating); the ADR now says not to isolate the core loop.
- Free play has its own seeded generator, so a diagnostic or Borg draw cannot shift the fault sequence. Unanswered injector fault at
  Warp 5 cold: second warning +956, loss +2013; warm +673 and +1730; Warp 9.6 warm needs `set_output warp_core 5000`, else the ship
  drops out of warp.
- Saves carry a hash of the ship data; a save for changed ship data is refused with a reason (`ShipRuntime.load_error`).
- Documented, not fixed: Separated Flight alert automation (D-MODE-024), phaser Level 3 at Red, Red Alert arms no torpedo on a fresh
  ship, torpedoes re-primed after every shot, shape validation of saves is deep only for fixed-key structures.
- Source gate: new rows D-FREE-001..010, D-MODE-028, D-MODE-029, D-UI-001..009 (all `estimate`), ENG-GODOT-019..033 (engine class
  reference of 4.7.2 via `godot --doctool`; the class XML has empty descriptions in this build, so rows rely on signatures and
  constants; Android, Windows and non-Linux behaviour of `rename_absolute` and `has_feature` are marked not verified).

### Verification (Phase 7)

All run by me on HEAD at the final tree, each with `set -o pipefail`, its own log in /tmp/claude-0/final/ and its real exit status:

| step | exit | detail |
|---|---|---|
| `scripts/install_godot.sh` | 0 | |
| `scripts/install_gdunit4.sh` | 0 | |
| `scripts/check_sim_purity.sh` | 0 | sim purity: OK |
| `python3 -I scripts/check_ship_sources.py` | 0 | ship sources: OK |
| `scripts/selftest_checks.sh` | 0 | selftest: OK |
| `scripts/run_tests.sh` | 0 | 487 cases, 0 errors, 0 failures, 0 flaky, 0 skipped, 0 orphans; 28 min 10 s |
| `scripts/setup_android.sh` | 0 | |
| `scripts/export.sh linux` / `windows` / `android` | 0 / 0 / 0 | debug builds; APK 57.4 MB |
| cleanup grep of Phase 5 criterion 1 (after deleting `build/`) | no match | |

Screenshots: docs/screens/1701d/, 60 PNGs (14 panels plus the station menu at 1280x720 and at the phone size 2160x1080 px, density 2.5;
five long panels also scrolled; options, saves, a failed load, weapons toggles, text size 1.6, red alert with reduced motion), rendered
windowed under Xvfb with the Compatibility renderer; all were viewed after the last UI change.

Not verified: the Android emulator smoke test (no /dev/kvm here, as in Phases 4 to 6); Windows and Android runtime behaviour (exports only,
so haptics, `screen_set_orientation`, `user://` writes and audio on a device are untested); the GitHub Actions run on the PR (see the
PR); manual page checks by Nell (the manual was out of her reach: she compared with ledger rows only; no value in this phase is a
manual value).

Values the manual could not confirm: none were looked up; all new values are game tuning (`estimate` rows).

## Phase 8: animated engineering displays (2026-11-29)

Goal (PLAN.md section 8, milestone 8): an animated warp core cutaway and a ship-wide flow map (EPS, coolant, plasma), scene
nodes with shaders and particles driven by snapshots only. `sim/` does not change. Design:
`docs/superpowers/specs/2026-11-29-animated-engineering-displays-design.md`; plan:
`docs/superpowers/plans/2026-11-29-animated-engineering-displays.md`.

Orson's session check at start: `get_session` reported model claude-sonnet-5-5, effort high. The working branch was reset to
`origin/main` (76fdd8a, 0 ahead, 0 behind).

### Decisions (Paulo, 2026-11-29; eight questions asked in one message)

| id | decision | effect |
|---|---|---|
| Q1 | A: inline. Orson does Tasks 1 to 8 and 10; Mae (sonnet, medium) does the Task 9 screenshots; Greta (sonnet, high, G1) reviews at the end | no Lyra; Nell and Nora not used |
| Q2 | A: register both panels in the `panels` map of `ships/1701d.json` | every save made before this phase is refused once ("ship data changed"); Task 8 documents it |
| Q3 | B: `core_cutaway` right after `warp_core`, `flow_map` right after `eps` | `PANEL_ORDER` in `ui/sim_host.gd` gets both ids; Task 8 test pins the order |
| Q4 | A: every consumer by name, design space about 1120 wide and up to 960 tall; vertical scroll on desktop, fit to width with pan and zoom on phones | plan as written |
| Q5 | not answered, so DEFAULT A: tap or click selects a line or node and shows a read-only details card (id, load against rated, state, heat, one-line hint) | no jump button, no commands from the map |
| Q6 | B: compact core view in the Warp core panel with a collapse toggle; expanded on desktop and landscape, collapsed by default on a phone in portrait | Task 8 toggle and a test of the default per layout |
| Q7a | coolant lines use GREEN (`TngTokens.GREEN`), not pale blue, so they differ from the matter streams | Tasks 5, 7, 9; the coolant row of the state legend and the leak drip keep their shape cues |
| Q7b | show only readouts the sim provides; if one has no source, ask Paulo how to proceed | asked for the hub and node percentages; answered C, see below |
| Q7c | DEFAULT: flow map as in the mockup with every conduit covered | plan as written |
| Q8 | B: automatic downgrade of the core view: average frame time above 33 ms for 3 seconds drops that view to flow only (no particles) | amends design decision C5; new `PerfGuard` (Task 6) and ledger rows |

Q8 details I chose (not in the answer): the guard applies to `CoreView` (full and compact), not to the flow map (it has no particles);
it counts only frames in which the clock is moving (not held, not reduced motion, view visible); once tripped it stays tripped until the
view is rebuilt (no flapping); it never touches the shared `AnimClock` of other views.

### Acceptance criteria

1. `sim/` is unchanged: `git diff main...HEAD -- sim/` is empty and `scripts/check_sim_purity.sh` exits 0. Both views read `SimHost.snapshot`
   and `prev` only; commands still go through `SimHost.send`.
2. `FlowModel` (pure functions) has state-table tests for the seven core views, a leaking and an isolated coolant loop, an overloaded and
   a dead conduit, the plasma presentation values and an empty snapshot. `AnimClock` wraps at 2.4 s and freezes under reduced motion,
   hold and when the view is hidden.
3. `FlowLine`, `CoreView` and `FlowMap` instantiate without script errors; shaders take their phase from script, never `TIME`; emitters are
   seeded. The layout-coverage test names any conduit, node or route that is in the ship data and not the layout, or the reverse.
4. Reduced motion shows a still picture (chevrons, hatching, outlines), live: switching it on and off while a view is open freezes and
   resumes at once. Coolant lines are green, EPS peach, plasma amber, matter streams pale blue, antimatter salmon.
5. A core ejected or destroyed freezes the picture: no reaction effects and no flow on dead lines. A missing snapshot section draws an
   empty valid picture.
6. `PerfGuard` trips after 3 s of average frame time above 33 ms, only while the clock is moving, drops the core view to flow only and
   stays tripped until the view is rebuilt.
7. Panels `core_cutaway` and `flow_map` are in the `panels` map, in the station order `warp_core, core_cutaway, fuel, eps, flow_map, ...`;
   the Warp core panel embeds a compact core view with a collapse toggle (collapsed by default on a phone in portrait); the map shows a
   read-only details card on tap. No clipped or truncated label at 1280x720, 864x432 dp, 432x864 dp and text scale 1.6; 0 orphans after 20
   panel switches. Saves made before this phase are refused with the existing reason message.
8. Every new tuning value is a ledger row `D-ANIM-###` (`estimate`); `grep -o "^| D-ANIM-[0-9]*" docs/sources.md | sort | uniq -d` prints nothing.
9. Screenshots of both views at 1280x720 and 2160x1080 (density 2.5) in the states cold, running, Warp 9.6, coolant leak, injector fault,
   breach contained, reduced motion and degraded, in `docs/screens/anim/`; every PNG viewed.
10. Check commands, each with `set -o pipefail`, its own log and its real exit status, exit 0 expected: `scripts/install_godot.sh`,
    `scripts/install_gdunit4.sh`, `scripts/check_sim_purity.sh`, `python3 -I scripts/check_ship_sources.py`, `scripts/selftest_checks.sh`,
    `scripts/run_tests.sh` (full suite, 35 minutes or more, 0 errors, 0 failures, 0 orphans), `scripts/setup_android.sh`,
    `scripts/export.sh linux`, `windows`, `android` (android: source `~/.cache/enterprise-sim2/godot/android-env.sh` first),
    `scripts/shoot_anim.sh`. Task-level checks run one test file or directory at a time with `scripts/run_tests.sh res://tests/ui/<file>`.
11. Greta (G1) reviews `git diff main...HEAD`; confirmed findings fixed. PR against `main` opened (not merged), subscribed, CI green.

Not verifiable here and reported as "not verified": the Android emulator (needs /dev/kvm), phone performance, Windows and Android runtime,
Xvfb software-GL timings are a proxy only.

### Q7b answered: option C (Paulo, 2026-11-29)

The mockups show a load percentage on EPS hubs and nodes (EPS HUB A 71%). In the ship data those are `junctions`, which have no
rating, so the sim gives them `load` 0 and no percentage. Trunks and sub-trunks (`eps_trunk_a`, `eps_sub_*`) are conduits and do have
`load`. Every other core readout in the mockup has a sim source: stage, output (`cap`, setpoint), ratio, pressure_kpa, field_pct,
alignment, matter_usable (6 injectors, not 3), antimatter_usable (3), core temp (component `temp`), containment (`breach`, reactor
state). Paulo chose C: hubs and nodes show the power passing through them, summed from their outgoing conduits, in the ship's power
unit (MW), computed in the UI from the snapshot (`FlowModel.node_flow`); it has no rating, so there is no percentage and no overload
colour on hubs and nodes. The trunk and sub-trunk conduits keep their own load percentage on the line. The mockup percentages on hubs
and nodes are dropped and listed in the final report.

### Spawn log (Phase 8)

One line per spawn: agent, task, model, effort, result. All ran as `general-purpose` (no `implementer` or `reviewer` type here). Q1 A: everything
else was done inline by Orson (sonnet/high, confirmed at the start); Kit, Lyra, Nell, Nora, Iris, Pip and Ivy were not used.

| agent | task | model | effort | result |
|---|---|---|---|---|
| Mae (Task 9, pass 1) | view the 30 first screenshots, text report | sonnet | medium | stopped by a usage limit (HTTP 429) before reporting; resumed after the reset; the resumed run reported 0 tool uses, so its 17 findings were treated as unverified and the ones that mattered were checked by Orson on the images |
| Mae (Task 9, pass 2) | view all 52 screenshots, text report | sonnet | medium | opened 52 of 52 (56 tool uses); 11 findings, none blocking: MW figures not adding up in the driver data, plasma exit lit in a contained breach, still-mode chevrons read as zigzag, readout values touching the scrollbar, no warp factor readout; all fixed and re-shot |
| Greta (G1, Task 10) | review of `git diff origin/main...HEAD` | sonnet | high | 11 findings: 1 high (flow direction), 4 medium (idle plasma drawn as dead, "injector fault" is a containment fault in the sim, no leak cue in the core view, vacuous tests), rest low (ledger gaps, rotation default, stale node check, tap tolerance, dash jump, bus cleanup); all fixed or answered below; `sim/` diff empty |

Compared with the AGENTS.md table: models and efforts match (Orson sonnet/high, Mae sonnet/medium, Greta sonnet/high). Mismatches: (1) all three ran as
`general-purpose`; (2) Mae's first run died on the usage limit and was resumed, as in Phase 6 and 7; (3) the review used `git diff origin/main...HEAD`
because the local `main` ref is not updated by `git fetch origin main` (I refreshed it afterwards).

### Notes (Phase 8)

- Review answers. Greta 1 (high): the sim reports only the size of the power entering a conduit, never which way (`power_solver.gd`, conduits are
  "undirected" in `ship_loader.gd`), so `FlowModel.directions` now infers the direction from the topology, producers and consumers and the power
  balance at each junction; `conduit` and `node_flow` take it. Greta 2: a nacelle that is not at warp has plasma flow 0 but is not broken: the plasma
  lines are idle (`ok`), `dead` only without a nacelles section. Greta 3: `warp.fault_active` is a containment fault (the core takes damage over time),
  not an injector fault, so it now flickers the chamber and pulses faster; a lost injector shows from `matter_usable` and `antimatter_usable` (hollow
  tab, thinner stream, 3 matter tabs for 6 injectors). This differs from the approved states mockup, which shows an "injector fault" on one tab. Greta 4:
  the core view shows a drop (leak) or a valve (isolated) on the coolant jackets (shared `FlowIcons`); the compact strip has no coolant jackets, so no
  leak cue there (the Warp core panel has its own coolant rows). Greta 5: vacuous tests replaced (a source scan proves neither view can send a command; the
  reduced-motion check on the core view applies a running snapshot first; an orphan-node count after panel switching; the speed test pins the ledger value).
  Greta 6: ledger rows D-ANIM-017 to 021 added and stale references fixed. Greta 7 to 11: the compact core view default follows the layout unless the
  player toggled it; `layout_gaps` also names layout nodes the ship does not have; tap tolerance is at least 14 screen px; dash position is an offset
  advanced by speed times the phase moved, so a change of load never makes dashes jump; the settings bus is connected on entering the tree and
  disconnected on leaving it; PerfGuard compares with a small epsilon.
- Antimatter appears at cold-start step 3 and the matter stream at step 1, as in the approved start-up mockup; the sim already injects antimatter at step 2.
- Mockup items that do not exist in the sim and were dropped, as agreed in Q7b: percentages on hubs and nodes (they show the power through them in MW,
  Q7b C). The matter injector counts read 6 (the ship has six), the mockup's "3/3" was illustrative. Core temperature is the game temperature scale, shown
  as a bare number. The mockup's "LOOP A 96%" label is the "Coolant loop" readout of the core panel.
- Panel registration (Q2 A) changes the ship-data hash: every older save is refused once with "the ship data changed since the save"
  (`test_old_save_refused_with_reason`). Two systems tests that pinned the exact panel key list were updated; three Phase 6 and 7 UI loops that cast every
  panel to `PanelBase` now skip the two animated panels (swept in `test_ui_phase8.gd`).
- Text sizes: the map draws labels at a fixed design size inside their pills so they never clip; on a phone held upright the map is fitted to the width
  (text about 6 px) and zoom up to 5x brings it to the 12 dp floor (`test_map_text_reaches_the_floor_at_max_zoom`). `test_ui_scenarios.gd` exempts
  labels inside the map from the raw font-size check for this reason. Reduced-motion chevrons on the thinnest core streams (6 design units) are small.
- Xvfb software-GL frame time is about 5 ms at 1280x720 with or without particles (ADR 0005); the downgrade guard (Q8 B) is therefore not expected to
  trip there. The screenshot driver sets the clock phase to 0.22 and forces the degraded state itself.

### Verification (Phase 8)

All run by me on the final code (commit a8dd2c3; later commits only changed docs), each with `set -o pipefail`, its own log in /tmp/claude-0/logs/ and its real exit status:

| step | exit | detail |
|---|---|---|
| `scripts/install_godot.sh` / `install_gdunit4.sh` | 0 / 0 | Godot 4.7.2, GdUnit4 v6.2.3 |
| `scripts/check_sim_purity.sh` | 0 | sim purity: OK; `git diff origin/main...HEAD -- sim/` is empty |
| `python3 -I scripts/check_ship_sources.py` | 0 | ship sources: OK; no duplicate `D-ANIM` or `ENG-GODOT` ids (21 D-ANIM rows) |
| `scripts/selftest_checks.sh` | 0 | selftest: OK |
| `scripts/run_tests.sh` (whole suite) | 0 | 589 cases, 0 errors, 0 failures, 0 flaky, 0 skipped, 0 orphans; 38 min 23 s |
| `scripts/setup_android.sh` | 0 | |
| `scripts/export.sh linux` / `windows` / `android` | 0 / 0 / 0 | Linux 74.4 MB, Windows 103.8 MB, Android debug APK 57.5 MB |
| `scripts/shoot_anim.sh` | 0 | 55 PNGs in docs/screens/anim/ (see below) |
| CI on the PR head (1f4f2fd) | green | Static checks, GdUnit4 headless, Export Linux, Windows, Android all succeeded; the AAB stub is skipped by design |

Tests added: `test_anim_clock` 3, `test_flow_model` 15, `test_flow_line` 15, `test_perf_guard` 9, `test_core_view` 20, `test_flow_map` 25, `test_ui_phase8` 15 cases. Task 3 and 4 had no separate red run (the red step was the parse error of the missing class).

Screenshots: docs/screens/anim/, 55 PNGs: both views at 1280x720 and at the phone size 2160x1080 (density 2.5) in the states cold, running, warp96,
coolant_leak, injector_fault (lost injectors), breach_contained, reduced_motion; the core view also in degraded and containment_fault; the flow map also
scrolled to its bottom, and the core readouts scrolled on the phone. Mae viewed all 52 of the second set; Orson viewed the changed ones after each fix
(reduced motion, warp96 bottom, injector fault, coolant leak, chevrons). Windowed Godot under Xvfb with the Compatibility renderer.

Not verified: the Android emulator (no /dev/kvm here); phone performance (software-GL baseline of about 5 ms per frame at 1280x720 is a proxy only, ADR 0005;
the automatic downgrade at 33 ms over 3 s is untested on a device); Windows and Android runtime behaviour (exports only, CI builds them); GPU particles on
a phone (CPU particles chosen); the look of the two new panels on real touch hardware (pinch zoom and drag are implemented and unit tested through
signals, not through a touchscreen).

### CI test time (after the Phase 8 review)

The headless test job took about 24 minutes of its 30-minute limit and was cancelled on a slow runner (run 46325790277). Measured locally, the time is
concentrated: `tests/systems/test_free_play_long.gd` 860 s, `test_free_play.gd` 348 s, `test_free_play_fixes.gd` 198 s, all of `tests/scenarios` 351 s, the rest of
`tests/systems` about 330 s, `tests/ui` 213 s (2303 s in total). The suite now runs as three parallel shards balanced by those numbers
(`scripts/test_shards.sh`: a = the long free-play suite, b = `test_free_play.gd` plus `tests/scenarios`, c = every other test file, so a new test file lands in
c by itself). `scripts/run_tests.sh` takes several paths for it. The static-checks job runs `scripts/test_shards.sh --check`, which fails unless the shards
together contain every test file exactly once, so nothing can drop out of CI. An aggregator job keeps the old check name `GdUnit4 tests (headless)` for the
exports and for any branch rule. No test was skipped, shortened or changed; the expected wall-clock for tests is the longest shard (about 14 minutes locally,
about 9 on a CI runner) instead of the sum. The timeout is 30 minutes per shard.

## Phase 9: power audit, more animations, APK, signed release (2026-11-30)

Goal: part P (power audit: is the "underpowered" feel canon?), part A (more animated displays), part X (APK of the PR head while CI runs),
and the extras Paulo said yes to (E3 only). `sim/` stays free of UI and networking. The TNG Technical Manual wins wherever it gives a value.
Design: `docs/superpowers/specs/2026-11-30-phase9-design.md`; plan: `docs/superpowers/plans/2026-11-30-phase9.md`.

Orson's session check at start: `get_session` reported model claude-sonnet-5-5, effort high (`last_served_model` is not in the metadata of this
build, so it is not reported). The working branch was already at `origin/main` (14bc813, 0 ahead, 0 behind).

### Decisions (Paulo, 2026-11-30; asked one at a time with AskUserQuestion)

| id | question | answer | effect |
|---|---|---|---|
| D1 | which animations | shields, core heating, fusion reactors, and "more". The note that the manual and sim have no fission reactors and that "fission" was read as the fusion chambers and auxiliary fusion generators was shown; Paulo did not correct it | A1, A2, A3 |
| D2 | extras (asked as D2a and D2b, because a question holds at most four options) | all six: EPS overload sparks and conduit heat, SIF and IDF field, nacelle coils, injectors and warp field, navigational deflector beam, phaser and torpedo charge, antimatter pod containment | A4 to A9; nine animations in all |
| D3 | power audit policy | B: fix contradictions with the manual; ask before retuning any game-sized estimate | retune only after a before/after table and a "keep" default |
| D4 | LAN multi-station (E1) | no | E1 and ADR 0008 skipped; Android keeps internet=false |
| D5 | scenario editor (E2) | no | E2 skipped |
| D6 | signed Android release (E3) | yes, store (this also answers D6b) | AAB and APK, `scripts/export.sh android --release`, secrets only on main |
| Q-A3a | per-engine reactor detail | add per-engine sim state | new `ship.reactors` snapshot section; `sim/`, `ships/` and tests change (interface note first) |
| Q-A3b | how far the per-engine state goes | per-engine state, group output scales with working engines; spare modules and aux generators get a state; no new random free-play fault | engine loss lowers impulse output (power audit includes it) |
| Q-drama | particle budget | same scale as Phase 8 | at most 24 particles per full view, 10 per compact view; PerfGuard on every particle view |
| Q-MSD | shields on the Master Systems Display | yes, with ripples | the MSD is a tile list with no ship drawing, so it gets a compact shield view at the top (see Notes) |
| Q-pkg | Android package name for the store | `io.github.themantas1994.enterprisesim2` fixed in the preset | the debug APK id changes too, so an older debug APK is a different app |
| P-comms | communications consumer (audit, asked after Iris R1a) | add a 143 MW consumer | new consumer `comms_medium`; demand is a share of 143 MW by mode (estimate rows: Cruise 60%, Yellow 80%, Red and Separated Flight 100%, Reduced Power 20%), low shed priority; D-COMM-001 stays the manual value |
| P-imp | D-IMP-015 (125% over the 115% cap) | lower `max_output` of impulse_main 1,500 to 1,380 | contradiction fixed. Correction of what I told Paulo: the supply does not fall by 120 MW at the default setpoints (the setpoint is 1,200); only a manual overdrive above 1,380 is cut |
| P-yel | Yellow shortage | an online core is raised to at least 2,250 MW (45%) at Yellow | new estimate `core_frac_yellow_online`; the 20% of an off-line core (D-WARP-033) is untouched |
| P-red | Red supply | the two saucer impulse groups run at their rating at Red | D-MODE-020 read as full operating status; Yellow keeps one group at hot standby |
| P-sif | SIF in Cruise, manual 2.4 against 2.6 | follow 2.6: 2 generators per hull | `cruise_per_hull` 1 to 2: +480 MW in Cruise only (at Yellow and Red every generator already runs; my "Yellow 5 points lower" was wrong); `sif_idf_cascade` and its tests are re-tuned |
| P-sif2 | SIF in Cruise (asked again): my question was wrong, 2.6 says two active for the ship and 2.4 one per hull (two in total): no conflict | keep 1 per hull | no change; the earlier "follow 2.6" answer is withdrawn by Paulo |
| P-hs | (found by Nell's review) SIF and IDF generators at Alert should be at hot standby (D-SIF-021, D-IDF-018), the sim ran them at full draw | fixed as a contradiction (D3 = B) | Yellow demand falls 586 MW; Yellow no longer sheds; new estimate rows D-SIF-028, D-IDF-023 (standby draw 20%) |
| P-yel2, P-red2 | Yellow online-core floor and Red saucer groups at full rating, asked again with the corrected numbers | Yellow floor: drop; Red saucers: keep at standby | neither retune is applied; P-yel and P-red above are superseded |

Open for later (asked when the audit has results): whether to add a communications consumer (the manual lead, Iris R1a), and any retune of
a game-sized estimate (one question per retuned group, default keep).

### Acceptance criteria

Part P
1. `docs/decisions/0006-power-audit.md`, at most 100 lines (`wc -l`): one table row per generator, per consumer and per demand the sim recomputes each
   tick: id, sim value, manual value, unit, book page, image-checked yes/no, verdict MATCH / CONTRADICTS / SCALED / MANUAL SILENT; plus a cause analysis
   of "underpowered". Source ratings and stated loads are never compared with each other.
2. A headless measurement, `scripts/power_report.sh` (exit 0): per mode (Cruise, Yellow, Red, Reduced Power, Separated Flight) at Warp 1, 6 and 9: supply
   capacity, total demand, utilisation percent, shed consumers, headroom; and for each of the nine scenarios the worst point. The ADR says which cause it
   supports (real supply shortage, shedding in normal play, panel readouts that look low, or something else).
3. Canon rule: a value the manual gives and the sim matches is not touched. A CONTRADICTS is fixed (ledger row, `ships/1701d.json`, tests; its
   `documented_simplifications` entry removed or updated). A SCALED or MANUAL SILENT value stays an `estimate` unless Paulo approves a retune
   (D3 = B): the proposal is a before/after table (value, margin per mode, effect on each scenario), default "keep", one question per group. Any retune keeps
   D-WARP-033, backup levels, the ratio curve, the failure ladder and every scenario's win and loss path.
4. `tests/systems/test_power_budget.gd` pins supply, demand and margin per mode, so later tuning cannot change them silently.
5. Ledger rows: the "True Q" episode figure (flavour only, unverified, never a sim value), the communications figure (MANUAL VALUE, NOT MODELLED) and each fix.
   `grep -o "^| D-[A-Z]*-[0-9]*" docs/sources.md | sort | uniq -d` prints nothing.

Part A (all nine animations plus the shields view on the Master Systems Display)
6. Each animation has a pure model with unit tests for every state it maps: idle, normal, stressed, failed, lost, hidden, reduced motion, degraded.
7. Phase 8 rules hold: snapshots are the only input; phase from `AnimClock` as a uniform, no `TIME` in any shader (`grep -n "TIME" ui/anim/*.gdshader` prints
   nothing); `CPUParticles2D` with the fixed-seed recipe; budgets are `D-ANIM-###` rows (at most 24 per full view, 10 per compact view) and every particle view
   has a `PerfGuard`; reduced motion shows a still picture; every state also shows by shape; Antonio and the LCARS palette; original artwork.
8. `sim/` changes only for the per-engine reactor state and the audit fixes; the interface note says who owns each key; tests first; `scripts/check_sim_purity.sh` exits 0.
9. Screenshots of each new or changed state with `scripts/shoot_anim.sh` (desktop and phone size); Mae opens every image and states the count.

Part X
10. After the final push of the PR head and after every later push: `scripts/setup_android.sh`, then `scripts/export.sh android debug` (set -o pipefail, log, real exit
    status), file exists and is non-empty, `unzip -t` passes, `apksigner verify` or `aapt dump badging` if installed; sha, size and sha256 recorded; the APK
    copied outside the repo as `enterprise-sim2-debug-<short sha>.apk`; delivered with SendUserFile or the full path; the CI artifact `android-debug-apk` named as the
    fallback; debug-signed, not for the store; install on a device or emulator is "not verified" (no /dev/kvm).

Part E3
11. `scripts/export.sh android --release` builds a signed AAB and APK with a keystore given by environment variables, fails with a clear message when they are
    missing, never writes secrets to a log; the package name `io.github.themantas1994.enterprisesim2` is fixed in the preset; CI uses repository secrets only on
    `main` (the disabled `release-android` stub is the start); Nora reviews the export preset and the workflow. The keystore and passwords stay with Paulo.

All
12. Every new value is a ledger row (`estimate`, or an ENG-GODOT row from the vendor docs for 4.7.2). Check commands, each with `set -o pipefail`, its own log and its
    real exit status, exit 0 expected: `scripts/install_godot.sh`, `scripts/install_gdunit4.sh`, `scripts/check_sim_purity.sh`, `python3 -I scripts/check_ship_sources.py`,
    `scripts/selftest_checks.sh`, `scripts/test_shards.sh --check`, `scripts/run_tests.sh` (whole suite once on the final tree, 0 errors, 0 failures, 0 orphans),
    `scripts/setup_android.sh`, `scripts/export.sh linux|windows|android debug`, `scripts/power_report.sh`, `scripts/shoot_anim.sh`.
13. Greta (G1 on `git diff origin/main...HEAD`), Nell (S1 on ship data and the audit against the ledger) and Nora (N1 on the preset and workflow) in one batch; confirmed
    findings fixed. PR against `main` opened (not merged), subscribed, CI green.

Not verifiable here and reported as "not verified": Android emulator and APK install (no /dev/kvm), phone performance, Windows and Android runtime, real touch input.

### Spawn log (Phase 9)

All run as `general-purpose` (no `implementer` or `reviewer` type here), models and efforts set explicitly.

| agent | task | model | effort | result |
|---|---|---|---|---|
| Iris (R1a) | manual check of generators and EPS (5.2, 6.1, 6.3, 7.1, 15.3 to 15.9) plus the communications lead | sonnet | medium | 36 rows, 16 page images plus one 300 dpi crop: MATCH 14, CONTRADICTS 1 (D-IMP-015, 115% impulse cap), SCALED 2, MANUAL SILENT 17; communications: 143 MW is a total for 20 nodes |
| Iris (R1b) | manual check of consumers and recomputed demands (2.4, 2.5, 11.1 to 11.4, 11.8, 7.4, 5.4 to 5.7, 4.1, 12.x, 7.3, 7.5) | sonnet | medium | 40 rows, 30 page images: MATCH 20, CONTRADICTS 3 (two shield-draw claims I re-checked in the code, see Notes; one manual-internal SIF conflict), SCALED 4, MANUAL SILENT 13 |

### Notes (Phase 9)

- The Master Systems Display (`ui/panels/panel_msd.gd`) is a tile list and a situation monitor; PLAN.md calls it a "ship cutaway", but no cutaway exists.
  Paulo's answer (shields with ripples on the MSD) is built as a compact shield view above the tiles, the same view as on the Shields panel.
- Compared with the AGENTS.md table: models and efforts match (Orson sonnet/high, Iris, Kit, Lyra, Mae sonnet/medium, Greta, Nora sonnet/high, Nell opus/high). Mismatches: all workers ran as
  `general-purpose`; Lyra-1 and Lyra-2 built six of the nine animations in parallel in worktrees, and I did A2, A3, A4 and the base classes inline; Nell ran twice and
  Greta once was resumed after a usage limit (HTTP 429); Mae's phone batches hit the media request limit and were repeated in batches of at most 19; Kit's K1 run was interrupted by a
  container restart but its commits survived (I re-ran the tests and merged).
- Worktrees (`/home/user/wt-kit`, `wt-lyra1`, `wt-lyra2`) let workers run Godot at the same time without sharing a `.godot` cache; their branches were merged into the PR branch.
- Review corrections I made to my own earlier claims (all told to Paulo): the impulse maximum change does not reduce supply at the default setpoint; SIF at 2 per hull would only add load
  in Cruise; the SIF section 2.4 against 2.6 "conflict" was my misreading (the SIF question was asked again and withdrawn).
- Known and left: `ship.deflector.steer_deg` is a constant 0 in the sim, so the beam tilt only moves in shots; the SIF/IDF snapshot gives only lost counts, so lost generators and coils are
  drawn from the end of the row; the two draw helper classes (`AnimDraw`, `StripDraw`) and the Phase 8 core view's own constants could be unified later; the AAB build is not verified
  here (Maven Central throttled this IP: 404 with a retry-after header); `cruise_reference_mw` 1,830 (the D-MODE-014 baseline) was not re-measured after the comms consumer;
  the saucer carries the whole comms load after separation (`comms_single_hull`).
- ADR 0006 (73 lines) is the power audit; ADR 0007 (29 lines) the animation rules; ADR 0008 not written (D4: no LAN mode); E2 not built (D5: no).

### Verification (Phase 9)

Run by me on the final tree (code head 9cdf22f; later commits are documentation only), each with `set -o pipefail`, its own log and its real exit status:

| step | exit | detail |
|---|---|---|
| `scripts/install_godot.sh` / `install_gdunit4.sh` | 0 / 0 | Godot 4.7.2, GdUnit4 v6.2.3 |
| `scripts/check_sim_purity.sh` | 0 | sim purity: OK |
| `python3 -I scripts/check_ship_sources.py` | 0 | ship sources: OK; no duplicate ledger ids (`grep -o "^| D-[A-Z]*-[0-9]*" docs/sources.md \| sort \| uniq -d` prints nothing) |
| `scripts/selftest_checks.sh`, `scripts/test_shards.sh --check` | 0 / 0 | selftest OK; 76 test files in 3 shards |
| `scripts/run_tests.sh` (whole suite) | 0 | 785 cases, 0 errors, 0 failures, 0 flaky, 0 skipped, 0 orphans; 33 min 48 s |
| `scripts/setup_android.sh` | 0 | |
| `scripts/export.sh linux` / `windows` / `android debug` | 0 / 0 / 0 | Linux 74.4 MB, Windows 103.9 MB, debug APK 57.6 MB |
| `scripts/export.sh android --release` with a throwaway keystore | APK 0, AAB failed | the signed release APK verifies (one signer, v2 and v3, package io.github.themantas1994.enterprisesim2) and neither alias nor password is in the log; the AAB stage failed on Gradle's Maven downloads (Maven Central rate limit) |
| `scripts/export.sh android --release` without the variables | 2 | names the missing variables, starts no Godot run |
| `scripts/power_report.sh` | 0 | 45 mode cases and 17 scenario runs, copy in `docs/power_report.txt` |
| `scripts/shoot_anim.sh` | 0 | 266 PNGs in `docs/screens/anim/` (102 Phase 9 states at each of two sizes, plus Phase 8 states), 0 failures |
| CI on the PR head 9cdf22f | green | Static checks, three test shards, Export Linux, Windows, Android debug succeeded; the main-only release job was skipped by design |

Tests added or changed: `test_power_budget` 8, `test_reactor_bank`, `test_comms`, SIF/IDF tests (alert hot standby, the new alert-mode coverage cases), 19 UI suites for the models, views, `AnimView`, `AnimStrip`, heat and EPS models, reactor model and view (tests/ui 401 cases).
Screenshots: every one of the 266 final images was opened by Mae at least once (desktop 123, phone 143); the last render of the shield and Master Systems Display shots came after Mae's last pass and I opened two of them myself.

Not verified: the Android emulator and APK install (no /dev/kvm here); phone performance (Xvfb software-GL frame time is a proxy only); Windows and Android runtime behaviour (exports only); real touch input; the signed AAB build (see above); GPU particles on a phone.


## Bug-fix round before Phase 10 (2026-12-05)

Six bugs reported by Paulo, each investigated before any change (systematic debugging). Tests first: `tests/systems/test_bugfix_round.gd` (14 cases), `tests/ui/test_bugfix_panels.gd` (8), four more in `tests/ui/test_shield_model.gd`.

| report | root cause found | fix |
|---|---|---|
| shields cannot be switched off or on easily | no such control: shield state followed the alert mode only | `shield_set_raised {value}` command, `raised` and `targets` in `ship.shields`; a change into yellow or red alert raises them again; SHIELDS UP/DOWN toggle on the Shields panel; lowered = no generators, no draw, facings fall to zero |
| after warp the shields "collapse and do not recover" | **not reproduced in the sim**: green, yellow and red alert held full delivered power through warp 6 and the drop out of warp (the new test `test_shields_survive_a_warp_cycle_in_every_alert` pins this). The shield view called the 5.9 percent cruise level a COLLAPSE (every facing below 0.10), permanently in green | collapse now also needs the facing below half of its commanded level (`COLLAPSE_FRAC`, ledger D-ANIM-032); a lowered shield reads SHIELDS DOWN, not LOST |
| impulse engines try to push the ship at warp | `set_impulse` was accepted at warp and the thrust ran on | `set_impulse` above 0 is refused while warp is set or running; engaging warp drops the thrust to 0; the Impulse panel locks its slider and says the reactors feed the EPS grid at warp (the hot standby rule D4 is unchanged) |
| repair crews have no progress bar or countdown | the sim gave only a static ETA for the whole job; the panel showed no progress | teams and queue rows carry `left` and `total` ticks; a progress bar per team and "N s left" on the team tile and the queue row (rounded up) |
| pods and tanks always 100 percent | the burn is real: the main tank is tuned to last 3 years (D-FUEL-004) and a pod loses about 5e-6 m3 per tick, and the tiles show one decimal | gauges for antimatter, main and aux deuterium and the Bussard tank with 3 decimals, plus the time the main tank lasts |
| Bussard and generator feel like they do nothing | at a standstill the collectors scoop nothing, a full main tank accepts no transfer, and the generator only tops up the tiny burn; none of it was shown | `generator_state`, `bussard_state`, `bussard_transfer_m3h` in `ship.fuel`; the panel says why (NO SPEED, MAIN TANK FULL, NO POWER, ...) |

Found and left (for Paulo to decide): at yellow alert `set_warp` is accepted, but the core sits at its 20 percent setpoint, the nacelles are shed at tick 1 and warp drops at once with the event "nacelles below half power"; it works with core output raised. Burn is real time (3 years of deuterium), so the fuel levels move slowly: a time-compression control would make the generator and the Bussard collectors matter in play; that is a Phase 10 design question. Adding fields to system state changes the save shape: saves from before this round load as "damaged save" (`SAVE_VERSION` stays 1, as in earlier phases).

### Test speed (same day)

The whole suite took about 34 minutes in one process. Nothing a test asserts, simulates or covers was reduced; only the cost per simulated tick and the number of processes changed.

- `scripts/run_tests_parallel.sh` runs the three CI shards (`scripts/test_shards.sh a|b|c`) at once, each in its own copy of the project. It fails unless every shard ran cases, no log holds script errors, and the number of cases run equals the number of `func test_` (GdUnit4 can print "Abnormal exit" and still exit 0; the first run of this script showed it). Result on 4 cores: 811 of 811 cases, 0 failures, 652 s wall (shard a, the five hour-long free-play seeds, 10 min 45 s, is the floor).
- `PowerSolver` searches on integer node indices with the grid shape cached per `Sim`, and `Sim.snapshot` builds each component with a literal per kind: about 22 percent less time per tick (3.93 ms to 3.05 ms, quiet machine). Behaviour is unchanged, checked by a byte-identical 400-tick trace of every component (110,000 states) and 14 whole-state fingerprints (3 free-play runs of 5,000 ticks, all 9 scenarios, 2 scripted command mixes) taken before and after. Two first attempts were wrong because GDScript passes `Packed*Array` by value; the code keeps plain Arrays for the mutable pools and says why.
- Next lever, not done: shard a is one process running five independent seeds; splitting the seeds over a fourth core would bring the wall time to about the length of shard c.
- Android debug APK of the branch: `scripts/export.sh android debug` exit 0, 57.6 MB, debug-signed. Not installed anywhere (no emulator here, no /dev/kvm).

### Warp stress and overdrive (2026-12-05, Paulo's request after the deflector screenshots)

Finding: the allocation slider of the navigational deflector lowered its output share (delivered power over the running generators' rating) and so cleared the sensor blind zone (D-NAVD-010) at any warp, for free. Paulo chose "add a cost" and asked for a warp overdrive up to 9.975 that can leave the ship dead in the water.

- **Deflector protection:** `ship.deflector.protection` is the share of its demand the deflector receives (allocation and grid shortfall both count). Shown as a bar on the deflector panel.
- **Warp stress** (`ship.propulsion.warp_stress`, 0 to 1, `stress_cause`): rises while the deflector is short at warp (D-OVRD-003) and with the square of the way up the overdrive range (D-OVRD-002); cools only while nothing adds to it (D-OVRD-004). A warning event at 50 percent.
- **Overdrive** (`warp_overdrive_set {value}`): `set_warp` above 9.6 up to 9.975 is refused unless armed; safing it takes the target back to 9.6. The warp core panel has the OVERDRIVE toggle (the slider then reaches 9.975 in steps of 0.025), a stress bar and a cause line.
- **Consequences** (D-OVRD-005, D-OVRD-006): above 60 percent a nacelle coil can fail at random; at 100 percent the field fails: warp drops, each nacelle loses 40 to 60 integrity (never destroyed, because losing one at warp is fatal, D-NAC-014) and 3 coils, and `set_warp` is refused until both nacelles are back above 60 percent integrity, so the damage-control crews have to repair them.
- **Power is the real gate:** the grid already gives the nacelles only about 58 percent of what they want at 9.6 with the default priorities (collapse at 50 percent). Holding overdrive needs the nacelles ranked above the shields and the deflector (`set_priority`), which then starves the deflector and adds its own stress; the test `test_overdrive_builds_stress_and_a_full_deflector_does_not` documents this.
- Tuning: 11 new values in `ships/1701d.json` (`propulsion.*`), all estimates, ledger rows D-OVRD-001 to D-OVRD-006. Tests: `tests/systems/test_warp_stress.gd` (7 cases), 3 added cases in `tests/ui/test_bugfix_panels.gd`.
- Not decided: whether arming overdrive should rank the nacelles automatically; whether the sensors-blind effect of high output should also be tied to stress; saves from before this change load as "damaged save" (new fields), as with the shield change.

### Overdrive rework after the supplied overview (2026-12-05)

Paulo supplied "Enterprise D Warp Core Overdrive: Expected Behaviour, Limits and Failure Modes" (3 pages, a secondary summary of TNG Technical Manual 5.9 and 5.10 and the Farpoint scene; its page numbers were not checked against the page images) and asked for all five changes of the gap list.

| item | change | ledger |
|---|---|---|
| computer throttleback and shutdown | stress 80 percent: the computer throttles the target to the sustainable 9.2 (`warp_throttleback`) and refuses faster speeds; 95 percent: emergency shutdown (`warp_emergency_shutdown`), warp isolated for a 30 s purge, nothing damaged | D-OVRD-007 |
| command override | `warp_override_set {value}` (only while warp is set; ends with the warp): no throttleback, no shutdown, stress gain x1.5; the warp core panel has an OVERRIDE toggle | D-OVRD-008 |
| distinct failure modes | random part faults from 60 percent stress (`warp_fault`: coil, injector, plasma conduit, alignment slip); at 100 percent a field failure with one of injector timing (3 injectors), plasma conduit (`ld_warp_nacelle_*`), coil instability (both nacelles and 3 coils each) or field control (dilithium frame and both constrictors, which also caps the alignment); `last_failure {mode, parts, tick, core}`; warp is refused until every part of the chain is above 60 percent | D-OVRD-005, 006 |
| containment risk | the override heats the core in overdrive (3 per tick at full stress); a failure under override can also hit the core (35 percent: 15 to 25 integrity, +40 heat); a core at 170 or more, or failing, isolates warp whatever the override says (`containment_guard`), and a failing core raises `core_eject_advised` (ejection stays manual or the existing auto-eject) | D-OVRD-010 |
| speed knee | the overdrive stress gain triples linearly from 9.8 (Farpoint) to 9.975 | D-OVRD-009 |

Tests: `tests/systems/test_warp_stress.gd` (17 cases: each step, the override, every failure mode and its repair, the knee, the guard, the core hit) and 5 in `tests/ui/test_bugfix_panels.gd`. Not done: the animated deflector and core views do not show the new states; the computer does not yet pick a gentler speed than 9.2 for a deflector-caused stress.


## Phase 10: engineering sandbox (2026-12-06)

Paulo's brief: make Free Play the main experience: choose the start, run the equipment, change the conditions, watch the systems respond. Design: ADR 0009.

### Built
- Sim: `start_free_play(seed, config, fault_mode)` with `cruise`, `cold_aux`, `warp_ready` and `seeded`, `quiet`, `manual`; player commands `sandbox_fault` (cut EPS conduit,
  coolant leak, injector fault, through the existing free-play mechanics) and `sandbox_fault_mode`. `ships/1701d.json` is unchanged, so `ship_sig` and every older save still match;
  `FreePlaySystem.load_state` defaults the two new variables for saves that lack them.
- Host and shell: `SimHost` clock (pause, `step_paused`, 1x/2x/4x with the fixed 0.1 s step, a per-frame wall budget, `effective_speed`), `TrendStore`, selection and `station_requested`;
  `SandboxBar`, `SandboxScreen` (tab "Sandbox", station-menu button), confirmation on reset and on starting over a running run.
- Selection: `FlowModel.relations`, halos on the flow map (feeds, loads, idle routes), `SelectionDock` (flow map panel with commands, station inspectors without), `TrendGraph`.
- Nacelles: grid power per nacelle and the warp limit (purge, throttleback, falling stress) in `NacelleModel`, the view and the panel.

### Notes
- Station panels (MSD, EPS and the rest) get the dock text and trends, not map halos: only the flow map draws the grid.

### Verification (Phase 10)
| step | result |
|---|---|
| `check_sim_purity.sh`, `check_ship_sources.py`, `selftest_checks.sh`, `test_shards.sh --check` | all OK (83 test files) |
| `scripts/run_tests_parallel.sh` (3 shards) | exit 0, 889 of 889 cases, 0 failures; 843 s |
| `scripts/export.sh linux`, headless start for 120 frames | export exit 0; no errors printed |
| Not done | hand play-through of the UI by screenshot, phone device or emulator, Windows/Android builds |
