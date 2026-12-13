Feature: Trend charts with zone bands
  As the owner
  I want each marker's history chart to show where optimal, suboptimal and out-of-lab-range sit
  So that I see at a glance when a value moved into or out of optimal

  Background:
    Given Ferritin with lab range 30-400 ng/mL and optimal range 60-140 ng/mL

  Scenario: Five zones behind the line
    When I open Ferritin's trend chart
    Then I see red below 30, amber 30-60, green 60-140, amber 140-400 and red above 400

  Scenario: A marker with only an upper limit
    Given Triglycerides with lab range up to 150 and optimal up to 100
    Then the chart shows green up to 100, amber 100-150 and red above 150, and nothing below

  Scenario: No lab range known
    Given a marker with an optimal range but no lab range
    Then the chart shows green for optimal and amber outside it, and never red

  Scenario: The bands follow sex
    Given a marker whose optimal range differs for men and women
    Then a man sees his band and a woman sees hers

  Scenario: A marker with no ranges at all
    Then the chart shows no bands
