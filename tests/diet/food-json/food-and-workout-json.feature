Feature: Foods, Diet Plan, and Workout JSON Export & Import
  As Hitesh auditing my foods, diet plan, and workout routines with an external AI
  I want full-fidelity JSON export and safe non-destructive JSON import for Foods/Diet and Workouts/Routines
  So an external AI can inspect and return updated JSONs while keeping all my historical meal ticks and logged sets intact

  Scenario: Exporting and importing Foods & Diet Plan JSON preserves meal ticks, updates macros/micros/aminos/GL/cost, and supports recipes
    Given a food "Whey Isolate" with 27g protein, 3.1g leucine, GI 15, and price 2800 per 1000g pack ticked on 2026-11-30
    And a recipe "Morning Shake" using 35g of "Whey Isolate"
    When I export Foods & Diet Plan JSON, update "Whey Isolate" price to 2650 and add zinc 2.5mg plus a new food "Oats", and import the JSON
    Then the exported JSON includes macros, amino_acids, vitamins, minerals, compounds, glycemic_load_per_base_qty, and cost fields
    And importing updates "Whey Isolate" in place without losing the 2026-11-30 meal tick, adds "Oats", and keeps "Morning Shake" intact

  Scenario: Invalid negative macro or nutrient values in Foods JSON are rejected atomically
    Given a food "Eggs" exists in the database
    When I import a Foods JSON payload where "Eggs" has protein -5
    Then import fails with a validation error and "Eggs" remains unchanged

  Scenario: Exporting and importing Workouts & Routines JSON round-trips exercises, routines, saved workouts, and active plan while keeping set_logs
    Given "Barbell Squat" has logged sets on 2026-11-28 and sits in routine "Leg Base" and Day 1 of the active plan
    When I export Workouts & Routines JSON and import an updated JSON adding routine "Pull Base"
    Then "Pull Base" is created, "Barbell Squat" keeps its logged sets on 2026-11-28, and active plan replacement is gated by explicit confirmation
