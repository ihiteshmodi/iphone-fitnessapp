Feature: Global in-app search across screens, physiological metrics, bloodwork markers, and tools
  As Hitesh looking for a metric, chart, calculator, or setting anywhere in the app
  I want to type a keyword like "stress", "VO2", "SDNN", or "ferritin" in Search
  So that I can jump directly to the exact screen or metric without hunting through tabs

  Scenario: Searching for "stress" ranks the standalone Stress Curve screen and Nocturnal Stress trend at the top
    Given the global search index with all screens and the 24 physiological trend metrics
    When I search for "stress"
    Then the results include the standalone "Stress & Diurnal Curve" screen first and the "Nocturnal Stress Index" 24-metric trend

  Scenario: Searching for "VO2" finds Longevity & VO2 and Heart Rate Zones
    Given the global search index
    When I search for "VO2"
    Then the results include "Longevity & VO2"

  Scenario: Searching for any of the 24 trend metrics or a bloodwork marker links directly to its ID
    Given the global search index including bloodwork marker "ferritin" ("Ferritin")
    When I search for "sdnn" and then for "ferritin"
    Then "sdnn" returns destination trendMetric("sdnn") and "ferritin" returns destination bloodworkMarker("ferritin")

  Scenario: Nonsense queries return an empty list cleanly
    Given the global search index
    When I search for "zzzznotametric"
    Then the results list is empty
