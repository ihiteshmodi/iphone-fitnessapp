Feature: Computed ratios with a tap-through explanation
  As the owner
  I want the ratios worked out for me whenever their inputs are on one draw, and each one explained when I tap it
  So that I understand what a ratio says and when it can mislead me

  Scenario Outline: A ratio is worked out from the same draw
    Given a draw with <inputs>
    Then <ratio> is <value>

    Examples:
      | inputs                                           | ratio                     | value |
      | calcium 8.4 mg/dL, albumin 3.0 g/dL              | corrected calcium         | 9.2   |
      | total T 600 ng/dL, estradiol 30 pg/mL            | testosterone : estradiol  | 20    |
      | total T 600 ng/dL, SHBG 30 nmol/L                | free androgen index       | 69.4  |
      | total T 6.0 ng/mL (converted), SHBG 30 nmol/L    | free androgen index       | 69.4  |
      | LH 4 mIU/mL, FSH 3 mIU/mL                        | LH : FSH                  | 1.33  |
      | insulin 5 uIU/mL, glucose 90 mg/dL               | QUICKI                    | 0.377 |
      | sodium 140 mmol/L, potassium 4.2 mmol/L          | sodium : potassium        | 33.3  |

  Scenario: A missing input means no ratio
    Given a draw with total testosterone but no SHBG
    Then there is no free androgen index

  Scenario: Every ratio explains itself
    When I tap a ratio
    Then I see its name, formula, required markers, optimal band, summary, what it measures, what high and low mean and the assay or context caveats

  Scenario: The optimal band follows sex where the ratio does
    Given a free androgen index of 69.4
    Then it is optimal for a man (35 - 90) and above optimal for a woman (0.5 - 5.0)
