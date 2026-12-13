Feature: Draw method for my body
  As the owner
  I want each test's assay and collection method chosen for my sex and my situation
  So that I ask the lab for the method that gives a true number, not the routine one that misleads

  Scenario: Estradiol for a man needs LC-MS/MS
    Given a male profile
    When I look at Estradiol in the draw planner or on its detail screen
    Then the first method is "Ultrasensitive LC-MS/MS" and it is marked required
    And the marker carries a red "Special draw" flag

  Scenario: Estradiol for a cycling woman does not
    Given a premenopausal female profile
    When I look at Estradiol
    Then the immunoassay is fine and nothing is marked required

  Scenario: Free testosterone prefers equilibrium dialysis
    When I look at Free testosterone for either sex
    Then the first method is "Equilibrium Dialysis" and it is marked preferred, not the direct analog immunoassay

  Scenario: ACTH needs a chilled tube
    When I look at ACTH
    Then the method is chilled EDTA plasma on ice, spun within 30 minutes and frozen, marked required

  Scenario: hs-CRP, RBC magnesium and RBC folate name the sample to ask for
    Then hs-CRP says high-sensitivity, RBC magnesium says red-cell magnesium, and folate lists RBC folate ahead of serum folate

  Scenario: Entries for the other sex are hidden
    Given a method written only for adult males
    When a woman looks at the marker
    Then she does not see it

  Scenario: Being on TRT or HRT, taking biotin or taking steroids adds a note
    Given I am on TRT and take biotin
    When I look at an androgen test whose population names TRT monitoring and whose pitfall names biotin
    Then those notes appear on that method

  Scenario: Every method for every marker reaches the catalogue
    Given the vault's markers.json
    When the catalogue is compiled
    Then every specimen_and_assay entry (matrix, preferred assay, target population, pitfall) is in the catalogue, including panel overviews and LC-MS/MS cortisol
