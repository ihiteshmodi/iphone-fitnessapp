Feature: Five-tier marker status
  As the owner
  I want a value that is inside the lab's range but outside the vault's optimal range called "suboptimal", not "clinically low/high" (unless the vault itself names a low/high band there)
  So that I am not alarmed, and no pattern fires, on drift alone

  Background:
    Given Ferritin with lab range 30-400 ng/mL and optimal range 60-140 ng/mL

  Scenario: Below the lab range
    When I read 20 ng/mL
    Then the status is clinically low

  Scenario: Inside the lab range but below optimal
    When I read 40 ng/mL
    Then the status is suboptimal low

  Scenario: Inside the optimal range
    When I read 100 ng/mL
    Then the status is optimal

  Scenario: Inside the lab range but above optimal
    When I read 200 ng/mL
    Then the status is suboptimal high

  Scenario: Above the lab range
    When I read 500 ng/mL
    Then the status is clinically high

  Scenario: With no lab range, bands named low, critical_low, high, critical_high are clinical; suboptimal_low, borderline_high, suboptimal_high are not
    Given a marker with no lab range and bands critical_low, low, suboptimal_low, optimal, borderline_high, high
    Then each value lands on the status that band name says

  Scenario: A band the vault calls high is clinical even inside the lab range (changed by the owner)
    Given Fasting insulin with lab range 2.6-24.9, optimal 2-5 and a "high" band 10-15
    When I read 12
    Then the status is clinically high; at 8 (no named band) it is suboptimal high

  Scenario: Only suboptimal values never raise alerts, patterns, retests or follow-ups
    Given a value that is below optimal but inside the lab range and in no band the vault calls low or high
    Then it shows only on the dashboard's "areas for improvement" and triggers nothing

  Scenario: Age-banded marker whose bands have no numbers (DHEA-S)
    Given a stratum with lab range 30-640, no optimal numbers and bands whose min and max are both empty
    When I read 120
    Then it is not clinically low and has no optimal verdict
    And at 20 it is clinically low, and at 700 it is clinically high

  Scenario: The lab's printed range is used when the vault has none
    Given a marker that needs the lab's own range, printed as 0-14
    When I read 45
    Then the status is clinically high
