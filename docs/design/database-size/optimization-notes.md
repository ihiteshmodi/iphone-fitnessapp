# WHOOP database size: what could be pruned later

**Status: notes only. Nothing here is built, and nothing is to be deleted or rolled up until the owner asks for a
database-optimization round.** Measured read-only on the owner's real file (`whoop-2026-12-19.sqlite`, kept in the
git-ignored `localdata/` folder; no personal data is copied here, only sizes and row counts).

## Measured (2026-12-19)

- File: 782 MB, 30 days (2026-11-19 to 2026-12-19), about 180 MB per week. The fitness database is 1.3 MB (ignore it).
- `day_result`: 73 days, 45 of them `finalized = 1`.

| Table (with its indexes) | Rows | Size | Share |
|---|---|---|---|
| `decoded_onehz` (3 indexes) | 2.40 M (about 86,400 per day, one per second) | 301 MB + 113 MB = 414 MB | 53% |
| `raw_archive_frames` (3 indexes) | 640 k, all reason `undecodable_rec` (v22: 619 k, v26: 21 k); `frame` BLOB only, `hex` always NULL | 155 MB + 46 MB = 200 MB | 26% |
| `decoded_rr` (3 indexes) | 1.31 M (one per beat) | 60 MB + 59 MB = 120 MB | 15% |
| everything else | small | about 9 MB | 1% |

Compression results on the same file (temporary copies, deleted afterwards):

| Variant | Before gzip | After gzip |
|---|---|---|
| Full, lossless | 782 MB | 279 MB (2.8x) |
| Slim (what `WhoopStore.createSlimBundledCopy` does for the `.ipa`: empties `raw_archive_frames`, `samples`, `events`) | 572 MB | 177 MB (4.4x) |

## Candidates, and why none is safe to apply blind

| Candidate | Saves (of 782 MB) | Charts that read it | Verdict |
|---|---|---|---|
| Delete or age out `raw_archive_frames` | about 200 MB | none | Safest big win. But every row is data the app could not decode (record versions 22 and 26), kept for a future decoder. Pruning loses the chance to decode it later. Slim export already leaves it out of exports without deleting. |
| Roll `decoded_onehz` of old finalized days up to 1-minute rows | up to about 400 MB | Heart Rate, Waking and Post-Meal HR/Temp, Steps and Zones, Stress Curve, 24-Metric intraday | Not safe yet. Charts need per-second HR, steps and temperature. Each chart must first be proven to read the aggregate. |
| Roll `decoded_rr` beat rows of old finalized days up to per-minute / 5-minute HRV | up to about 100 MB | Stress Curve (and HRV) | Only if Stress Curve is redefined to read the aggregate. |
| Drop possibly redundant indexes `idx_decoded_onehz_ts_ms` (35 MB) and `idx_decoded_rr_ts_ms` (20 MB) next to the primary key | about 55 MB | speed of every chart | Check query plans first. Do not drop blind. |
| `WITHOUT ROWID` for `decoded_onehz` (removes the separate primary-key index, about 37 MB) | about 37 MB | all | Needs a migration; low priority. |
| WAL checkpoint (TRUNCATE) after each sync | 0 in this file (clean VACUUM copy); can be large on the phone | none | Safe and small; worth adding. |

## Where the charts read (for the future design)

- Heart Rate explorer: `src/modules/whoop/presenter/HeartRateExplorer.swift` (`decoded_onehz`)
- Waking and Post-Meal HR/Temp: `src/modules/whoop/breathing/WhoopWakingPostMealEngine.swift` (`decoded_onehz`)
- Steps and Zones: `src/modules/whoop/longevity/WhoopStepsEngine.swift` (`decoded_onehz`)
- Stress Curve: `src/modules/whoop/breathing/WhoopBreathingAndCircadianEngine.swift` (`decoded_rr`, `decoded_onehz`)
- 24-Metric Trends: `app/Screens/Body/WhoopBreatheAndExplorerViews.swift` (`metric_series`, intraday `decoded_onehz`)
- Schema: `src/modules/whoop/substrate/WhoopSubstrateSchema.swift`; WAL is enabled at its end.

## Before any future pruning round

1. Re-measure on a fresh copy (`sqlite3 -readonly ... "SELECT name, SUM(pgsize) FROM dbstat GROUP BY name"`).
2. Write the retention rule as a `.feature` (what is kept per day-age, per table) and get the owner's approval.
3. Prove each chart gives the same picture from the aggregate (golden test per chart) before any raw rows are removed.
4. Only prune days with `finalized = 1`; never touch today or unfinalized days.
5. Schema/behaviour change means a version bump, a migration, and a test that the owner's real database migrates.
