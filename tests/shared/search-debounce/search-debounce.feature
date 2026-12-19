Feature: Search waits until I stop typing
  As the owner
  I want a search box to run its search half a second after my last keystroke
  So that typing a whole word never makes the screen lag key by key

  Scenario: Typing quickly runs one search
    When I type "f", "fe", "fer" with less than half a second between keys
    Then the search runs once, for "fer", half a second after the last key

  Scenario: A pause runs a search for each burst
    When I type "fe", wait a second, then type "fer"
    Then the search runs for "fe" and then for "fer"

  Scenario: Pressing search runs it at once
    When I type "fer" and press Search
    Then the search runs immediately, and not again when the half second ends

  Scenario: The same text is not searched twice
    When the box settles on "fer", I change it and change it back within the half second
    Then no second search runs

  Scenario: Clearing the box shows everything straight away
    When I clear the box
    Then the list is back without waiting


  Scenario: Only the newest search is shown
    Given a search for "vit" is still being worked out in the background
    When I type on to "vitamin d" and its search finishes first
    Then the list shows the result for "vitamin d" only
    And the slower result for "vit" is thrown away and never shown

  Scenario: The search work does not run on the screen thread
    When a search is started
    Then the filtering runs off the main thread
    And the finished list is handed back on the main thread, once
