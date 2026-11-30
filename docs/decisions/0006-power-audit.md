# ADR 0006: Power audit ("the ship feels underpowered")

Status: written 2026-11-30, rewritten after review (Phase 9, part P). Inputs: TNG Technical Manual pages read on the page image by Iris R1a (16 images plus one 300 dpi crop),
Iris R1b (30), Nell (10); `scripts/power_report.sh` (output copy: `docs/power_report.txt`); the sim code; ledger `docs/sources.md`. Unit: MW.
Rule: where the manual gives a value and the sim agrees, nothing changes and the feel is never tuned by altering it (D3 = B). Source ratings (graviton sources) are ratings, not
loads, and are never compared with a stated load. Verdicts: MATCH, CONTRADICTS, SCALED (manual value exists at a size the grid cannot hold), MANUAL SILENT. "img" = checked on the image.

## Generators (all `estimate` rows: the supply is game-sized, the loads are canon-sized)

| id | sim | manual | page | img | verdict |
|---|---|---|---|---|---|
| warp_core (D-CORE-004) | 4,000 rated, 5,000 max | no absolute MW; about 10^6 times fusion (D-WARP-025); 20/75/at least 90 percent of an off-line core at Yellow/Red/Separated (MATCH) | 5.2 p57; 15.5-15.8 p167-169 | yes | SCALED (D-FLAV-001, unverified episode figure 12.75 x 10^12 MW, is about 3 x 10^9 times the game core; flavour only) |
| impulse_main chambers (D-IMP-003/004/009) | 1,200 rated for 4 engines x 3 chambers | 10^8 to 10^11 per chamber | 6.1 p77 | yes | SCALED |
| impulse_main cap (D-IMP-015) | max 1,500 over rated 1,200 = 125 percent | no engine above 115 percent | 6.3 p79 | yes | CONTRADICTS, FIXED: max 1,380 (Paulo); no change at the 1,200 setpoint |
| impulse_saucer_1, _2 | 800 each, 2 engines each | same chambers | 6.1 p77 | yes | SCALED |
| aux_fusion_1, _2 (D-IMP-010) | 150 rated, 200 max | count and output not given | 7.1 p83 | yes | MANUAL SILENT |
| spare chamber modules (D-IMP-014) | state only, supply 0 (D-REACT-003) | 4 modules, backup power | 6.1 p76-77 | yes | MANUAL SILENT |
| EPS conduits, taps (D-EPS-002, D-WARP-017..019) | 3,000 to 4,500 | none; taps are fractions | 7.1; 5.2 p62 | yes | MANUAL SILENT |
| Cruise reference 1,830 (D-MODE-014) | estimate | only "below 26 percent of Cruise load" | 15.3 p166 | yes | MANUAL SILENT |

## Consumers and recomputed demands

