Feature: Owner-defined cutoffs for computed ratios, and vault "optimal" / "acceptable" bands
  As Hitesh reading my bloodwork
  I want every computed ratio to have an explicit optimal, suboptimal and clinical zone, and I want a value the vault itself tags optimal or acceptable to read as optimal
  So nothing shows "lab range unknown" and nothing inside a vault-approved band looks like a problem

  Scenario: Ratio zones
    Given the cutoffs I listed for HOMA-IR, TG:HDL, Free T3:rT3, NLR, MLR, TSAT, BUN:Creatinine, AST:ALT, Corrected calcium, T:E2, QUICKI, FAI, LH:FSH and Na:K
    Then each value is optimal (green), suboptimal low or high (amber, dashboard only) or clinically low or high (red, alerts)

  Scenario: Boundaries
    Then a value on the edge of the optimal band is optimal and a value on the edge of the clinical band is suboptimal (HOMA-IR 1.0 and 2.5 are suboptimal, 2.6 is clinical)

  Scenario: Sex-specific ratio
    Then the Free Androgen Index uses 35-90 for men and 0.5-5.0 for women

  Scenario: A vault band tagged optimal or acceptable reads as optimal
    Given ALT 16.3 U/L, which sits in the vault band "Under 17" tagged optimal
    Then it is optimal, not suboptimal low
    And the same holds for a band the vault tags "acceptable" (ApoB 81-99, hs-CRP 0.5-1.0, ferritin 50-80)

  Scenario: Named low and high bands still win
    Given a value in a band the vault names low or high
    Then it is clinical, whatever else applies
