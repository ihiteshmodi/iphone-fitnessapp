Feature: Centralized AppDefaultsStore, Meal Timestamps (ate_at), Check-In Cutoffs, and Full Domain Editability

  As the iPhone owner customizing rules and fixing past logs without deleting and re-creating entries
  I want editable meal timestamps, caffeine/alcohol check-ins, centralized AppDefaultsStore settings, and in-place editing for genotypes, custom genes, marker optimal overrides, and saved lab names
  So every user-controlled entry and threshold can be corrected or tuned in place.

  Scenario: Retroactive meal confirmation uses configurable default meal time and supports editing ate_at for Last-Meal-to-Sleep gap
    Given AppDefaultsStore sets default meal time for "Dinner" to "20:00" and "Brunch" to "12:30"
    When I confirm yesterday's unlogged "Dinner" (containing 65g carbs) and edit its ate_at time to "21:30"
    And sleep onset that night is 23:45 (gap 2.25h < 3.0h)
    Then LastMealToSleepEvaluator flags a "< 3 h before bed" warning with 2.25h gap and 65g last-meal carbs
    When I update yesterday's "Dinner" ate_at in place to "19:15" (gap 4.5h)
    Then LastMealToSleepEvaluator reports Optimal (4–6h window) with 65g carbs

  Scenario: Genetics, custom genes, marker optimal overrides, and saved lab names are editable in place
    Given MTHFR is logged as "C677T TT" on 2026-10-01
    When I update MTHFR in place with custom genotype text "C677T TT + A1298C WT", date 2026-09-15, lab "MapMyGenome", and note "Clinical panel"
    And I add a custom gene "COMT" ("Val158Met Met/Met"), then update its note in place
    And I set a personal optimal override on "ferritin" (80..130 ng/mL) and rename saved lab "Helthians" to "Healthians Labs"
    Then all edits persist in place without deleting or losing surrounding records

  Scenario: AppDefaultsStore persists meal defaults, cutoffs, 1-Mile Max HR, manual HR zones, HIIT presets, stepTicksPerStep, and 7-day silent alarms
    When I save custom settings in AppDefaultsStore and schedule a weekday alarm with +12s strap clock drift
    Then reloading AppDefaultsStore returns every updated setting and builds a 0x42 alarm frame compensated into the strap's RTC frame

  Scenario: Profile & Defaults sets 70%, 90% warm-up sets as the single source of truth for Workout and applies an alarm to all 7 days
    Given a fresh or legacy AppDefaultsStore
    Then warmupPercents defaults to 70%, 90% and drives ExerciseDetailService warm-up weights directly
    And calling applyAlarmToAllDays configures Monday through Sunday in one atomic update

  Scenario: Pre-Workout has its own default meal time
    Given Defaults & Rules lists Breakfast, Brunch, Lunch, Snack, Pre-Workout and Dinner
    When I set Pre-Workout to 16:45 and log a pre-workout meal without a time
    Then the meal is timed 16:45, and Snack keeps its own default

  Scenario: Profiles & Defaults lists one default-time row per meal in the Active Diet and the Saved Plans
    Given the Active Diet has Morning, Pre Workout, During workout, Brunch and Dinner, and a Saved Plan adds a meal called "Doremon"
    When I open Profiles & Defaults
    Then it shows exactly those six meals, each with its default time, and a meal named in two plans shows once
    And I can set a default time for "During workout" and for "Doremon" (06:15)

  Scenario: Meal names match ignoring capitals, spaces and hyphens
    Given the saved default is "Pre-Workout 07:00" and the plan meal is "Pre Workout"
    Then the default for "Pre Workout" is 07:00 (not the guessed 17:00), and "pre workout" and "PRE-WORKOUT" find the same value
    When two plan meals normalise to the same name
    Then they share one default and only one value is stored

  Scenario: A wrong default time is refused and nothing is saved
    Given the default for Brunch is 12:30
    When I save 25:99 for Brunch
    Then I see "Time for Brunch must be HH:MM (00:00–23:59)" and Brunch is still 12:30

  Scenario: The Zone 2 range in Profiles & Defaults is the range the Workout tab counts with
    Given a tested max heart rate of 210 and a resting heart rate of 55 on file for 20 days
    When I open Profiles & Defaults
    Then Zone 2 reads 148–163 bpm (55 + 60% to 70% of the 155 between resting and max), the same as the Workout card
    And with no resting heart rate on file it reads 126–146 bpm (60% to 70% of 210), as the Workout card would

  Scenario: The zone-change switches explain what they do
    When I open Profiles & Defaults
    Then "Wake Screen / Banner on HR Zone Change" says that off means no zone-change notification at all, and "Vibrate on HR Zone Change" says it vibrates the phone on its own

  Scenario: A saved default time can be removed, and a meal name that comes back uses the saved time until it is removed
    Given I saved 06:15 for "Doremon" and no plan has a meal called "Doremon" any more
    When I add a new meal "Doremon" to the plan
    Then its default time is 06:15, the time saved before
    And its row in Profiles & Defaults has a "Remove saved time" button
    When I tap it
    Then "Doremon" has no saved time and its default is the usual fallback

  Scenario: Saved times for meals that are not in the Active Diet or the Saved Plans are listed so they can be removed
    Given I saved 06:15 for "Doremon", which is only in an earlier plan, and 07:00 for "Pre-Workout", which is in the Active Diet
    When I open Profiles & Defaults
    Then "Doremon 06:15" is listed under "Saved times for meals not in any current plan" with a remove button
    And the built-in meal names (Breakfast, Brunch, Lunch, Snack, Pre-Workout, Post-Workout, Dinner) are never listed there
    And removing it leaves every other saved time unchanged

  Scenario: Removing the saved time of a built-in meal name brings back its built-in time
    Given I saved 06:00 for Brunch
    When I remove the saved time of Brunch
    Then the default of Brunch is the built-in 12:30

  Scenario: Five switches choose which tabs show the live heart-rate banner
    When I open Profiles & Defaults on a fresh app
    Then "Live heart-rate banner" lists Workout (on), Body (off), Diet (off), Progress (off) and Show on More (off)
    When I switch Body on and save
    Then after closing and reopening the app Workout and Body are on, Diet, Progress and More are off
    And a missing saved choice (for example after restoring an older backup) counts as the starting choice, not as off
    And removing a choice is saved too: switching Workout and Body off and saving leaves all five off

  Scenario: The banner shows on More only when its switch is on and a workout is running
    Given a workout is running
    When I switch Show on More on and save
    Then the More tab shows the banner
    When I switch Show on More off and save
    Then the More tab shows none, and the other tabs keep their own choices
    And with no workout running no tab shows the banner, whatever the switches say

  Scenario: A banner switch changed here is what the banner reads on the next tab change
    Given a workout is running and Diet and Body are on
    When I switch Diet off and save
    Then the stored choice app_default.hr_banner.diet is 0 and the next tab change shows no banner on Diet
    And Body, still on, shows it
