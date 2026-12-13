Feature: Patterns fire only on their exact signature
  As the owner
  I want a pattern such as Thyroid Conversion to appear only when the vault's numbers for it are met
  So that two markers drifting out of optimal never raise a pattern on their own

  Scenario Outline: 02.14.01 Thyroid Conversion needs all five numbers
    Given TSH <tsh>, Free T4 <ft4>, Free T3 <ft3>, Reverse T3 <rt3>
    Then the pattern fires: <fires>

    Examples:
      | tsh | ft4 | ft3 | rt3 | fires | why                                  |
      | 1.8 | 1.2 | 2.8 | 19  | yes   | all five met, FT3/rT3 = 0.147        |
      | 1.8 | 1.2 | 3.1 | 19  | no    | FT3 is only suboptimal, not < 3.0    |
      | 1.8 | 1.2 | 2.9 | 18  | no    | FT3/rT3 = 0.161 is not < 0.15        |
      | 3.0 | 1.2 | 2.8 | 19  | no    | TSH outside 1.0-2.5                  |
      | 1.8 | 1.2 | 2.0 | 14  | no    | rT3 is not > 15                      |

  Scenario Outline: 02.14.02 HPA Axis matches one of its four signatures
    Given AM cortisol <cortisol>, DHEA-S <dhea> (lab range 30-640) and diurnal note "<diurnal>"
    Then the pattern fires: <fires>

    Examples:
      | cortisol | dhea | diurnal   | fires | why                                       |
      | 21       | 300  |           | yes   | cortisol > 20 with normal DHEA-S          |
      | 22       | 40   |           | yes   | cortisol > 20 with bottom-quartile DHEA-S |
      | 19       | 300  |           | no    | high-normal but not > 20                  |
      | 8        | 35   | Flattened | yes   | cortisol < 10, low DHEA-S, flat curve     |
      | 8        | 35   |           | no    | no diurnal curve to confirm exhaustion    |
      | 12       | 300  | Reversed  | yes   | reversed rhythm                           |

  Scenario Outline: 02.14.03 Inflammation Cascade needs sustained hs-CRP and high-normal ferritin with normal TSAT
    Given hs-CRP <crp> now and <prior> 4 weeks earlier, ferritin <ferritin> (optimal 60-140), TSAT <tsat>
    Then the pattern fires: <fires>

    Examples:
      | crp | prior | ferritin | tsat | fires |
      | 2.0 | 1.8   | 180      | 30   | yes   |
      | 2.0 | none  | 180      | 30   | no    |
      | 2.0 | 1.8   | 100      | 30   | no    |
      | 2.0 | 1.8   | 180      | 55   | no    |
      | 0.8 | 1.8   | 180      | 30   | no    |

  Scenario Outline: 02.14.04 Iron and Inflammation needs low or elevated ferritin
    Given ferritin <ferritin> for a <who>
    Then the pattern fires: <fires>

    Examples:
      | ferritin | who             | fires |
      | 28       | man             | yes   |
      | 40       | man             | no    |
      | 40       | endurance man   | yes   |
      | 210      | man             | yes   |
      | 190      | man             | no    |
      | 160      | woman           | yes   |

  Scenario Outline: 02.14.05 Metabolic Cluster needs two of five
    Given <results>
    Then the pattern fires: <fires>

    Examples:
      | results                               | fires |
      | glucose 96, HbA1c 5.5                 | yes   |
      | glucose 96 only                       | no    |
      | glucose 90 and insulin 8 (HOMA 1.78), ALT 26 | yes   |
      | glucose 92 and HbA1c 5.3              | no    |

  Scenario Outline: 02.15.01 Heart Risk needs at least one risk
    Given <results>
    Then the pattern fires: <fires>

    Examples:
      | results               | fires |
      | ApoB 100              | yes   |
      | ApoB 95               | no    |
      | Lp(a) 125 nmol/L      | yes   |
      | Lp(a) 120 nmol/L      | no    |
      | Lp(a) 50 mg/dL        | yes   |
      | hs-CRP 1.0            | yes   |
      | blood pressure 124/76 | yes   |
      | a smoker              | yes   |
      | CAC 1 AU              | yes   |
      | ApoB 90, hs-CRP 0.5   | no    |

  Scenario: A phenotype alone never raises the pattern
    Given TSH 3.2 (outside the signature), FT3/rT3 0.12 and ferritin 60 (a subtype's own numbers)
    Then Thyroid Conversion does not appear