| id | sim | manual | page | img | verdict |
|---|---|---|---|---|---|
| sif_grid, sif_grid_battle (Cruise) | 240 per hull (1 generator) | at least 1 per hull (2.4); two active at all times for the ship (2.6): the same total, no conflict | 2.4 p23; 2.6 p25 | yes | MATCH for counts and rating arithmetic (20 x 12); the MW is a rating, load MANUAL SILENT |
| idf_grid, idf_grid_battle (Cruise) | 12 per hull (2 x 6) | at least 2 per hull (12 x 0.5) | 2.5 p24 | yes | MATCH for counts and rating; load MANUAL SILENT; reason text fixed |
| SIF and IDF at Alert | all generators at full draw (SIF 1,392) | all operational units go to hot standby | 2.4 p23; 2.5 p24 | yes | CONTRADICTS, FIXED: 1 and 2 per hull active, the rest at 20 percent (D-SIF-028, D-IDF-023); Yellow demand falls 586 |
| shield_grid + _battle, Cruise | 384 + 768 = 1,152 | 1,152 nominal Cruise | 11.8 p138 | yes | MATCH |
| shields at Yellow, Red | Yellow 979 + 173 standby = 1,152; Red 7 x 384 x level: 2,285 at 0.85, 2,688 at 1.0 | at least 85 percent of rated; 2,688 with 7 generators | 11.8 p138 | yes | MATCH (the first review's CONTRADICTS was wrong: 85 percent is a floor; the test pins 2,688) |
| nav_deflector | 27 at impulse; curve to 80 percent of 768 at Warp 8; 2 generators above 8 | 27 MW to 0.25c; 80 percent to Warp 8 | 7.4 p87-88 | yes | MATCH (the 80 percent has no MW base: a reading) |
| nav deflector surges | not modelled | 52 MW; 675,000 MW | 7.4 p88 | yes | SCALED |
| phaser_array | 51 (10 x 5.1) | 5.1 per segment; 200 segments per large array (1,020 derived); no firing rule | 11.1 p123-125 | yes | SCALED |
| torpedo launchers, RCS, tractor, Bussard | 10 / 20 / source 16 / estimates | no MW, except tractor source 16 (MATCH) | 11.3, 7.3, 7.5, 5.6 | yes | MANUAL SILENT |
| life_support 40, computer cores 15, warp_core_aux 10, containment 15, antimatter generator 20 | estimates | no power figures | 12.x, 4.1, 5.4-5.7 | yes | MANUAL SILENT |
| warp_nacelle 5 to 1,200; impulse_drive 10 to 400 | estimates | pages not read | n/a | no | MANUAL SILENT |
| comms_medium (D-COMM-001, D-COMM-003) | 143 x share (Cruise 0.6, Yellow 0.8, Red 1.0, Reduced 0.2) | 143 MW total maximum of 20 nodes | 8.3 p96 | yes | MATCH (maximum), modelled on Paulo's answer; the shares are estimates |

Counts (rebuildable from the tables): 20 rows = MATCH 6, CONTRADICTS 2 (both fixed), SCALED 5, MANUAL SILENT 7.

## Measurement (`scripts/power_report.sh`; capacity = solver capacity of the producers present, demand = wanted power; stores and a main impulse at hot standby are not counted)

| case | capacity | demand | headroom | shed in steady state |
|---|---|---|---|---|
| Cruise Warp 1 / 6, preset core | 3,185 / 4,060 | 2,033 / 2,977 | 36 / 27 percent | none |
| Cruise Warp 6, core 4,000 (rated) | 3,520 | 2,977 | 15 percent | none |
| Cruise Warp 9, core 4,000 / 5,000 | 4,480 / 5,300 | 5,160 / 5,160 | 0.4 / 2.6 percent | comms, phaser, a nacelle / none; the preset core cannot hold it |
| Yellow Warp 1, preset core (before the fixes: 2,670 against 2,770, six shed) | 2,670 | 2,428 | 9 percent | none; Yellow declared at Warp 6: 17 percent |
| Red Warp 1 / 6, preset core | 4,875 / 4,500 | 3,615 / 4,559 | 26 / 0.4 percent | none / comms |
| Red Warp 6, core 4,000 / 5,000 | 4,720 / (core lost at t1348) | 4,559 | 3.4 percent / none | none; at 5,000 the core goes offline and the ship falls to 1,200 |
| Red Warp 9, core 4,000 | 4,480 | 6,742 | 0.4 percent | comms, nav deflector, a nacelle |
| Reduced Power | 1,100 | 796 | 28 percent | none; no warp (core shut) |
| Separated Flight Warp 6 / 9, preset | 7,160 / 6,890 | 4,559 / 6,742 | 36 / 5.5 percent | none / nav deflector |

Scenarios, worst point: each starts short on purpose (reduced_power_survival 1,200 against 1,904; cold_start_aux 400 against 1,904; the leak, breach and cascade runs lose generators);
winning runs end with 0.3 to 18 percent headroom at their worst point. The scripted cold_start_aux play in the script does not reproduce the test's win; only its start (supply 400) counts.

## Cause analysis

1. Not a supply shortage in Cruise: Warp 6 has 15 to 27 percent headroom with nothing shed.
2. Shedding in normal play was the main cause, and the largest part was a sim contradiction, not an estimate: at Alert every SIF and IDF generator ran at full draw (SIF 1,392 against 480
   in Cruise), 912 of Yellow's 952 MW rise over Cruise. Found by Nell's review, fixed: Yellow now has 9 percent headroom at the default core and enters warp.
3. What remains is tightness by design: the generators were sized "to fit the cruise load with margin" (D-CORE-004), so Red at Warp 6 and above, and Separated Flight at Warp 9, run at 0 to 6 percent
   headroom and shed the nav deflector or a nacelle; the sustainable core is its rated 4,000 (5,000 drops the core within about 1,300 ticks at Red Warp 6).
4. Alignment: every warp factor costs 0.05 core alignment (estimate, propulsion_system.gd), and the core delivers 0.6 + 0.4 x alignment of its setpoint: 98, 88, 82 percent at Warp 1, 6, 9
   (3,920 / 3,520 / 3,280 at 4,000) until the player re-aligns. This, not the rating, decides several Warp 9 cases.
5. Scale: generators are SCALED, loads canon-sized; a canon-sized supply would remove every shortage and every scenario. Not proposed.
6. Readouts: producer bars show power over the rated value (the core near 1,500 reads 38 percent) and the EPS panel shows delivered power, never capacity, headroom or what is shed; a full ship does
   not look full. This amplifies the feel; it is not a sim fault.

## Decisions (Paulo)

Applied: impulse_main max 1,380 (D-IMP-015); the communications consumer (143 MW, duty shares); the SIF/IDF hot-standby fix (a contradiction, D3 = B). Asked and not applied: SIF 2 per hull
(withdrawn, there is no conflict), the Yellow online-core floor (dropped, no longer needed), Red saucer groups at full rating (kept at standby). Older saves are refused once (ship-data hash).
