Feature: Per-plan JSON export and single-food import
  As Hitesh sharing one diet or one food with an AI or another phone
  I want to export just one plan and import one food without disturbing the rest

  Scenario: Export one plan
    Given an active plan with Morning Shake (a recipe of Whey Isolate and Rolled Oats) and Whey Isolate, and an unrelated Banana
    When I export the active plan
    Then the file holds only Morning Shake, Whey Isolate and Rolled Oats, each with all its nutrition, glycemic load and cost
    And every plan item has its exact quantity and unit (and grams when known)

  Scenario: Export a saved plan
    When I export the saved diet "Cut v2"
    Then the file holds only that diet's foods and items

  Scenario: Import one food
    Given a file holding a single food object or a one-element array
    When I import it
    Then a new name is added and nothing else changes

  Scenario: A name that already exists asks first
    Given the file holds "Banana", which exists
    When I import it
    Then I am asked "Override existing food data or keep current?"
    And with several clashes I can choose Override all, Keep all or Review each
