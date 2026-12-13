Feature: Log body weight and body measurements
  As the lifter I want to record body weight and measurements so that calories and progress stay current.

  Scenario: Log body weight
    When I log body weight 63.9 kg on 2026-10-23
    Then the entry is stored and used by the calorie target

  Scenario: Log a measurement for a body site
    When I log "Waist" 30.2 inches on 2026-10-23
    Then the entry is stored for "Waist"

  Scenario: Set a target measurement
    When I set the target for "Left Calf" to 15.31 inches
    Then progress for "Left Calf" is measured against 15.31 inches

  Scenario Outline: Reject invalid entries
    When I log <kind> <value> on 2026-10-23
    Then it is rejected with "<message>"

    Examples:
      | kind        | value | message                          |
      | body weight | 0     | Body weight must be above 0      |
      | measurement | -1    | Measurement must be above 0      |

  Scenario: Body Weight 14-Day chart builds clean Start/End date labels and padded kg Y-axis ticks
    Given weigh-ins on 2026-10-30 at 75.8 kg and 2026-11-12 at 74.6 kg
    When the 14-day body weight chart scale is computed
    Then the X-axis start and end labels read "30 Oct" and "12 Nov"
    And the Y-axis produces 3 ascending "kg" tick labels spanning the weight range without clipping or flat-line collapse

  Scenario: The weight chart reads out the exact weight
    Given weigh-ins of 65.75 kg and 66 kg
    When I drag along the Body Weight chart
    Then the readout says "65.75 kg" and "66.00 kg", never rounded to one decimal
