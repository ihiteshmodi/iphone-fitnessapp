Feature: WHOOP SQLite substrate (whoop.sqlite), atomic pre-ACK commit, and OpenStrap export import/export
  As the owner storing multi-month 1 Hz biometrics and RR intervals alongside my Fitness database
  I want an isolated whoop.sqlite database matching OpenStrap's exact schema with atomic pre-ACK commits and 1-tap import/export
  So that my 547k+ row OpenStrap history loads cleanly and my weekly fitness.sqlite backup stays ~1 MB

  Scenario: Atomic commitSyncBatch replaces 1 Hz rows, deletes and re-inserts replaced RR beats without orphans, archives undecodable/dropped frames, and updates cursors
    Given an empty WhoopDatabase
    When a batch commits 1 Hz second 1795113155 with 3 RR beats, then a re-delivered batch replaces second 1795113155 with 2 RR beats and archives a v26 frame
    Then decoded_onehz holds 1 row for 1795113155, decoded_rr holds strictly the 2 new beats (zero stale beat_index = 2 orphan), raw_archive_frames deduplicates by SHA-1 hash, and sync_cursor advances counter_hw, rec_ts_hw, and strap_trim

  Scenario: Failed commit rolls back completely so TrimAckPolicy refuses flash trim
    When a batch fails mid-transaction
    Then zero partial rows or cursor updates persist

  Scenario: Importing the real openstrap_export database preserves all 547,574 decoded_onehz rows, 328,371 decoded_rr rows, cursors, and battery/backlog telemetry
    Given openstrap_export_1795700891234.db
    When WhoopDatabaseFileService validates and opens/imports it
    Then summary telemetry reports the exact row counts, latest battery, and latest sync cursor, and exporting writes a clean dated whoop-YYYY-MM-DD.sqlite.gz backup

  Scenario: Sync provenance separates live app-synced rows from imported/merged OpenStrap history without overwriting newer BLE syncs
    Given a live WhoopStore that synced 2 live 1 Hz seconds (rec_ts 1795750966..1795750967) directly over BLE
    When an older OpenStrap database containing historical second 1795100000 and overlapping second 1795750966 (with an older value) is merged via mergeDatabase
    Then live second 1795750966 keeps the newer BLE-synced row, historical second 1795100000 is added cleanly, importedBaselineRows records 1 added historical row, appSyncedOneHzRows remains 2, lastAppSyncAtSec reflects the BLE sync timestamp, and strap_trim preserves the live strap cursor

  Scenario: Slim bundled WHOOP copy drops raw packet archives and legacy duplicate tables while preserving all metrics, 1 Hz, RR, and day results
    Given a full WHOOP SQLite database containing decoded_onehz, decoded_rr, metric_series, day_result, raw_archive_frames, and legacy samples
    When WhoopDatabaseFileService creates a slimmed bundled copy
    Then raw_archive_frames is emptied and legacy samples is dropped while 100% of decoded_onehz, decoded_rr, metric_series, day_result, and sync_cursor rows remain intact

  Scenario: Merging a bundled or external WHOOP database copies metric_series and day_result without overwriting live rows
    Given a live WhoopStore with a newer readiness row on 2026-11-29 and an external WHOOP database with historical metric_series and day_result rows for 2026-11-26
    When mergeDatabase runs
    Then 2026-11-26 metric_series and day_result rows are imported into liveStore while 2026-11-29 keeps its live readiness value

  Scenario: Automatic wake derivation stages nocturnal sleep (ignoring daytime off-wrist stillness) and scores HRV, RHR, and Readiness for unscored days
    Given 14 prior baseline nights of HRV and RHR in metric_series plus unscored 1 Hz and RR overnight data from 23:00 on 2026-11-28 to 05:15 on 2026-11-29 (plus off-wrist daytime stillness at 12:45 on 2026-11-28)
    When runAutomaticWakeDerivation runs
    Then 2026-11-29 populates tst_min (~5–6.5h, excluding daytime off-wrist stillness), rmssd, rhr, readiness, and day_result.window_json with real Unix onset_ms and offset_ms

  Scenario: Diagnostics stay fast as the 1 Hz table grows
    Given a database with millions of 1 Hz rows
    When the More tab shows the newest rows and counts
    Then no query sorts or scans a whole table to find the newest rows

  Scenario: A 60,000-row historical sync is stored in batches of 500 and never held in memory as one piece
    Given a Gen5 burst of 60,000 historical records between HISTORY_START and HISTORY_END
    When the records arrive one after another
    Then the pending batch never holds more than 500 records, every full batch is committed as it fills, and after HISTORY_END all 60,000 rows are stored with the strap trim cursor advanced once

  Scenario: An error in batch 3 keeps batches 1 and 2 stored and the strap is not told to trim
    Given a Gen5 burst whose third batch of 500 cannot be written
    When HISTORY_END arrives
    Then 1,000 rows from batches 1 and 2 stay stored, the rec_ts cursor sits at the last stored batch, the strap_trim cursor does not move, and a negative 0x17 ACK is sent
    When the same burst is sent again
    Then every row is stored exactly once (no duplicates) and the strap trim cursor advances

  Scenario: Full WHOOP backup is a lossless .sqlite.gz that imports back with every row equal
    Given a WHOOP database with 1 Hz rows, RR beats, raw debug frames, scores and cursors
    When I export "Full backup (.sqlite.gz)"
    Then the file is named whoop-2026-12-19.sqlite.gz and shows "Preparing a safe copy", then "Compressing NN%" (rising, reaching 100%), then "Checking the file"
    And only then does the share sheet open
    When I import that file
    Then every table has the same rows as before, and the old WHOOP database is first saved in Backups

  Scenario: Slim WHOOP backup leaves out the raw debug frames
    When I export "Slim (.sqlite.gz, no raw debug frames)"
    Then the file is named whoop-2026-12-19-slim.sqlite.gz, raw_archive_frames, samples and events are empty, and every other table has the same rows
    And importing it works and the 1 Hz rows, RR beats, scores and cursors are all there

  Scenario: A backup that fails its self-check is never shared
    Given the finished .gz does not unpack to the same database (damaged, or a different row count in any table)
    Then I see an error saying the backup failed its check, no share sheet opens and every temporary file is removed

  Scenario: The old plain WHOOP export button is gone
    When I open More → WHOOP Telemetry Database or the WHOOP Band screen
    Then I see the two export buttons (Full, Slim) and no plain ".sqlite" export

  Scenario: Importing recognises a gzip file by its first bytes, not its name
    Given a .gz backup renamed "backup.db" and a plain database renamed "backup.sqlite.gz"
    When I import each
    Then both import correctly

  Scenario: A damaged, cut-off, empty or non-database file is refused and the live WHOOP database is not touched
    Given a corrupted .gz, a truncated .gz, an empty file, a text file, and a .gz that holds a text file
    When I import each
    Then each is refused with a message, the live whoop.sqlite is byte-for-byte unchanged, no backup is made and no staging file is left behind

  Scenario: A real-size WHOOP database round-trips with flat memory
    Given a temporary copy of the owner's real 782 MB WHOOP database
    When I export Full, import it into a fresh folder and compare every table
    Then every table's row count matches, progress never goes backwards and reaches 100%, and memory use grows by well under the file size
