Feature: Zone 2 and Zone 4–5 detail sheets
  As the lifter I want to look back at any week of Zone 2 and Zone 4–5 time,
  so that I can see whether the weekly target was met and where the minutes came from.

  # Layer 1 — week / date-range switcher and cumulative line

  Scenario: The sheet opens on today's window
    Given the weekly window is Mon–Sun and today is Wednesday 2026-12-16
    When I open the Zone 2 sheet
    Then the range is 2026-12-14 → 2026-12-20

  Scenario: Prev Week and Next Week step by the window length
    Given the sheet shows 2026-12-14 → 2026-12-20
    When I tap Prev Week twice
    Then the range is 2026-11-30 → 2026-12-06
    And Next Week is allowed again until the range holds today

  Scenario: Rolling N days steps by N days
    Given the weekly window is Rolling 10 Days and today is 2026-12-20
    Then the range is 2026-12-11 → 2026-12-20
    And Prev Week shows 2026-12-01 → 2026-12-10

  Scenario: Next Week is not offered for the window that holds today
    Given the range holds today
    Then Next Week is disabled

  Scenario: Custom range
    When I pick Custom with 2026-12-01 → 2026-12-10
    Then the Zone 2 target line is 214 min (150 × 10 ÷ 7, rounded)
    And the Zone 4–5 target line is 71 min

  Scenario: A 7-day range uses the weekly targets as they are
    Given the range is 2026-12-14 → 2026-12-20
    Then the Zone 2 target line is 150 min and the Zone 4–5 target line is 50 min

  Scenario: Cumulative line with a target met
    Given Zone 4–5 sessions of 79 min on 12-15, 41 min on 12-17 and 32 min on 12-19 in 2026-12-14 → 2026-12-20
    Then the line points (day, running total) are 12-14 0, 12-15 79, 12-17 120, 12-19 152, 12-20 152
    And the header reads "152 of 150 min · 12-14 → 12-20"
    And the "✓ Target Met" badge shows

  Scenario: Below the target shows no badge
    Given 100 Zone 2 minutes in a 7-day range
    Then the header reads "100 of 150 min · …" and no badge shows

  Scenario: A range with no minutes
    Given no Zone 4–5 minutes in the range
    Then the frame, the 0 line, the dashed target line and the Prev / Next / Custom bar still show
    And the message "No Zone 4–5 minutes logged in this range" shows
    And no badge shows

  Scenario: A Custom range ending before it starts is refused
    When the end date is picked before the start date
    Then the end date becomes the start date

  Scenario: A load error keeps the switcher
    When the minutes cannot be read
    Then the error card shows the reason
    And the Prev / Next / Custom bar still shows

  # Layer 2 — proportional source bar and legend

  Scenario: Shares of the total by category
    Given 79 min Strength, 41 min Outside workouts and 32 min Post-Meal Walk
    Then the legend reads "Strength 52% (79m) · Outside workouts 27% (41m) · Post-Meal Walk 21% (32m)"
    And the shares add up to 100

  Scenario: Shares always add up to 100
    Given three categories of 1 min each
    Then the shares are 34, 33 and 33 (largest remainder, ties by category order)

  Scenario: Cardio / HIIT gets its own colour
    Given a Cycling session in the range
    Then it is counted under Cardio / HIIT with the violet colour

  Scenario: No bar for an empty range
    Given 0 minutes in the range
    Then no stacked bar and no legend show

  # Layer 3 — upgraded session cards

  Scenario: Fill bar is scaled to the longest session
    Given sessions of 79, 41 and 32 min in the range
    Then the 79 min card fill is 100% and the 32 min card fill is about 41%

  Scenario: Card colour follows the category
    Given a Strength row and an Outside workouts row
    Then each card's left border uses the same colour as its slice in the stacked bar

  Scenario: Heart-rate micro-track
    Given Zone 2 spans 120–139 bpm and a row has Avg 131 and Peak 138
    Then the dot sits at 58% and the tick at 95% of the track
    And the range label reads "120–139 bpm"

  Scenario: A value outside the zone stays on the track
    Given Zone 2 spans 120–139 bpm and a row has Avg 110 and Peak 150
    Then the dot sits at 0% and the tick at 100%

  Scenario: A row without Avg and Peak has no micro-track
    Given time outside workouts with no Avg or Peak heart rate
    Then the micro-track is hidden and the rest of the row still shows

  # Round 6 / T8: tick which activities count, and Summarize by Category

  Scenario: Every type is ticked to start
    Given a slot sheet opened for the first time
    Then Strength, Outside workouts, Post-Meal Walk and Detected cardio are ticked
    And "Cardio / HIIT" is offered only when other cardio exists

  Scenario: A confirmed detected activity counts as Detected cardio
    Given an activity confirmed from detection as Cycling or Sports
    Then its minutes are under Detected cardio, a detected Post-Meal Walk stays Post-Meal Walk and detected Strength stays Strength

  Scenario: Only ticked activities count toward the target
    Given Strength 120, Outside workouts 45, Post-Meal Walk 40 and Detected cardio 20 minutes and a target of 180
    Then the total is 225 and the target is met
    When Post-Meal Walk is unticked the total is 185 and the target is still met
    When Outside workouts is unticked too the total is 140, the target is not met and the card reads "140/180m · 2 types off"
    And the line chart, source bar and session list leave the unticked types out

  Scenario: Ticks are remembered per slot
    Given Post-Meal Walk is unticked on the first slot
    Then the second slot still has it ticked
    And saving Profile & Defaults keeps the ticks

  Scenario: The cards, Progress and live line follow the ticks in every mode
    Given a week with Strength and Post-Meal Walk Zone 2 minutes and Post-Meal Walk unticked for the first slot
    Then the Workout card and the Progress line count only Strength in every mode
    And the 5% weekly progression check and total cardio still count everything

  Scenario: Live workout minutes follow the tick of their type
    Given a live Strength workout and Strength unticked on the first slot
    Then the live-workout line and lock screen do not add this session's minutes

  Scenario: Summarize by Category
    Given 6 Outside workouts entries of 96 minutes in total, average 121 and peak 134
    When Summarize by Category is on (it is off each time the sheet opens)
    Then one card reads "Outside workouts (6 entries) · 96 min · Avg 121 · Peak 134"
    And a ticked type with no minutes adds no card
    And rows without heart rate show "—" and are left out of the average

  Scenario: Everything unticked
    Given every type is unticked
    Then the total is 0 and the message reads "No ticked activity has minutes in this range"
