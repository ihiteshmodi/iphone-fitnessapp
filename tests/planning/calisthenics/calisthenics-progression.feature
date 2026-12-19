Feature: Configurable Calisthenics Skill-Tree & DAG Progression System
  As Hitesh training bodyweight calisthenics skills alongside barbell and machine workouts
  I want a configurable SQLite + JSON DAG of skill pipelines, nodes, slots, tendon safety locks, and sub-step gates
  So unlocked steps show up on their workout days, graduate only when clean-form gates pass, unlock multi-prerequisite skills automatically, and remain 100% editable in the app

  Scenario: Pre-seeded 5 pipelines & 12 skill nodes map slots to Mon/Wed/Fri workout days and enforce DAG prerequisites
    Given output/calisthenics_pipelines.json is loaded into the database
    And workout plan days exist for Monday (Day 1), Wednesday (Day 2), and Friday (Day 3)
    When active slot cards are resolved for Monday, Wednesday, and Friday
    Then Monday surfaces pb_01_submax_pullups, ip_02_overhead_hspu, ip_01_handstand, and pl_01_full_planche (with tendon_safety_lock = true)
    And Wednesday surfaces pb_01_submax_pullups while keeping pb_03_pullover, pb_04_muscle_up, and cl_02_front_lever locked
    And Friday surfaces cl_01_lsit and hf_01_human_flag

  Scenario: Clean-form gate graduation advances sub-steps, masters nodes, and unlocks multi-prerequisite DAG children
    Given pb_01_submax_pullups has 4 sub-steps (gates 3x4, 3x5, 3x6, and 3x7 reps)
    When I log 3 sets of 4 reps with unclean form on Step 1
    Then Step 1 does not graduate and remains active
    When I log 3 sets of 4, 5, 6, and 7 reps with clean form across Steps 1..4
    Then pb_01_submax_pullups becomes Mastered and both pb_02_explosive_pullups and pb_03_pullover unlock automatically
    And pb_04_muscle_up stays Locked until both pb_02_explosive_pullups and pb_03_pullover are Mastered

  Scenario: Tendon safety lock blocks graduation when straight-arm tendon discomfort is reported, and progression charts track step + reps/seconds without weight regression
    Given pl_01_full_planche has tendon_safety_lock = true on Step 1 (gate 3x15s)
    When I log 3 sets of 15s with cleanForm = true and tendonPainFree = false
    Then Step 1 stays active and does not graduate until tendonPainFree = true
    And progressionHistory tracks step level and hold seconds over time without flagging any weight drop in DeloadRule

  Scenario: In-app editing, custom workout day assignment, manual unlock, and JSON round-trip work without hardcoding
    When I manually unlock cl_02_front_lever, edit its prescription, add a custom node in the app, assign it to Day 2, and export/import Calisthenics JSON
    Then the custom node and edited prescription round-trip cleanly while preserving existing mastery and logs

  Scenario: A newly unlocked step starts at zero sets
    Given I finished 3 of 3 sets on a prerequisite step today and it graduated
    When the next step appears on today's card
    Then it shows 0 of N sets, never the 3 sets from the step before

  Scenario: A Calisthenics skill step opens by pushing from the right, like a weightlifting or stretching exercise
    Given today's workout lists the Calisthenics card for pl_01_full_planche
    When I tap the card
    Then the "Log Skill Step" screen slides in from the right with a back button, not up as a sheet
    And going back shows the Workout day with the sets just logged counted on the card

  Scenario: Opening a skill step from the Skill Tree pushes the same screen
    Given I am on the Calisthenics Skill Tree
    When I tap "Log Sets" on pl_01_full_planche
    Then the "Log Skill Step" screen is pushed on top of the tree, and back returns to the tree
