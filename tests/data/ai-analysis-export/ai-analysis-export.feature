Feature: Combined AI-analysis export
  As Hitesh handing my data to an AI agent
  I want one JSON file with my diet, what I actually ate, my supplements, weight and bloodwork for a date range
  So the agent can read everything in one go

  Scenario: The file opens with a guide to its own sections
    When I export
    Then the first block lists every section and what it holds, and says nothing about how to analyse it

  Scenario: Date range
    When I pick Current plan only, Last 3 / 6 / 12 months, All time or Custom dates
    Then the file covers exactly that span, and says which span in its guide

  Scenario: Diet versions and what changed
    Given plan version 1 (oats 60 g, whey 30 g) and version 2 from 1 Oct (oats 80 g, banana 100 g)
    Then both versions are listed with their items, and the change list says whey was removed, banana added and oats went from 60 to 80

  Scenario: Actual food eaten against the plan
    Then each day shows planned against eaten calories and macros, the items eaten and not eaten, and the extras

  Scenario: Supplements including stopped ones
    Given whey was stopped on 1 Oct because of bloating
    Then it is listed as stopped with the date and the reason

  Scenario: Body weight
    Then every weigh-in in the range is listed

  Scenario: Blood draws and the marker picker
    When I pick All, Only out-of-optimal or Hand-picked markers
    Then each draw in range lists its context (fasting, alcohol, biotin, illness, ...) and only the picked markers, each with its vault status and the lab's range
    And computed ratios are included, and the active patterns and discordances are listed
