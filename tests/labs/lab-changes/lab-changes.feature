Feature: Bloodwork changes between draws
  As the owner
  I want to see which markers got worse and which got better between two points in time
  So that I know what to act on without opening each marker

  Background:
    Given LDL with optimal up to 100 and lab range up to 190 mg/dL
    And Ferritin with lab range 30-400 and optimal range 60-140 ng/mL
    And status is read the same way as on the marker page

  Scenario: Optimal then not optimal is Deteriorated
    Given LDL 90 on 2026-08-10 and 130 on 2026-11-14
    When I compare "Overall"
    Then Deteriorated lists LDL from "Optimal" (90) to "Suboptimal" (130), 2026-08-10 to 2026-11-14
    And Improved is empty

  Scenario: Lab Low then optimal is Improved
    Given Ferritin 20 on 2026-08-10 and 80 on 2026-11-14
    When I compare "Overall"
    Then Improved lists Ferritin from "Lab Low" (20) to "Optimal" (80)
    And Deteriorated is empty

  Scenario: Going out of lab range is shown with its own words
    Given LDL 90 on 2026-08-10 and 200 on 2026-11-14, and Ferritin 80 on 2026-08-10 and 20 on 2026-11-14
    When I compare "Overall"
    Then Deteriorated lists LDL as "Optimal" to "Lab High" and Ferritin as "Optimal" to "Lab Low"

  Scenario: A marker tested once is not listed
    Given Ferritin 20 on 2026-08-10 only
    When I compare "Overall"
    Then neither list has Ferritin

  Scenario: Unchanged status is not listed
    Given LDL 85 and 95 (both optimal), and Ferritin 20 and 45 (Lab Low then Suboptimal)
    When I compare "Overall"
    Then neither list has LDL or Ferritin

  Scenario: Overall runs from the first-ever draw to the latest
    Given LDL 90 on 2026-08-10, 130 on 2026-09-12 and 90 on 2026-11-14
    When I compare "Overall"
    Then LDL is not listed, because it is Optimal at both ends

  Scenario: Since last draw compares only the latest two draws
    Given LDL 90, 90 and 130 on 2026-08-10, 2026-09-12 and 2026-11-14, and Ferritin 20, 80 and 80 on the same dates
    When I compare "Since last draw"
    Then Deteriorated lists LDL 90 (2026-09-12) to 130 (2026-11-14)
    And Ferritin is not listed
    And comparing "Overall" lists Ferritin under Improved instead

  Scenario: Since last N draws goes back N draws from the latest
    Given four draws on 2026-05-02, 2026-08-10, 2026-09-12 and 2026-11-14 with Ferritin 20, 80, 80 and 20
    When I compare since the last 2 draws
    Then Ferritin is Deteriorated from 80 (2026-08-10) to 20 (2026-11-14)
    And since the last 3 draws it is not listed, because it is Lab Low at both ends
    And asking for more draws than exist uses them all

  Scenario: A marker with fewer than 2 draws in the range is not listed
    Given Ferritin 20 on 2026-05-02 and 80 on 2026-11-14, and a later draw on 2026-12-01 without Ferritin
    When I compare "Since last draw"
    Then Ferritin is not listed

  Scenario: Custom dates use only the draws inside them
    Given Ferritin 20, 80 and 20 on 2026-05-02, 2026-08-10 and 2026-11-14
    When I compare 2026-08-01 to 2026-11-30
    Then Ferritin is Deteriorated from 80 (2026-08-10) to 20 (2026-11-14)
    And comparing 2026-05-01 to 2026-08-31 lists Ferritin under Improved

  Scenario: Custom dates that end before they start list nothing
    Given Ferritin 20 on 2026-08-10 and 80 on 2026-11-14
    When I compare 2026-11-30 to 2026-08-01
    Then both lists are empty

  Scenario: No draws yet
    When I compare "Overall"
    Then both lists are empty

  Scenario: Each change carries the points for its graph
    Given Ferritin 20, 45 and 80 on three dates
    When I compare "Overall"
    Then the Ferritin change carries the three points oldest first
    And the zone bands for the graph are the same ones the marker page draws
