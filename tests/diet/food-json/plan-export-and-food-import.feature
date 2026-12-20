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

  Scenario: Export a blank food template
    When I export the blank food template
    Then the file has one food object with every field the food export writes (name, kind, unit, base_qty, estimate_grams, label_calories, protein, carbs, fat, fiber, sat_fat, sodium, price, pack_size, pieces_per_pack, piece_weight, recipe_makes, glycemic_index, omega3_form, notes, amino_acids, fatty_acids_and_other, vitamins, minerals, compounds, recipe_ingredients)
    And the calculated fields (calories, glycemic load and cost per base quantity) are there too, marked as ignored on import
    And a help block names the required fields (name, unit), says what each optional field is and what it is when left out
    And a food added to the "foods" list in the file imports like any other food

  Scenario: A filled-in template creates the food
    Given I exported the blank template and typed the name "Sample Lentils" and protein 9
    When I import it
    Then "Sample Lentils" is created with protein 9 and nothing else changes

  Scenario: The template cannot drift from the real export
    Given a food with every nutrient filled in
    When I export the full JSON and the blank template
    Then every field of the exported food appears in the template, except the flat "nutrients" copy
    And every nutrient the app knows is listed in its group in the template, left empty

  Scenario Outline: A food missing a required field is refused with the field name
    Given a file with a food that has no <field>
    When I import it
    Then it is rejected with "<message>" and no food is added

    Examples:
      | field | message                                     |
      | name  | Food 1 is missing the required field "name" |
      | unit  | Food 1 is missing the required field "unit" |

  Scenario: The unedited blank template is refused instead of adding an empty food
    When I import the blank template as it was exported
    Then it is rejected with 'Food 1 is missing the required field "name"'

  # T7: template and agent-filled files, exact error messages

  Scenario: Metadata keys are ignored and whole and decimal numbers are alike
    Given a file with "_help", "schema_version" and another metadata key, and foods holding 220, 27.6, 140 and 31.0
    When I import it
    Then every food is added with those values and the metadata is never rejected

  Scenario Outline: A wrong type is refused with the exact field path
    Given a file whose food has <field> set to <found>
    When I import it
    Then the alert says "<message>" and no food is added

    Examples:
      | field                           | found           | message                                                       |
      | foods[1].fat                    | "lots"          | foods[1].fat: expected a number, found text "lots"           |
      | foods[0].protein                | true            | foods[0].protein: expected a number, found true (yes/no)      |
      | foods[0].name                   | 5               | foods[0].name: expected text, found number 5                  |
      | foods[0].vitamins.vitamin_c     | "plenty"        | foods[0].vitamins.vitamin_c: expected a number, found text "plenty" |
      | foods[0].recipe_ingredients[0].quantity | "a lot" | foods[0].recipe_ingredients[0].quantity: expected a number, found text "a lot" |

  Scenario: A file that is not JSON says so with the parser's position
    Given a file that is cut off or is plain words
    When I import it
    Then the alert starts with "The file is not valid JSON:" followed by where the parser stopped

  Scenario: A missing required field keeps today's message
    Given the first food has no name and the second has fat "lots"
    When I import it
    Then the alert says 'Food 1 is missing the required field "name"'
