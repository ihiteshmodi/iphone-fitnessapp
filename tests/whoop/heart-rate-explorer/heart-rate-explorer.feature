Feature: Heart Rate explorer
  As the lifter I want my heart rate over today, the week and the month in bins I choose,
  so that I can see what is normal for me and when it was higher or lower.

  Scenario: Bins and ranges
    Given heart-rate data for several days
    When I pick Today, 7D or 30D and a bin of 15m, 30m or 1h
    Then the chart shows the average heart rate of each bin
    And zooming to one day also offers 1m and 5m bins

  Scenario: Personal normal band and average line
    Then a shaded band shows my usual range (the last 30 days' 15-minute averages, mean plus or minus one standard deviation)
    And the average line is labelled "Today's Average", "7-Day Baseline" or "30-Day Baseline"

  Scenario: Live heart rate on top
    Then the live heart rate and zone of the strap sit above the chart
