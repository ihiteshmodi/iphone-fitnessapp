Feature: What I ate on a day
  As the lifter I want each day added up from my plan and from the extras I had, and compared with my protein and fat rules.

  Background:
    Given a plan from 2026-10-01 with Oats 50 g (200 calories, protein 7, carbs 30, fat 4), Shake 1 unit (800 calories, protein 60, carbs 90, fat 12) and a Supplement 1 capsule (0 calories)

  Scenario: Nothing counts until it is ticked
    When I look at 2026-10-05
    Then the day has 0 calories, protein 0, carbs 0, fat 0
    And the plan would be 1000 calories, with 0 of 3 items ticked
    And no item is eaten

  Scenario: Ticking an item counts it for that day only
    When I tick Shake on 2026-10-05
    Then 2026-10-05 has 800 calories and 1 of 3 items ticked
    And 2026-10-06 still has 0
    And unticking it takes 2026-10-05 back to 0

  Scenario: A whole meal is ticked or unticked in one go
    Given Oats is in Morning and Shake and the Supplement are in Brunch
    When I tick the meal Brunch on 2026-10-05
    Then Shake and the Supplement are ticked, Oats is not, and the day has 800 calories
    And Brunch reads as all ticked, Morning as none ticked
    And ticking only the Shake in Brunch makes Brunch read as some ticked
    And unticking the meal Brunch clears both items

  Scenario: Ticking a meal leaves out items that are off their cycle
    Given the Supplement is 1 week on and 1 week off from Monday 2026-10-05
    When I tick the meal Brunch on 2026-10-12, the off week
    Then only the Shake is ticked, and Brunch reads as all ticked

  Scenario: An item that is off its cycle is left out without a tick
    Given the Supplement is 1 week on and 1 week off from Monday 2026-10-05
    When I look at 2026-10-12
    Then the Supplement is off and is back on 2026-10-19
    And it adds nothing to the calories or the cost

  Scenario: Extras are added on top of what is ticked
    Given "Tea biscuits" is a 250 g pack of 35 pieces, 480 calories per 100 g, and the whole plan is ticked on 2026-10-05
    When I add 4 pieces on 2026-10-05
    Then the day has 1137.1 calories
    And the extras are listed with their amount and nutrition

  Scenario: An extra can be changed or removed
    Given 4 pieces of "Tea biscuits" were added on 2026-10-05, with the whole plan ticked
    When I change it to 2 pieces
    Then the extra is 14.29 g
    And removing it takes the day back to 1000

  Scenario: Cost adds up the ticked items and the extras
    Given the whole plan is ticked on 2026-10-05, Oats cost 5 for 50 g, Shake 60 a unit, the Supplement 2 a capsule and the extra 3
    Then 2026-10-05 costs 70 with the extra, and 67 without it

  Scenario: Editing a food recalculates the days that used it
    Given 2026-10-05 was 1000 calories with the whole plan ticked
    When the calories of Oats are corrected to 300 per 50 g
    Then 2026-10-05 has 1100 calories

  Scenario: The planned totals, before ticks and extras, leave out items that are off that day
    Given a cycled item worth 100 calories that is off on 2026-11-10
    Then the planned totals for 2026-10-26 include it and for 2026-11-10 do not

  Scenario: Protein is a minimum
    Given the protein minimum is 60 g
    Then a day with the whole plan ticked, protein 67, meets it
    And unticking Shake leaves protein 7 which is under it

  Scenario: Fat should be 20 to 35 percent of calories, and never under 0.8 g per kg
    Given the fat range is 20 to 35 percent of calories with a floor of 0.8 g per kg
    And the 7-day average weight is 64.74 kg
    Then for 2839 calories fat should be 63.1 g to 110.4 g (20 percent is above the 51.8 g floor)
    And for 2000 calories fat should be 51.8 g (the floor is above 20 percent, 44.4 g) to 77.8 g

  Scenario: Fat under or over the range is flagged
    Given 2839 calories and a weight of 64.74 kg
    Then fat 49 g is under the range, fat 80 g is within it and fat 120 g is over it

  Scenario: With no weigh-ins there is only the share of calories
    Given no weight has been logged
    Then the range is 20 to 35 percent of the day's calories

  Scenario: Days with no plan can still have extras
    When I add 4 pieces of "Tea biscuits" on 2026-09-20, before the plan
    Then 2026-09-20 has no plan items and its extras add 137.1 calories

  Scenario: Extras over a week
    Given extras on 2026-10-05 of 137 calories costing 3 and on 2026-10-07 of 100 calories costing 2
    When I total the extras for the 7 days ending 2026-10-08
    Then it is 2 days, 237 calories, cost 5

  Scenario: A food with no price shows an unknown cost, not zero
    Given a food has no price
    Then the day's cost is shown as incomplete

  Scenario: An extra reopens the way it was entered, so one more piece is one tap
    Given 3 pieces of "Tea biscuits" were added on 2026-10-05
    When I open that extra to edit it
    Then it opens in Pieces at 3
    And changing it to 4 makes the extra 28.57 g, 137.1 calories, with its date and food unchanged

  Scenario: An extra that is not a whole number of pieces reopens in grams
    Given 30 g of "Tea biscuits" was added, which is 4.2 pieces
    Then it opens in Grams at 30

  Scenario: An extra of a food counted in units reopens in its own count
    Given 2 units of a biscuit counted in units were added
    Then it opens in units at 2

  Scenario: An edited amount must be above zero
    When I change an extra to 0
    Then it is rejected with "Enter an amount above 0" and the extra keeps its old amount

  Scenario: An extra whose food no longer exists cannot be edited
    When I change an extra that was removed
    Then it is rejected with "That extra is no longer there"

  Scenario: Meal line items sort descending by calories with 0 kcal supplements at the bottom
    Given a meal has Vitamin D3 (0 kcal), Rolled Oats (468 kcal), and Egg Whites (100 kcal)
    When the day's meals are built
    Then the meal lists Rolled Oats first, Egg Whites second, and Vitamin D3 last

  Scenario: Smart meal time prompt fires when logging a meal at least 60 minutes away from its default time
    Given Dinner's default meal time is 20:00
    When I tick Dinner on Today at 18:45
    Then a meal-time prompt offers keeping 18:45, using default 20:00, or picking a custom time
    And ticking Dinner at 19:20 logs silently without prompting

  Scenario: The fat range belongs to the plan
    Given the plan's baseline is 1000 kcal, so fat is 22 - 39 g
    When I log extra food worth 300 kcal
    Then what I ate goes up, but the fat range stays 22 - 39 g

  Scenario: Ticking a meal with no time of its own uses that meal's default time, and its own time still wins
    Given the plan has a new meal "Doremon" with default time 06:15
    When I tick Doremon without choosing a time
    Then Doremon is timed 06:15
    When Doremon already has its own time 08:05 and I tick it again
    Then it keeps 08:05
