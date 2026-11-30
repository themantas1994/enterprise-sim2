# ADR 0006: Power audit ("the ship feels underpowered")

Status: written 2026-11-30 (Phase 9, part P). Inputs: TNG Technical Manual pages checked on the page image by Iris R1a (36 rows, 16 images plus one
300 dpi crop) and R1b (40 rows, 30 images), `scripts/power_report.sh` (measurement, seed 1 and 11), the sim code, ledger `docs/sources.md`. Unit: MW.
Rule: where the manual gives a value and the sim agrees, nothing changes; the feel is never tuned by altering such a value (D3 = B). Source ratings
(graviton sources: SIF 5 x 240, IDF 6 x 6, shields 12 x 384, nav deflector 3 x 768) are ratings, not loads, and are never compared with a stated load.
Verdicts: MATCH, CONTRADICTS, SCALED (manual value exists at a size the grid cannot hold), MANUAL SILENT. "img" = checked on the page image.

## Generators (all `estimate` rows; the supply is game-sized, the loads are canon-sized)

| id | sim | manual | page | img | verdict |
|---|---|---|---|---|---|
| warp_core (D-CORE-004) | 4,000 rated, 5,000 max | no absolute MW; about 10^6 times fusion (D-WARP-025); Yellow 20%, Red 75%, Separated at least 90% of an off-line core (MATCH) | 5.2 p57; 15.5-15.8 p167-169 | yes | SCALED (D-FLAV-001, unverified episode figure 12.75 x 10^12 MW, is about 3 x 10^9 times the game core; flavour only) |
| impulse_main (D-IMP-003/004/009) | 1,200 rated, 1,500 max for 4 engines x 3 chambers | 10^8 to 10^11 per chamber | 6.1 p77 | yes | SCALED |
| impulse_main cap (D-IMP-015) | max/rated = 125% | no engine above 115% (101-115% only on t=p/3) | 6.3 p79 | yes | CONTRADICTS (ratio; "rated" is a game value) |
| impulse_saucer_1, _2 | 800 each (2 engines each) | same chambers as above | 6.1 p77 | yes | SCALED |
| aux_fusion_1, _2 (D-IMP-010) | 150 rated, 200 max | count and output not given | 7.1 p83 | yes | MANUAL SILENT |
| spare chamber modules (D-IMP-014) | not modelled (saucer groups stand in) | 4 modules, backup power | 6.1 p76-77 | yes | MANUAL SILENT for MW; count MATCH, state added in K1 |
| EPS conduits, taps (D-EPS-002, D-WARP-017..019) | 3,000 to 4,500 | none; taps are fractions (0.1, 0.01) | 7.1; 5.2 p62 | yes | MANUAL SILENT |
| Cruise reference 1,830 (D-MODE-014) | estimate | only "below 26% of Cruise load" (MATCH) | 15.3 p166 | yes | MANUAL SILENT |

## Consumers and recomputed demands

