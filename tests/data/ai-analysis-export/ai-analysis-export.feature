Feature: Combined AI-analysis export
  As Hitesh handing my data to an AI agent
  I want one JSON file with my diet, what I actually ate, my supplements, weight and bloodwork for a date range
  So the agent can read everything in one go

  Scenario: The file opens with a guide to its own sections
    When I export
    Then the first block lists every section and what it holds, and says nothing about how to analyse it

  Scenario: Date range
    When I pick Current plan only, Last 3 / 6 / 12 months, All time or Custom dates
    Then the file covers exactly that span, and says which span in its guide

  Scenario: Diet versions and what changed
    Given plan version 1 (oats 60 g, whey 30 g) and version 2 from 1 Oct (oats 80 g, banana 100 g)
    Then both versions are listed with their items, and the change list says whey was removed, banana added and oats went from 60 to 80

  Scenario: Actual food eaten against the plan
    Then each day shows planned against eaten calories and macros, the items eaten and not eaten, and the extras

  Scenario: Supplements including stopped ones
    Given whey was stopped on 1 Oct because of bloating
    Then it is listed as stopped with the date and the reason

  Scenario: Body weight
    Then every weigh-in in the range is listed

  Scenario: Blood draws and the marker picker
    When I pick All, Only out-of-optimal or Hand-picked markers
    Then each draw in range lists its context (fasting, alcohol, biotin, illness, ...) and only the picked markers, each with its vault status and the lab's range
    And computed ratios are included, and the active patterns and discordances are listed

  # T15: tick what goes into the file

  Scenario: Every box is ticked on first use, except the workout heart-rate curve
    When I open the export for the first time
    Then Diet plans, Daily intake, Supplements, Body weight & measurements, Bloodwork and Workouts are ticked
    And Workout HR curve is not ticked

  Scenario: Only Bloodwork ticked
    Given only Bloodwork is ticked and the range is Last 3 months
    When I export
    Then meta.included is ["bloodwork"]
    And the file has lab_draws and lab_patterns but no diet, intake, supplement, body or workout keys
    And the guide describes only those sections

  Scenario: Body weight & measurements
    Given a weigh-in of 79.9 kg on 10 Oct and a waist of 33.5 in on 12 Oct (an older one of 34 in in June is outside the range)
    When Body weight & measurements is ticked
    Then body_weight lists the weigh-in and body_measurements lists the waist with its site, unit and value, inside the range only

  Scenario: Workouts, one summary per session
    Given a Strength session on 5 Oct, 60 minutes, average 110 and peak 150 bpm, with 5 / 30 / 20 / 4 / 1 / 0 minutes in zones 0 to 5
    And bench press 60 kg x 8 and 62.5 kg x 6 logged in it, and a 30-minute run on 8 Oct
    When Workouts is ticked
    Then each session has its date, type, minutes, average and peak heart rate, minutes per zone, and its exercises as [weight, reps] sets
    And sessions outside the date range are left out
    And sets logged on a day with no recorded session still appear as one Strength session for that day
    And a 3-month range with about 65 sessions stays under 300 KB at summary level

  Scenario: Workout HR curve per session
    Given the Workouts box is ticked and Workout HR curve is ticked
    When I export
    Then each session also has a heart-rate curve with one point per minute (never one per second)
    And with the curve box off the sessions have no curve

  Scenario: The curve needs the sessions
    When Workout HR curve is ticked while Workouts is not
    Then Workouts is ticked with it, because the curve belongs to each session

  Scenario: Last choices are remembered
    Given I ticked only Supplements and Bloodwork and exported
    When I open the export again
    Then only Supplements and Bloodwork are ticked
    And nothing about this is a database schema change; it is one settings key

  Scenario: Nothing ticked
    When every box is unticked
    Then the Export button is disabled and a short hint says to tick at least one thing
    And if the service is called with nothing ticked it refuses with "Tick at least one thing to export."

  # Round 6 (D3, D4): each marker's latest value, and never a bare empty list

  Scenario: No blood draw in the range gives every marker's newest result, grouped by draw date
    Given a draw on 28 Nov 2026 with markers A and B and a draw on 4 Dec 2026 with marker C
    And the range is 15 Dec to 20 Dec 2026
    When I export
    Then lab_draws holds A and B under "as_of_date": "2026-11-28" and C under "as_of_date": "2026-12-04"
    And every group carries "outside_export_window": true
    And lab_patterns carries "as_of_date": "2026-12-04" and "outside_export_window": true

  Scenario: A marker in two older draws gives only its newer value
    Given marker A is 10 on 28 Nov 2026 and 12 on 4 Dec 2026, and the range is 15 Dec to 20 Dec 2026
    Then A appears once, with 12, under "as_of_date": "2026-12-04"

  Scenario: A draw inside the range is the only one listed, with no tags
    Given draws on 28 Nov, 4 Dec and 17 Dec 2026 and the range is 15 Dec to 20 Dec 2026
    Then lab_draws holds only the 17 Dec draw and neither it, lab_patterns nor lab_discordances has the tags

  Scenario: The marker choice applies to the newest results
    Given the newest results are glucose 85 (optimal) and LDL-C 130 (high), in draws before the range
    When I export with "Only out-of-optimal"
    Then lab_draws lists LDL-C only

  Scenario: A chosen marker with nothing to list is said in words
    When the marker choice leaves no result to list
    Then lab_draws is a note in words with the dates it looked at, never an empty list

  Scenario: Discordances are their own section
    Given LDL-C 90 and ApoB 110 are the newest results
    Then lab_discordances lists the ApoB and LDL-C disagreement and lab_patterns has no discordances key

  Scenario: Named patterns are listed; with none the section says so
    Given the newest glucose is 120 and the vault names "High glucose" above 99
    Then lab_patterns lists "High glucose"
    And when no pattern or discordance holds, each section says so in words with the date of the newest data used

  Scenario: Only draws after the end date leave a note
    Given the only draw is dated 1 Apr and the range is 1 Mar to 31 Mar
    Then lab_draws, lab_patterns and lab_discordances are each {"note": "Nothing recorded on or before 2026-03-31"}, with no tags

  Scenario: No body measurement in the range gives each site's latest reading before the end, tagged
    Given a waist of 33.8 in on 1 Jun and a chest of 40 in on 10 Apr, and the range is Last 3 months
    Then body_measurements lists the waist with "as_of_date": "2026-06-01" and the chest with "as_of_date": "2026-04-10", both with "outside_export_window": true
    And a reading inside the range means only the readings inside the range are listed, with no tags
    And with no reading on or before the end date body_measurements is {"note": "Nothing recorded on or before YYYY-MM-DD"}

  Scenario: The guide explains the tags, the note and the sections
    Then the guide says in plain words what as_of_date, outside_export_window and note mean
    And it describes lab_discordances as a section of its own
