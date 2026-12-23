Feature: Default or Custom band on the Metric Explorer daily trend
  As Hitesh reading a metric's trend
  I want to see either my 28-day personal band or two limits of my own
  So I can judge each metric against the range that matters to me

  Background:
    Given Total Sleep has a 28-day band of 6.2 h to 7.8 h

  Scenario: Every metric starts on Default with the 28-day band
    When I open Total Sleep for the first time
    Then the switch shows Default and the chart draws lines at 6.2 h and 7.8 h

  Scenario: Custom starts from the current default band
    When I switch Total Sleep to Custom
    Then the two fields read 6.2 and 7.8 and the chart draws those lines

  Scenario: My own limits are kept
    Given Total Sleep is on Custom
    When I save lower 5.0 and upper 8.0
    Then the chart draws lines at 5.0 h and 8.0 h
    And they are still there after reopening the app
    When I switch back to Default
    Then the chart draws the 28-day band again
    When I switch to Custom again
    Then the fields read 5 and 8

  Scenario: Saving Profile & Defaults does not forget my limits
    Given Total Sleep is on Custom with 5.0 and 8.0
    When I change something in Profile & Defaults and save
    Then Total Sleep is still on Custom with 5.0 and 8.0

  Scenario: Temperature limits follow the °C / °F choice
    Given Skin Temperature is on Custom with 33.0 °C and 35.0 °C
    When I change the temperature unit to °F
    Then the fields read 91.4 and 95 and the lines are drawn there
    And limits typed in °F show as the same temperature in °C

  Scenario: Lower must be below upper
    Given Total Sleep is on Custom with 5.0 and 8.0
    When I save lower 8.0 and upper 8.0, or lower 9.0 and upper 8.0
    Then it is refused with "Lower must be below upper" and 5.0 and 8.0 are kept

  Scenario: Both limits must be numbers
    Given Total Sleep is on Custom with 5.0 and 8.0
    When I save with an empty or unreadable limit
    Then it is refused with "Enter both limits as numbers" and 5.0 and 8.0 are kept
    And a comma works as the decimal point

  Scenario: A metric with too little data for a default band
    Given HRV Recovery has fewer than 4 scored days, so it has no 28-day band
    When I switch it to Custom
    Then both fields are empty and the chart draws no lines until I save limits

  Scenario: Each metric remembers its own choice
    Given Total Sleep is on Custom with 5.0 and 8.0
    Then Deep Sleep is still on Default with its own band
