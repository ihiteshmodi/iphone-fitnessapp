Feature: Meal glycemic load, per-meal amino acid profile, and food contributor drill-down
  As the lifter eating two main protein meals (Brunch and Dinner) plus supplement-only slots (Morning and During workout)
  I want amino acids and glycemic load checked per real meal — with food-level contributors sorted highest to lowest — and excluded from whole-day targets
  So that I can see whether each meal hits its amino acid thresholds, what drives its glycemic load, and which foods supply each nutrient

  Scenario: Glycemic index on foods and recipes calculates glycemic load from net digestible carbs
    Given Rolled Oats (GI 55, carbs 68.5 g, fiber 10 g per 100 g) and Maltodextrin (GI 105, carbs 95 g, fiber 0 g per 100 g)
    And a Shake recipe using 30 g Rolled Oats and 30 g Maltodextrin
    When Glycemic Load is calculated for 1 Shake
    Then Rolled Oats contributes 9.6525 GL and Maltodextrin contributes 29.925 GL (total 39.5775 GL, High)

  Scenario: Real meals show Meal Profile while supplement/electrolyte slots do not, and Daily Targets omits amino acids
    Given Morning has only Psyllium Husk (supplement) and During workout has Himalayan Salt + Potassium Chloride
    And Brunch has 1 Shake plus Soy Chunks
    When viewing the day's meals and Daily Targets
    Then Morning and During workout have isRealMeal = false while Brunch has isRealMeal = true
    And DailyTargetReport.dailyRows excludes amino acids and shows 0 instead of nil for missing vitamins/minerals

  Scenario: Tapping an amino acid or glycemic load inside a meal lists contributing foods sorted descending with grams and percent share
    Given Brunch has 1 Shake (containing 150 g Soy Chunks and 30 g Rolled Oats) plus 2.5 g DL-Methionine
    When I inspect Leucine and Glycemic Load contributors for Brunch
    Then Leucine contributors are sorted highest to lowest with exact grams and percentages summing to ~100%
    And Glycemic Load contributors list Maltodextrin first and Rolled Oats second with GL points and percentages

  Scenario: Tapping any nutrient or fiber on Daily Targets lists meal and extra contributors sorted descending with dual Vitamin D units
    Given Brunch has Becadexamine (10 mcg Vitamin D) and Nutrija D3+K2 (5000 IU Vitamin D3) plus 1 Shake, and an Extra adds 50 g Rolled Oats
    When I inspect whole-day Daily Targets contributors
    Then Vitamin D totals 135 mcg (5,400 IU) with Nutrija D3+K2 listed first (125 mcg, 5,000 IU) and Becadexamine second (10 mcg, 400 IU)
    And Fiber contributors include Soy Chunks, Extra Rolled Oats, and Brunch Rolled Oats in descending order

  Scenario: Inspecting a recipe shows its Glycemic Load, per-meal Amino Acids, and Daily Target nutrients with ingredient contributors
    Given Maintenance Shake combines 150 g Soy Chunks, 30 g Rolled Oats, and 30 g Maltodextrin
    When I evaluate the recipe profile for 1 unit
    Then it reports 44.0775 GL, per-meal amino acid rows, and daily target rows with ingredient contributors sorted descending

  Scenario: Diet Plan evaluates planned whole-day targets and full planned meal profiles even when only part of today was ticked
    Given Brunch plans 1 Shake and 2.5 g DL-Methionine, and Dinner plans 100 g Soy Chunks, while only DL-Methionine is ticked so far today
    When I inspect Planned Daily Targets and Brunch's planned Meal Profile in Diet Plan
    Then Planned Daily Targets sums both Brunch and Dinner active items
    And Brunch's planned Meal Profile includes both the Shake and DL-Methionine rather than only the ticked item

  Scenario: Recipe and daily fiber targets use proportional 14 g per 1,000 kcal without a hardcoded 28 g floor
    Given a 500 kcal recipe with 4 g fiber and a 1,500 kcal planned daily diet
    When I evaluate the recipe profile and the day's Daily Targets
    Then the recipe fiber target is 7.0 g and the daily fiber target is 21.0 g


  Scenario: Protein, Carbohydrates and Fat rows list the grams each food supplies, planned foods first and extras last, adding up to the total
    Given Brunch is ticked with a Protein Bowl (100 g Soy Chunks and 50 g Rolled Oats), Dinner plans 100 g Soy Chunks, and an Extra adds 40 g Rolled Oats
    And Soy Chunks have 52 g protein, 33 g carbs and 1 g fat per 100 g, and Rolled Oats 12 g protein, 68.5 g carbs and 9.5 g fat
    When I open Daily Targets for today
    Then below Fiber there are Protein, Carbohydrates and Fat rows, each closed until tapped
    And Protein is 62.8 g: Soy Chunks 52 g, Rolled Oats 6 g (Brunch), Rolled Oats 4.8 g (Extras)
    And Carbohydrates is 33 + 34.25 + 27.4 = 94.65 g and Fat is 1 + 4.75 + 3.8 = 9.55 g, each listing the ticked foods largest first and the Extras last
    And Dinner's unticked soy is not counted until the planned view is opened, where Protein is 114.8 g

  Scenario: A recipe's macro rows list its ingredients
    When I evaluate the Protein Bowl recipe for 1 unit
    Then Protein is 58 g: Soy Chunks 52 g, Rolled Oats 6 g

  Scenario: A day with nothing eaten shows the three rows at 0 g
    When nothing is ticked and I open Daily Targets
    Then Protein, Carbohydrates and Fat each show 0 g and say that no item supplies them

  Scenario: The meal-time prompt uses the default saved under a differently spelled name
    Given the saved default is "Pre-Workout 07:00" and the plan meal is "Pre Workout"
    When I tick Pre Workout on Today at 09:30
    Then the prompt offers "Use default (07:00)"
