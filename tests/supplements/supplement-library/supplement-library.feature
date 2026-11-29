Feature: Supplement library and checks
  As the lifter I want every supplement the vault covers, recommended or not, searchable with its reason,
  my own supplements checked against it, and a what-if view for my multivitamin.

  Background:
    Given a library with Creatine (recommended, 3-5 g a day), Fadogia (not recommended) and Vitamin B12 (conditional, test first)

  Scenario: Search finds a supplement by name or alias, with its verdict and reason
    When I search "fadogia agrestis"
    Then I find Fadogia, not recommended, with its reason

  Scenario: My supplements are matched to the library
    Given my diet has "Creatine - ASES" 3 g a day
    Then it matches Creatine and its 3 g is within 3-5 g

  Scenario: A dose outside the vault's range or a not-recommended product is flagged
    Given my diet has "Creatine - ASES" 12 g a day and "Fadogia 600" 1 capsule
    Then Setup has "Supplement checks" saying Creatine is above 3-5 g and Fadogia is not recommended, with why

  Scenario: Test-first supplements are pointed to bloodwork
    Given my diet has "Vitamin B12 1500 mcg" 1 tablet
    Then Setup has a Tip that B12 should be tested first (Blood Labs)

  Scenario: One new supplement at a time
    Given Glycine was added to the plan on 2026-11-10 and Boron on 2026-11-17
    Then Setup has "One new supplement at a time" (Tip): wait 2-4 weeks between new ones

  Scenario: Multivitamin what if
    Given a multivitamin with vitamin D 25 mcg and zinc 15 mg per tablet and food giving zinc 10 mg
    When I look at 2 tablets
    Then vitamin D is 50 of 20 mcg (fat-soluble) and zinc 40 mg of 11 mg, at its 40 mg upper limit
    And at 3 tablets zinc is 55 mg, over the 40 mg upper limit
    And B6 shows two upper limits (100 mg US, 12 mg EU) and is not flagged until Labs settles it

  # Added after checking against the 19 Nov database
  Scenario: Product names match whole words only
    Given the library has "ECA stack" (alias "eca") and "Vitamin D3" (alias "d3")
    Then "D3 5000IU and K2 capsule" matches Vitamin D3
    And "Becadexamine" matches nothing

  Scenario: Doses are whole-day totals and recipes are looked into
    Given Creatine 1 g at Brunch and 1 g at Dinner, and Fadogia inside a Shake recipe
    Then the check says "Creatine - ASES 2 g is below 3-5 g"
    And "Fadogia powder (in Shake) is not recommended"
    And a library entry matched by two products is listed once under Test first

  Scenario: Supplements in the first plan are the starting point
    Given Glycine and Boron were both in the first plan on 10 Nov
    Then "One new supplement at a time" does not appear

  Scenario: Multivitamin lists every tracked vitamin and mineral with 0 / target when absent
    Given Becadexamine has Vitamin A 1500 mcg, Folate 1700 mcg, B3 45 mg, and no Vitamin K, Selenium, or Iron
    When I inspect 1 capsule in Tablets-only mode
    Then all tracked vitamins and minerals are listed, with Vitamin K showing 0 of 120 mcg, Selenium 0 of 55 mcg, and Folate flagged over its 1000 mcg upper limit

  Scenario: Best-stack optimizer combines multiple multivitamins for highest target coverage without breaching upper limits
    Given Becadexamine (Folate 1700 mcg > UL), A to Z (broad vitamins/minerals within UL), and Mineral Plus (complementary minerals within UL)
    When I tap Suggest Best Stack in Tablets-only mode and in With-today's-food mode
    Then the optimizer selects the combination with highest target coverage and zero upper-limit or fat-soluble breaches
    And when Becadexamine is the only multivitamin in the library, the optimizer caps it at 1 unit and warns about its unavoidable Folate/B3 upper-limit breach

  Scenario: Functional compound grams sum across renamed tubs, blends, and recipes for daily dose checks
    Given "Post-Workout Blend" (kind food) has 3 g creatine per 100 g and 100 g is planned
    And "ASES White Tub" (kind supplement, no creatine in its name) has 1 g creatine per 1 g and 2 g is planned
    Then whole-day creatine is 5 g, within 3-5 g with no warning
    And when "ASES White Tub" is raised to 6 g, whole-day creatine is 9 g and Supplement checks flags it above 3-5 g

  Scenario: Multivitamin stack builder defaults With Today's Food to the full planned daily diet and supports Saved Diets
    Given Today's plan has Oats and Spinach (even before any meal is ticked) and a Saved Diet "Cut Plan" has Kale
    When I switch the stack builder to With Today's Food
    Then it pulls the full planned day's micronutrients by default and lets me switch the baseline to "Cut Plan", a single meal, or eaten so far

