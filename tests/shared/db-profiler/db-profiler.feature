Feature: See which database calls are slow
  As the owner
  I want an optional list of recent database reads and writes with who asked, how many rows and how long
  So that I can spot a slow screen straight away

  Scenario: A read is listed with its caller, rows and time
    Given the profiler is on
    When a screen reads 3 rows
    Then the list shows the SQL, the file and function that asked, 3 rows and the milliseconds it took

  Scenario: A write is listed with the rows it changed
    Given the profiler is on
    When a screen inserts one row
    Then the list shows it as a write that changed 1 row

  Scenario: A failed call is listed as failed
    When a call fails
    Then it is listed, marked failed

  Scenario: Off means nothing is recorded
    Given the profiler is off
    When a screen reads
    Then the list stays empty

  Scenario: Only the newest calls are kept
    Given the profiler keeps 5 calls
    When 8 calls are made
    Then the last 5 are listed, newest first

  Scenario: Calls in flight are listed as active
    When a long read is running
    Then it shows as active until it finishes