| id | sim | manual | page | img | verdict |
|---|---|---|---|---|---|
| sif_grid, sif_grid_battle | 240 per hull (1 generator x 240) | at least 1 generator per hull (20 x 12 = 240) | 2.4 p23 | yes | MATCH; 2.6 p25 says 2 active, the manual disagrees with itself (question to Paulo) |
| idf_grid, idf_grid_battle | 12 per hull (2 x 6) | at least 2 per hull (12 x 0.5 = 6) | 2.5 p24 | yes | MATCH; reason text "4 generators" was wrong, fixed |
| shield_grid + _battle, Cruise | 384 + 768 = 1,152 | 1,152 nominal Cruise | 11.8 p138 | yes | MATCH |
| shields at Red, Yellow (D-SHLD-013..015) | Red 7 x 384 x level; level 0.85 gives 2,285, level 1.0 gives 2,688; Yellow 3 x 384 x 0.85 = 979 plus standby | at least 85% of rated; 2,688 with 7 generators | 11.8 p138 | yes | MATCH (R1b called it CONTRADICTS; I checked the code: 85% is the manual's floor and `shield_set_level` reaches 1.0). Yellow 979 is below Cruise 1,152: not a manual contradiction, a modelling oddity |
| nav_deflector | 27 at impulse; curve to 80% of 768 at Warp 8; 2 generators above 8, 3 above 9.2 | 27 MW to 0.25c; 80% to Warp 8 | 7.4 p87-88 | yes | MATCH |
| nav deflector surges | not modelled | 52 MW; 675,000 MW | 7.4 p88 | yes | SCALED |
| phaser_array | 51 (10 x 5.1) | 5.1 per segment; 200 segments per large array (1,020 derived); no firing rule | 11.1 p123-125 | yes | SCALED (segment MATCH) |
| torpedo launchers, RCS quads, tractor emitters, Bussard collectors | 10 / 20 / source 16 / estimates | torpedo, RCS, Bussard: no MW; tractor source 16 MW MATCH | 11.3-11.4, 7.3, 7.5, 5.6 | yes | MANUAL SILENT (tractor source MATCH) |
| life_support 40, computer cores 15 each, warp_core_aux 10, antimatter_containment 15, antimatter_generator 20 | estimates | no power figures | 12.x, 4.1, 5.4-5.7 | yes | MANUAL SILENT |
| warp_nacelle 5 idle to 1,200; impulse_drive 10 to 400 | estimates | not read (outside the pages) | n/a | no | MANUAL SILENT |
| communications (no consumer) (D-COMM-001) | not modelled | 143 MW total for 20 medium-power nodes | 8.3 p96 | yes | MANUAL VALUE, NOT MODELLED |

Counts: MATCH 11 rows, CONTRADICTS 1 (D-IMP-015) after rechecking R1b's two shield claims, SCALED 6, MANUAL SILENT 10. The SIF and IDF generator counts and all rating
arithmetic (20 x 12, 12 x 0.5, 12 x 32, 6 x 128, 7 x 384) MATCH.

## Measurement (scripts/power_report.sh; capacity = solver capacity of the producers present, demand = wanted power)

| mode, speed, core setpoint | capacity | demand | headroom | shed in steady state |
|---|---|---|---|---|
| Cruise, Warp 1 / 6, preset (about 1,500) | 3,185 / 4,060 | 1,947 / 2,892 | 39% / 29% | none |
| Cruise, Warp 6, core 4,000 (rated) | 3,520 | 2,892 | 18% | none |
| Cruise, Warp 9 | preset cannot reach it; core 4,000: 4,480; core 5,000: 5,300 | 5,074 | 0.4% / 4.3% | core 4,000: phaser, one nacelle |
| Yellow, preset | 2,670 | 2,770 | 0.3% | 6: nav deflector, impulse drive, phaser, both nacelles, Battle shields; no warp |
| Yellow, core 4,000 | 3,920 to 4,720 | 2,770 | 19% to 26% | none |
| Red, Warp 1, preset | 4,875 | 4,057 | 17% | none |
| Red, Warp 6, preset / core 4,000 | 4,500 / 4,720 | 5,002 | 0.4% | nav deflector (and one nacelle at preset) |
| Red, Warp 6, core 5,000 | overload: core ejected by itself after about 1,400 ticks | | | |
| Red, Warp 9 | core 5,000: 5,300 | 7,184 | 0.4% | nav deflector, one nacelle |
| Reduced Power | 1,100 (impulse only) | 767 | 30% | none; no warp (core shut) |
| Separated Flight, Warp 1 / 6 / 9 | 6,410 / 7,160 / 6,890 | 4,057 / 5,002 / 6,764 | 37% / 30% / 1.8% | Warp 9: nav deflector |

Scenarios, worst point: every scenario starts short on purpose (reduced_power_survival 1,200 against 1,818, cold_start_aux 400 against 1,818, coolant_leak and
core_breach to a lost or shut core); the won runs end with 0.3 to 18% headroom. Full tables: `docs/power_report.txt` (a copy of the output of `scripts/power_report.sh`).

## Cause analysis

1. Not a supply shortage in Cruise: at Warp 6 the ship has 18 to 29% headroom with nothing shed.
2. Shedding in normal play, the main cause. Yellow Alert at the default core setpoint (the alert only raises an off-line core to 20%, D-WARP-033, and the online
   core keeps its Cruise setpoint of about 1,500) has 0.3% headroom and sheds six consumers, including the nacelles and the impulse drive, so the ship cannot
   enter warp. Red at Warp 6 and Warp 9 and Separated Flight at Warp 9 run at 0.4 to 2% headroom and shed the nav deflector or a nacelle. The sustainable core is its
   rated 4,000; 5,000 overheats and is ejected. This is an estimate problem: the generators were sized "to fit the cruise load with margin" (D-CORE-004), the
   canon loads of Alert and high warp (2,688 for shields, 2 nav generators above Warp 8) then leave almost none.
3. Scale: generators are SCALED, loads canon-sized. Making the supply canon-sized (10^8 MW per chamber) would remove every shortage and every scenario; the audit
   does not propose it.
4. Readouts: producer bars show `load` = power over the rated value (the core at about 1,500 reads 38% of 4,000) and the EPS panel's Supply shows delivered power,
   never capacity, headroom or shed consumers; a full ship therefore does not look full. This amplifies the feel, it is not a sim fault.
5. Other: the Yellow shield draw (979) below Cruise (1,152) is a modelling oddity; the D-IMP-015 ratio (125%) is a CONTRADICTS.

## Changes made and proposed

- Done, no value change: reason texts of `sif_grid`, `idf_grid`, `shield_grid` (they said 2 x 240, 4 x 6 and 3 x 384); ledger rows D-COMM-001, D-COMM-002, D-FLAV-001.
- Proposed, asked of Paulo one group at a time, default keep: (a) D-IMP-015 ratio: raise `rated` of impulse_main to 1,305 (no supply change) or lower `max_output`
  to 1,380 (supply minus 120); (b) the Yellow and Cruise core setpoint (Yellow headroom); (c) SIF 1 or 2 generators per hull in Cruise; (d) a communications
  consumer of 143 MW; (e) Yellow shield draw at least the Cruise 1,152. Nothing is retuned before the answers.
