Feature: Exercise detail with progress trend and inline logging
  As the lifter I want to tap an exercise and see its details, my recent progress and log my sets there
  so that I train and record in one place (Whoop/Bevel-style flow: day → list → detail).

  Background:
    Given the baseline date is 2026-08-31

  Scenario: Pick a day and see its exercises
    Given Day 3 has 16 planned exercises
    When I choose Day 3
    Then I see a card per exercise in plan order
    And each card shows the muscle, sets × rep range, working weight, recommendation and a mini trend line
    And each card shows how many of its sets I have logged today, for example "1/3"

  Scenario: Open an exercise and see everything needed to train, top to bottom
    Given I chose Day 3
    And my last sessions of "Chest Dips Machine" had a best set of 54 kg × 9 on 2026-10-18 and 54 kg × 8 on 2026-10-23
    When I tap "Chest Dips Machine"
    Then the screen shows, in this order:
      | section        | content                                                                                                      |
      | do today       | working weight 54 kg; the aim as a pill ("Increase reps") with a hint ("Beat 8 reps at 54 kg"); warm-ups labelled "75% 40.5 kg" and "90% 48.6 kg" |
      | best set       | line chart: kg on the line (weight above each point), and the date with "× reps" under each point; the newest point is the brightest |
      | how to         | the instruction "handle inner, squeeze very hard ..."                                                         |
      | muscles worked | a small card (see muscle-anatomy.feature)                                                                      |
      | log sets       | today's sets and an "Add set" button, always the last thing on the screen                                     |
    And there is no separate "Last session", "Aim" or "History" box, because the chart already shows weight and reps per session

  Scenario Outline: The aim sits inside the "Do today" card
    Given the heaviest set is <weight> kg × <reps> and the plan is <min> to <max> reps
    When I open the exercise
    Then the "Do today" card shows the pill "<pill>" and the hint "<hint>"

    Examples:
      | weight | reps | min | max | pill           | hint                |
      | 45     | 10   | 6   | 10  | Increase weight |                     |
      | 54     | 8    | 6   | 10  | Increase reps  | Beat 8 reps at 54 kg |
      | 54     | 5    | 6   | 10  | Maintain       | Reach 6 reps at 54 kg |

  Scenario: The chart shows the last six sessions
    Given "Triceps Pushdown" has 8 sessions of best sets
    When I open it
    Then the chart shows the 6 newest sessions, oldest on the left
    And the newest point is the brightest

  Scenario: The chart with a single session
    Given "Squats" has one session of history
    When I open it
    Then the chart shows one point and the trend badge says "Not enough data"

  Scenario: Edit the instructions from the exercise screen
    Given I am on "Chest Dips Machine"
    When I tap "Edit how-to" and save "handle inner, pause at the bottom"
    Then the how-to section shows the new text everywhere the exercise is used

  Scenario Outline: Trend is judged on the estimated 1-rep-max of each session's best set (Epley: weight × (1 + reps / 30))
    Given the last sessions' best-set estimates, oldest to newest, are <series>
    When I open the exercise
    Then the trend is "<trend>"

    Examples:
      | series                    | trend           |
      | 60, 62, 64, 66            | Improving       |
      | 60, 60.5, 59.8, 60.2      | Flat            |
      | 66, 64, 62, 60            | Declining       |
      | 60                        | Not enough data |
      | (no sessions)             | Not enough data |

  Scenario: Log my sets from inside the exercise
    Given I am on "Chest Dips Machine" with working weight 54 kg and target 3 sets
    When I add a set with 54 kg × 9
    Then the set is saved for today
    And the card shows "1/3"
    And the chart gains a point for today's best set

  Scenario: The set form is prefilled from the target
    When I open the "Add set" form for "Chest Dips Machine"
    Then weight is prefilled with 54 and reps with the middle of the rep range, 8 for 6 to 10

  Scenario Outline: The middle of the rep range is the average, rounded up
    Given an exercise planned for <min> to <max> reps
    Then the reps in the "Add set" form start at <middle>

    Examples:
      | min | max | middle |
      | 8   | 16  | 12     |
      | 6   | 10  | 8      |
      | 10  | 15  | 13     |
      | 12  | 15  | 14     |

  Scenario: Weight and reps can be nudged with arrows
    When I open the "Add set" form
    Then "−" and "+" change the weight by 2.5 kg and the reps by 1
    And tapping a number still lets me type it
    And reps are not limited to the rep range

  Scenario: Correct a mistaken set
    Given I logged 540 kg × 9 today by mistake
    When I delete that set
    Then the card and the chart no longer include it

  Scenario: An exercise with no history
    Given "Squats" has no sets since the baseline
    When I open it
    Then I see "No history yet", the trend is "Not enough data", and I can still log a first set

  Scenario: The estimated 1RM is shown after every logged set
    Given today I logged 60 kg × 16
    When I open the exercise
    Then it says "Est. 1RM about 92 kg" (Epley: weight × (1 + reps ÷ 30))
    And with several sets today it uses the best one

  Scenario Outline: The next weight comes from the 1RM at the minimum reps
    Given I did <weight> kg × <reps> and the minimum reps are <min>
    Then the next weight is <next> kg (1RM ÷ (1 + min ÷ 30), rounded to the nearest 2.5 kg)

    Examples:
      | weight | reps | min | next |
      | 60     | 16   | 8   | 72.5 |
      | 50     | 16   | 8   | 60   |
      | 40     | 16   | 8   | 47.5 |
      | 60     | 16   | 14  | 62.5 |

  Scenario: The next weight is always above the weight just lifted
    Given the formula would give the same weight or lower
    Then the next weight is one step (2.5 kg) above

  Scenario: A Calisthenics skill step shows the same live heart rate and zone widget as every other exercise screen
    Given I open a Calisthenics skill step from today's workout
    Then the live heart rate and zone widget sits pinned above the scrolling content, as on a weightlifting exercise
    And it shows the same bpm and zone as the Workout screen, without starting a second lock-screen card or workout
    And the log sets, gate and progression sections scroll underneath it
