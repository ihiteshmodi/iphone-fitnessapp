Feature: Part 3 Core Physiological Engine (kAlgoVersion = 133)

  As the owner wearing a WHOOP 5.0 / 4.0 band
  I want exact glass-box HRV/RHR, 4-stage sleep & naps, self-excluded 28d Readiness & tempIllnessFlag, and sex-specific Banister Strain/Zones/Energy
  So every physiological metric matches the peer-reviewed openstrap_analytics specification without population-constant fallbacks.

  Scenario: Substrate plausibility gates reject (0,0,0) gravity, out-of-range HR/RR, and cross-generation skin-temp seams
    When evaluating substrate gates on HR, RR, and 1 Hz gravity samples
    Then HR outside 25..230 maps to 0, RR outside 250..2400 is rejected, (0,0,0) accel is marked invalid (never immobile), and Gen5 skin_temp_c converts to centi-Celsius without mixing into Gen4 ADC baselines

  Scenario: Lipponen-Tarvainen RR artifact correction, overcount & ACF1 jitter gates, 5-min headline RMSSD, and 3h nocturnal RHR trough
    When RR intervals contain an isolated ectopic beat, a compensatory recovery beat, and a 3-beat dropout run
    Then single-beat ectopic is Catmull-Rom spline interpolated, compensatory beat is demoted to normal, multi-beat run is dropped without interpolation, overcounted (>1.10) or white-jitter (ACF1 < -0.35 without RSA peak) nights abstain, headline RMSSD averages valid 5-min windows, and nocturnal RHR finds the lowest 30-min >=90%-covered trough only when TST >= 3h

  Scenario: 4-stage sleep segmentation, Gen5 lie-in trim, review-gated daytime naps, and editable sleep overrides
    When 1 Hz gravity and HR/RR span an overnight sleep with a 15-min Gen5 wake lie-in tail
    Then bandTrimmedOffsetSec trims the wake tail, cardioStager classifies wake/light/deep/rem with Webster rescore and <3m deep merge, naps require >=15m stillness + <=0.95x awake HR dip and stay review-gated until accepted or manually edited, and sleep overrides update in place

  Scenario: Self-excluded 28d Readiness composite, calibrated logistic score, tempIllnessFlag, and Exercise-Protected 0-21 Strain & Energy
    When computing Readiness on day D against 20 prior days of ln_rmssd, rhr, and resp_rate
    Then valuesBefore strictly excludes day D, Autonomic 0.70 splits across HRV+RHR, |Z| > 5.0 abstains, tempIllnessFlag fires elevated on >=2 consecutive z >= 2.0 nights (or lutealConfound during luteal phase), and Banister net TRIMP prevents quiet afternoon sitting from debiting morning exercise while mapping 0..400 net TRIMP to 0..21 Strain

  Scenario: Stress Curve overlays workout bands and meal ate_at markers so training and post-meal spikes are distinguished from resting stress
    Given on 2026-11-30 wake offset is 05:02, meals were logged at "09:00" ("Morning") and "13:15" ("Lunch"), and a workout session ran from 16:10 to 17:05
    When WhoopDayTimelineEventsService resolves intraday annotations for 2026-11-30
    Then it returns the wake marker at minute 302, two ordered meal markers at minutes 540 and 795, and a workout band spanning minutes 970 through 1025 labeled "Workout"



  Scenario: Zone 4–5 weekly detail lists the interval workouts that built the card
    Given zones [100, 115, 140, 160, 178] and a 20-minute "Intervals" workout where each minute averages 172 bpm (165 and 180 bpm in turn)
    And a 15-minute "Treadmill" session with no strap data that stored 600 s in Zone 4 and 300 s in Zone 5
    When I open the Zone 4–5 weekly detail
    Then it lists "Intervals" with 20 min (avg 172, peak 180) and "Treadmill" with 15 min
    And the two rows add up to the 35 minutes on the Zone 4–5 card
    And none of those minutes is also listed under Zone 2

  Scenario: A week with no Zone 4–5 minutes shows the same black card as Zone 2
    Given a week where no full minute averaged 160 bpm or more
    When I open the Zone 4–5 weekly detail
    Then it says "No time in Zone 4–5 yet this week." inside the same black card style Zone 2 rows use
    And the header reads "0 of 50 min"

  Scenario: A failed load is shown, not mistaken for an empty week
    Given the weekly zone numbers cannot be read
    When I open the Zone 4–5 weekly detail
    Then a black card says "Could not load Zone 4–5 minutes" with the reason, instead of "No time in Zone 4–5 yet this week."
