# WHOOP 4.0 / 5.0 / MG Standalone Integration Specification

**Architecture Target:** Apple (`iOS 17+` / `macOS 13+`) on-device WHOOP companion combining:
1. **`noop`'s CoreBluetooth Transport Layer** (`CBCentralManager` restoration, background targeted reconnect, `StandingConnect` passive wake regime, multi-strap pinning, and bond/radio fault isolation).
2. **`edge`'s (`openstrap_protocol` + `BleEngine` + `LocalDb`) Corrected Wire Protocol, Burst-Validated State Machine, Byte-Exact Decoders, and SQLite Substrate** (eliminating `noop`'s `0x78` `'2'` disable bug, `BATTERY_LEVEL` charging offset bug, dropped `ts_subsec` / `beat_ts_ms`, and unconditional `0x17` trim ACK).
3. **`edge`'s (`lib/compute` + `openstrap_analytics`) Pure 1 Hz Physiological Analytics Engines** (`kAlgoVersion = 133`) for **HRV, Sleep Staging, Recovery/Readiness, Strain, Energy, `live_coverage` Steps, `tempIllnessFlag`, Auto-Workout Suggestions, and Daytime Nap Detection**.
4. **`noop`'s (`StrandAnalytics` + `IntelligenceEngine`) Weekly Longevity & Step-Calibration Engines** for **`VO2 Max`, `Fitness Age`, `Vitality`, `Body Age`, and `stepTicksPerStep` / Wrist-Motion Filtering**.
5. **`noop` & `edge` Guided Breathing, Closed-Loop Biofeedback, Three-Process Alertness Forecast, and GPS Submaximal Exercise `VO2 Max`** (`BreathProtocolCatalog`, `ResonanceEngine`, `HRDownPacer`, `StressOnsetDetector`, `CalmBreathing`, `cardiacCoherence`, `alertnessForecast`, `Calories.vo2maxFor`, and `vo2maxSubmaxEstimate`).

---

## 0. Master Symbol & File-Path Reference Map

Every symbol in this specification traces to one of the two reference repositories below:

### 0.1 `noop-main/` (CoreBluetooth Transport + Longevity, Step-Divisor & Biofeedback Engines)
| Domain | File Path | Primary Symbols |
|---|---|---|
| Central / Peripheral Engine | `noop-main/Strand/BLE/BLEManager.swift` | `BLEManager`, `restoreID`, `connect(model:)`, `connectFromSystem(model:)`, `connectCore(model:)`, `scheduleReconnect()`, `ReconnectStep`, `issueStandingConnect(whilePausedForBondLoop:)`, `salvageProbeIfBondLoopPaused(now:)`, `standingConnectWhilePausedIfDue(now:justTripped:)`, `isInsufficientAuthError(_:)`, `forgetDevice(_:)`, `setPreferredPeripheral(_:)` |
| Fault & Bond Policies | `noop-main/Strand/BLE/BLEManager.swift` | `MarginalRadioDetector`, `PostBondTimeoutLoopDetector`, `BondRefusalGiveUp`, `EmptySyncTracker`, `Whoop5EmptyOffloadTracker`, `BackfillContinuation`, `ContinuousHrvSchedule` |
| Gen4 Bond Ack Proof | `noop-main/Strand/BLE/Whoop4BondAck.swift` | `Whoop4BondAck`, `Whoop4BondAck.classify(didBond:encryptedBond:samePeripheralAsBond:)` |
| Gen5 Hello Ack Proof | `noop-main/Strand/BLE/ClientHelloOutcome.swift` | `ClientHelloOutcome`, `ClientHelloOutcome.HelloAck`, `ClientHelloOutcome.classify(...)`, `minPlausibleAttRoundTripMs` |
| Gen5 Hello Suppression | `noop-main/Strand/BLE/HelloSuppression.swift` | `shouldSendClientHello(suppressedForDevice:userInitiated:)`, `countsAsBondRefusal(...)`, `HelloSuppressionStore`, `unansweredGiveUpThreshold` |
| Family Scan Rotation | `noop-main/Strand/BLE/WhoopModel.swift` | `WhoopModel`, `fallbackScanModel`, `scanService` |
| Target Plists / Modes | `noop-main/project.yml` | `NOOPiOS` (`UIBackgroundModes: bluetooth-central, location, fetch, processing`, `BGTaskSchedulerPermittedIdentifiers`), `Strand` (`com.apple.security.device.bluetooth`) |
| VO2 Max, Fitness Age & Bout Kcal | `noop-main/Packages/StrandAnalytics/Sources/StrandAnalytics/FitnessAgeEngine.swift`<br>`noop-main/Packages/StrandAnalytics/Sources/StrandAnalytics/WorkoutDetector.swift`<br>`noop-main/Strand/App/GpsWorkoutRecorder.swift`<br>`noop-main/Packages/WhoopStore/Sources/WhoopStore/ScoreInputProvenanceStore.swift` | `FitnessAgeEngine`, `estimateVO2max`, `fitnessAge`, `physicalActivityIndex`, `physicalActivityIndexFromStrain`, `assessReadiness`, `FitnessAgeResult`, `Calories.vo2maxFor`, `Calories.activeKcalPerS`, `Calories.estimateBoutCalories`, `GpsWorkoutRecorder`, `TrackFilter`, `RouteMath`, `Vo2MaxEstimator` (`"nes"` \| `"uth"`) |
| Vitality & Body Age | `noop-main/Packages/StrandAnalytics/Sources/StrandAnalytics/VitalityEngine.swift` | `VitalityEngine`, `VitalityEngine.Inputs`, `VitalityEngine.Result`, `rmssdNorm(forAge:)`, `sleepConsistency(nightlyHours:)`, `contributions(_:)`, `compute(_:)` |
| Step Divisor & Wrist Filtering | `noop-main/Packages/StrandAnalytics/Sources/StrandAnalytics/StepsCounter.swift`<br>`.../SleepAwareStepCounter.swift`<br>`.../StepsEstimateEngine.swift`<br>`.../AnalyticsEngine.swift`<br>`noop-main/Strand/Data/Profile.swift`<br>`noop-main/Strand/Data/DayCycleIntelligenceIntegration.swift`<br>`noop-main/Strand/Data/IntelligenceEngine.swift` | `StepsCounter.stepsInWindow`, `shouldCountDelta`, `isPlausibleDelta`, `SleepAwareStepCounter`, `StepsEstimateEngine`, `dayMotionIntensity`, `weightedMedian`, `ProfileStore.stepTicksPerStep`, `DayCycleIntelligenceIntegration.compute`, `IntelligenceEngine.fitnessAgeRows`, `saturdayKey` |
| Guided Breathing & Biofeedback | `noop-main/Packages/StrandAnalytics/Sources/StrandAnalytics/BreathProtocol.swift`<br>`.../BreathProtocolCatalog.swift`<br>`.../BreathPacer.swift`<br>`.../ResonanceEngine.swift`<br>`.../HRDownPacer.swift`<br>`.../StressOnsetDetector.swift`<br>`noop-main/Strand/Screens/BreathingView.swift`<br>`noop-main/Strand/Screens/BiofeedbackController.swift`<br>`noop-main/Strand/Screens/BiofeedbackPrefs.swift`<br>`noop-main/Strand/App/AppModel.swift`<br>`noop-main/NOOPWatch/WatchBreatheView.swift` | `BreathProtocol`, `BreathProtocolCatalog.all`, `watchSubsetIds`, `BreathProtocolPlayer`, `BreathPacer`, `ResonanceEngine`, `HRDownPacer`, `StressOnsetDetector`, `BreathingView`, `BreathTonePlayer`, `BiofeedbackController`, `BiofeedbackPrefs`, `AppModel.buzz(loops:)`, `WatchBreatheView` |

### 0.2 `edge-main/` (Protocol, BLE State Machine, SQLite Substrate & Analytics)
| Domain | File Path | Primary Symbols |
|---|---|---|
| GATT & Band Profiles | `edge-main/packages/openstrap_protocol/lib/src/band.dart` | `BandProfile`, `GattProfile`, `GattProfile.gen4`, `GattProfile.gen5`, `FrameLayout` |
| Framing & CRCs | `edge-main/packages/openstrap_protocol/lib/src/framing.dart` | `crc8`, `crc16Modbus`, `crc32`, `pad4`, `frameCommand`, `frameCommandFor`, `unwrapFrameFor`, `FrameAccumulator` |
| Packet & Event Enums | `edge-main/packages/openstrap_protocol/lib/src/constants.dart` | `PacketType`, `MetadataType`, `Cmd`, `EventId`, `AlarmStatus`, `HapticsTermination`, `FirmwareEventId` |
| Command Builders | `edge-main/packages/openstrap_protocol/lib/src/commands.dart` | `dangerousCmds`, `kGen5R22EnableFlags`, `Gen5ConfigFlag`, `cmdSetConfigGen5`, `buildSetClockPayload`, `buildHistoryResultOk`, `buildHistoryResultFail`, `cmdEnterHighFreqSync`, `cmdExitHighFreqSync`, `alarmRev1Payload`, `cmdSetAlarmGen5`, `cmdDisableAlarmGen5`, `initPackets` |
| Gen4 Historical Decoders | `edge-main/packages/openstrap_protocol/lib/src/records.dart` | `R24`, `parseR24`, `FirmwareAwareR24Decoder`, `kMinRrMs`, `kMaxRrMs`, `kMaxRrPerRecord` |
| Gen5 Historical Decoders | `edge-main/packages/openstrap_protocol/lib/src/gen5_records.dart` | `Gen5HistoricalHeader`, `Gen5HistorySample`, `Gen5OpticalBuffer`, `Gen5ImuBuffer`, `Gen5ResearchRecord`, `Gen5PpgWaveform`, `parseGen5Historical`, `kGen5SkinTempUnavailableRaw` |
| MG Labrador ECG | `edge-main/packages/openstrap_protocol/lib/src/labrador.dart` | `LabradorR17`, `LabradorR16Raw`, `LabradorResult`, `cmdSelectWrist`, `cmdToggleLabradorDataGeneration`, `cmdToggleLabradorFiltered`, `cmdToggleLabradorRawSave` |
| Control & Live Decoders | `edge-main/packages/openstrap_protocol/lib/src/control.dart`<br>`edge-main/packages/openstrap_protocol/lib/src/live.dart` | `parseCommandResponse`, `HelloInfo`, `Gen5HelloInfo`, `parseEvent`, `parseMetadata`, `parseRealtimeHr`, `parseRealtimeHrV2`, `parseR10Lite`, `frameAccel`, `frameAccelGen5Live`, `frameAccelForBand`, `decodeR10Imu` |
| BLE State Machine | `edge-main/lib/ble/ble_engine.dart`<br>`edge-main/lib/ble/ble_state.dart`<br>`edge-main/lib/sync/sync_policy.dart` | `BleEngine`, `DrainController`, `BurstStats`, `BleConnState`, `SeqAllocator`, `RecordGate`, `TrimAckPolicy`, `BurstTrimGuard`, `FrameRoutePolicy`, `AckRetryPolicy`, `ChunkFailureLedger`, `DeriveDebouncer`, `ClockPolicy`, `BackfillPolicy`, `BackfillContinuation`, `BandPromptPolicy`, `StuckStrapDetector`, `NoDurableProgressEscalation` |
| SQLite Schema & Activity Store | `edge-main/lib/data/db.dart`<br>`edge-main/lib/data/activity_store.dart`<br>`edge-main/lib/data/live_coverage_policy.dart`<br>`edge-main/lib/data/step_calibration.dart` | `LocalDb` (`schemaVersion = 62`), `commitSyncBatch`, `pruneDecodedBeforeRecTs`, `ActivityStore` (`activity_suggestions`, `workout_suggestions`, `sleep_nap`), `deriveLiveCoverageWindow`, `resolveDaySteps`, `StepCalibrationProfile`, `estimateStepCalibration`, `applyStepCalibration` |
| Compute Coordinator & Substrate | `edge-main/lib/compute/substrate.dart`<br>`edge-main/lib/compute/derive_prepare.dart`<br>`edge-main/lib/compute/onehz_pipeline.dart`<br>`edge-main/lib/compute/crossday_pipeline.dart`<br>`edge-main/lib/compute/derivation_engine.dart`<br>`edge-main/lib/compute/nap_edits.dart`<br>`edge-main/lib/compute/hr_max.dart`<br>`edge-main/lib/compute/step_cadence.dart` | `Substrate`, `beatTimesMs`, `monotonizeBeatAxis`, `calendarDays`, `counterDeltasFromSubstrate`, `prepareDerivationPayload`, `deriveDayBundle`, `skinTempAmbientR`, `skinTempIllnessEligible`, `headlineReadinessScalar`, `buildCrossDayBundle`, `_lutealFlags`, `DerivationEngine`, `kAlgoVersion`, `_BaselineHistoryCache`, `_computeWorkouts`, `_attachNaps`, `NapEdit`, `applyNapEdits`, `dropOversizedNaps`, `overnightSettled`, `pinnableNight`, `nextFrozenHeadline`, `wakeDayEnergy`, `applyDayActivity`, `estimatedMaxHr`, `trainingZones`, `cadenceSpmForMinutes` |
| Analytics Foundations | `edge-main/packages/openstrap_analytics/lib/src/onehz/util.dart`<br>`.../foundations/rr_correction.dart`<br>`.../foundations/rr_correction_kernel.dart`<br>`.../foundations/baseline.dart`<br>`.../foundations/ewma_baselines.dart` | `mad`, `robustZ`, `RobustScale`, `sampleCadenceSeconds`, `lombScargle`, `correctRr`, `classifyBeat`, `isRecoveryBeat`, `splineMid`, `RrCapWindow`, `robustBaseline`, `dispersionBelowQuantum`, `mdc`, `Baselines`, `MetricCfg` |
| HRV & Respiration Math | `edge-main/packages/openstrap_analytics/lib/src/onehz/clinical/hrv_time.dart`<br>`.../clinical/rmssd_gate.dart`<br>`.../clinical/hrv_freq.dart`<br>`.../clinical/nocturnal.dart`<br>`.../clinical/stress_si.dart`<br>`.../respiration/resp_rate.dart` | `sleepSessionRmssdDetail`, `nocturnalRmssd`, `hrvTime`, `rrCoverage`, `nnDiffAcf1`, `nnDiffNoiseShare`, `NoiseShareSums`, `steadyBreathingFrom`, `hrvFreq`, `nocturnalRhr`, `hrDip`, `baevskyStressIndex`, `rsaRespRate`, `rsaCeilingHz` |
| Sleep & Nap Math | `edge-main/packages/openstrap_analytics/lib/src/onehz/sleep/van_hees.dart`<br>`.../sleep/advanced_stager.dart`<br>`.../sleep/cardio_stager.dart`<br>`.../sleep/stager.dart`<br>`.../sleep/segment.dart`<br>`.../sleep/band_offset.dart`<br>`.../sleep/hr_fallback.dart`<br>`.../sleep/cycles.dart`<br>`.../sleep/nap.dart` | `zAngle`, `immobilityMask`, `vanHeesSleepWindow`, `AdvancedSleepStager`, `cardioStager`, `cardioEpochFeatures`, `classifyCardioEpochs`, `SleepUserProfile`, `websterRescoreCardio`, `consolidateSleepStages`, `segmentSleep`, `habitualMidsleepSecFromHistory`, `stageIntervals`, `bandTrimmedOffsetSec`, `hrLedSleepWindow`, `detectSleepCycles`, `detectNaps`, `NapWindow`, `SleepWindowSpan` |
| Readiness & Wellness Math | `edge-main/packages/openstrap_analytics/lib/src/onehz/wellness/readiness_composite.dart`<br>`.../clinical/readiness_lnrmssd.dart`<br>`.../wellness/temp_circadian.dart`<br>`.../wellness/temp_health.dart` | `readinessComposite`, `hrvInput`, `rhrInput`, `respInput`, `tempInput`, `combineReadinessZ`, `calibratedReadinessScore`, `readinessLnRmssd`, `nightlySkinTemp`, `TempFlag`, `TempIllnessDay`, `tempIllnessFlag`, `tempIllnessMinBaseline` |
| Strain, Zones, Auto-Workout, Kcal & Steps | `edge-main/packages/openstrap_analytics/lib/src/onehz/clinical/load_trimp.dart`<br>`.../workout/auto_detect.dart`<br>`.../workout/hr_zones.dart`<br>`.../workout/observed_max_hr.dart`<br>`.../workout/calories.dart`<br>`.../motion/steps.dart` | `banisterTrimp`, `StrainScorer.banisterY`, `dailyQuietWakingHrr`, `personalQuietWakingHrr`, `NetTrimp`, `netTrimpAboveQuiet`, `strainFromNetTrimp`, `strainScoreFromSeries`, `strainCurveFromSeries`, `ctlAtlTsb`, `AutoWorkoutDetector`, `autoDetectWorkouts`, `DetectedWorkout`, `HeartRateZones`, `sessionHrCeiling`, `Calories.dailyEnergy`, `Calories.metFromCadenceSpm`, `pedometer`, `StepParams` |
| Breathing, Coherence, Alertness & GPS VO2max | `edge-main/lib/stress/breath_phases.dart`<br>`edge-main/lib/stress/session_effect.dart`<br>`edge-main/lib/state/breathing_controller.dart`<br>`edge-main/lib/ui2/screens/calm_breathing.dart`<br>`edge-main/lib/ui2/screens/wellness_screen.dart`<br>`edge-main/lib/data/local_repository_impl.dart`<br>`edge-main/packages/openstrap_analytics/lib/src/onehz/clinical/cardiac_coherence.dart`<br>`.../human/alertness_forecast.dart`<br>`.../clinical/vo2max.dart` | `BreathPattern`, `kBreathPatterns`, `phaseAt`, `intervalPattern`, `BreathingController`, `CalmBreathing`, `kPaceSweepRates`, `sweepWinner`, `agreedPace`, `breathingEffect`, `kBreathingEffectPairs`, `cardiacCoherence`, `alertnessForecast`, `vo2maxSubmaxEstimate`, `LocalRepositoryImpl._submaxVo2maxFromSplits` |

---

## Part 1: Apple CoreBluetooth Transport Layer (`noop`)

### 1.1 Target Configuration, Entitlements & Background Modes
Defined in `noop-main/project.yml` (`Strand` macOS target & `NOOPiOS` iOS target) and `noop-main/Strand/BLE/BLEManager.swift`:

1. **iOS `Info.plist` Keys (`NOOPiOS`):**
   - `UIBackgroundModes`:
     - `bluetooth-central` — keeps BLE notifications, background strap prompts (`0x60` `HIGH_FREQ_SYNC_PROMPT`), and standing `central.connect` wakes alive across suspension/jettison.
     - `processing` — permits `BGProcessingTaskRequest` (`$(PRODUCT_BUNDLE_IDENTIFIER).rescore`) so multi-minute post-offload analytics derivation finishes even if iOS suspends the short `bluetooth-central` wake.
     - `fetch` — permits `BGAppRefreshTaskRequest`.
     - `location` — outdoor workout GPS route capture while screen-off.
   - `NSBluetoothAlwaysUsageDescription` — mandatory TCC prompt string.
2. **macOS Entitlements (`Strand.entitlements`):**
   - `com.apple.security.app-sandbox = true`
   - `com.apple.security.device.bluetooth = true`
3. **Central Manager Initialization (`BLEManager.init`, `BLEManager.swift`):**
   - Restoration identifier constant: `static let restoreID = "com.openwhoop.ble.central"`.
   - On **iOS**: `CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionRestoreIdentifierKey: BLEManager.restoreID])`.
   - On **macOS**: `CBCentralManager(delegate: self, queue: .main)` (state restoration is iOS-only).
   - **SQLite Lock Guard on Locked iPhone Reboot:** Do **not** open SQLite synchronously inside `init`. Defer `bootstrapStore()` until `centralManagerDidUpdateState` reaches `.poweredOn` (or retry on periodic ticks if `SQLITE_IOERR` / `SQLITE_CANTOPEN` occurs under iOS file data protection before first unlock).

### 1.2 GATT Service & Characteristic Topology
Combine `BLEManager.swift` UUIDs with `edge`'s mandatory 16-bit SIG member scan UUID (`edge-main/packages/openstrap_protocol/lib/src/band.dart`, `edge-main/lib/ble/ble_engine.dart`):

| Generation | Role | UUID | Properties | Transport Rules |
|---|---|---|---|---|
| **Gen4 (WHOOP 4.0 "Harvard")** | Primary Service | `61080001-8d6d-82b8-614a-1c8cb0f8dcc6` | Advertised / Primary | Scan filter for `.whoop4`. |
| Gen4 | `cmdTo` | `61080002-8d6d-82b8-614a-1c8cb0f8dcc6` | `.write` (with response) | Host $\to$ strap framed commands; first `.withResponse` write triggers OS SMP Just-Works pairing. |
| Gen4 | `cmdFrom` | `61080003-8d6d-82b8-614a-1c8cb0f8dcc6` | `.notify` | Strap $\to$ host `0x24` command responses. Must confirm `isNotifying == true` before issuing alarm/clock queries (`cmdNotifyConfirmedActive`). |
| Gen4 | `events` | `61080004-8d6d-82b8-614a-1c8cb0f8dcc6` | `.notify` | Strap $\to$ host `0x30` events & `0x31` metadata. |
| Gen4 | `data` | `61080005-8d6d-82b8-614a-1c8cb0f8dcc6` | `.notify` | Fragmented `0x2F` historical data, `0x28`/`0x2B`/`0x33` live streams, `0x31` metadata, `0x32` console logs. |
| Gen4 | `memfault` | `61080007-8d6d-82b8-614a-1c8cb0f8dcc6` | `.notify` (optional) | Diagnostic fault chunks. |
| **Gen5 (WHOOP 5.0 "Goose" / MG "Maverick")** | Primary Service | `fd4b0001-cce1-4033-93ce-002d5875f58a` | Primary | Full 128-bit Puffin service UUID. |
| **Gen5 (Mandatory Scan Fix)** | **16-bit SIG UUID** | **`FD4B`** (`0000fd4b-0000-1000-8000-00805f9b34fb`) | **Advertised** | **Required from `edge` (`GattProfile.gen5.advertisedServiceShort`):** Gen5 advertisements overflow the 31-byte legacy PDU and advertise 16-bit `0xFD4B`; scanning only `fd4b0001-…` misses Gen5 straps. Always pass `[fd4b0001-…, FD4B]` when scanning for Gen5. |
| Gen5 | `cmdTo` | `fd4b0002-cce1-4033-93ce-002d5875f58a` | `.write` (with response) | Host $\to$ strap Gen5-framed commands (`0x91` `GET_HELLO`, `0x16`, `0x17`, etc.). |
| Gen5 | `cmdFrom` | `fd4b0003-cce1-4033-93ce-002d5875f58a` | `.notify` | Encrypted notify; subscribe **after** encryption/bond (`CBATTError.insufficientAuthentication` if unbonded). |
| Gen5 | `events` | `fd4b0004-cce1-4033-93ce-002d5875f58a` | `.notify` | Encrypted notify (`0x30`, `0x31`, `0x35..0x37`). |
| Gen5 | `data` | `fd4b0005-cce1-4033-93ce-002d5875f58a` | `.notify` | Encrypted notify (`0x2F`, `0x28`, `0x2B`, `0x31`, `0x32`). |
| Gen5 | `memfault` | `fd4b0007-cce1-4033-93ce-002d5875f58a` | `.notify` (optional) | Encrypted notify. |
| **Auxiliary Standard GATT** *(Fallback Only)* | Heart Rate / DIS | `180D`/`2A37`, `180A` (`2A24..2A29`) | `.notify` / `.read` | Subscribe `2A37` only as unbonded/marginal-radio live-HR fallback (`MarginalRadioDetector.tripped` or `HelloSuppressionStore.suppressed`); **never** use `2A19` or DIS to gate MG ECG—`Gen5HelloInfo.isMaverick` (`0x91`) is the sole MG hardware authority. |

### 1.3 Connection Discovery, State Restoration & Standing-Connect Lifecycle
Implement the exact 5-tier connection cascade from `BLEManager.connectCore(model:)` (`noop-main/Strand/BLE/BLEManager.swift`):

1. **User vs System Entry Split (`connect` vs `connectFromSystem`):**
   - `connect(model:)` (explicit UI tap) resets `bondGiveUp`, clears `autoReconnectPausedForBondLoop`, sets `helloRetryRequested = true` (one fresh handshake attempt even if suppressed), and calls `connectCore`.
   - `connectFromSystem(model:)` (`poweredOn`, state restoration, foreground salvage probe) checks `whoopConnectAllowed(_:)` and **never** resets `bondGiveUp` or `HelloSuppressionStore`.
2. **5-Step Target Resolution inside `connectCore(model:)`:**
   - **Step A (Already Held):** If `peripheral?.state == .connected` and `isPreferredPeripheral(p)`, keep link and refresh service/characteristic subscriptions.
   - **Step B (OS-Connected Retrieval across Both Families):** Call `central.retrieveConnectedPeripherals(withServices: [customService, whoop5Service, CBUUID(string: "FD4B")])` (never include generic `180D`/`180F` or CoreBluetooth will grab AirPods/Watches). If `preferredPeripheralUUID != nil`, call `central.cancelPeripheralConnection(other)` on non-matching WHOOPs. For the matching peripheral, **still call `central.connect(p, options: nil)`** rather than assuming `state.connected = true`—on Apple platforms an OS-wide LE link held by another app reads `.connected` while our `CBCentralManager` has no session yet.
   - **Step C (Pinned Targeted Connect):** If `preferredPeripheralUUID` is set, call `central.retrievePeripherals(withIdentifiers: [preferred]).first` and issue `central.connect(p, options: nil)` directly (no scan).
   - **Step D (iOS Background Targeted Connect):** When `UIApplication.shared.applicationState != .active`, iOS throttles background BLE scans severely. Retrieve `lastConnectedPeripheralUUID` (`UserDefaults` key `"ble.lastConnectedPeripheralUUID"`) via `retrievePeripherals(withIdentifiers:)` and call `central.connect(p, options: nil)`.
   - **Step E (Foreground Service Scan with 8 s Family Rotation):** Call `central.scanForPeripherals(withServices: scanServices, options: nil)` and schedule `scanFallbackWorkItem` at `scanFallbackDelaySeconds = 8.0 s` to rotate between `.whoop4` (`[61080001-…]`) and `.whoop5mg` (`[fd4b0001-…, FD4B]`), persisting whichever family actually responds.
3. **iOS `willRestoreState` Zombie-Subscription Fix (`restoreNeedsResubscribe`):**
   - When `centralManager(_:willRestoreState:)` hands back a `CBPeripheral` already in `.connected` state, CoreBluetooth reports `characteristic.isNotifying == true` on `61080003/4/5` (`fd4b0003/4/5`), yet notification delivery is dead.
   - Set `restoreNeedsResubscribe = true`. During characteristic setup, force an explicit `p.setNotifyValue(false, for: c)` followed by `p.setNotifyValue(true, for: c)` so `didUpdateNotificationStateFor` fires fresh and re-opens the ATT notification pipe.
4. **Standing-Connect Passive Reconnect Regime (`BLEManager.scheduleReconnect`, `#1413`):**
   - Never rely on `DispatchQueue.main.asyncAfter` exponential timers after an involuntary disconnect: in a backgrounded iOS app, the disconnect delegate wakes the process for ~1–2 s and suspends before a 3 s timer can fire, leaving **zero** pending CoreBluetooth requests for the rest of the night.
   - Instead, hand off on the **first** involuntary disconnect to `issueStandingConnect()`:
     - `ReconnectStep.reconnectStep(secondsSinceStandingConnect:)`:
       - If `secondsSinceStandingConnect == nil` or `>= standingConnectFastFailureS` (`2.0 s`), return `.standingConnect` immediately (`central.connect(p, options: nil)`—timeout-free, zero radio write, iOS hardware controller wakes the app upon next strap advertisement).
       - Only if the standing connect failed in `< 2.0 s` (proving the app is awake and hot-looping), return `.standingConnectAfter(delay: 30.0 - since)` (`standingConnectRetryFloor = 30.0 s`).

### 1.4 CoreBluetooth Bond, Handshake & Radio Fault State Machines
Implement these pure value-type guards around `CBPeripheralDelegate`:

1. **Locale-Proof Auth Refusal Classifier (`BLEManager.isInsufficientAuthError`):**
   - Check ATT error codes first: `(error as? CBATTError)?.code` in `{.insufficientEncryption (15), .insufficientAuthentication (5), .insufficientAuthorization (8)}` (plus `edge`'s `isLinkAuthRefusal` code `137`), with lowercase English substring `"encryption"` / `"authentication"` only as fallback.
2. **Gen4 & Gen5 Bond Proof (`Whoop4BondAck` & `ClientHelloOutcome`):**
   - CoreBluetooth exposes **no** `CBPeripheral.bondState` API. Encryption is proven per connection by a `.withResponse` write completion on the command characteristic:
     - **Gen4 (`Whoop4BondAck.classify`):** Triggered by confirmed write on `61080002-…`. Distinguishes `.firstBond`, `.reprove` (when macOS/iOS Bluetooth power-cycled without firing `didDisconnectPeripheral`, leaving `didBond == true` and `encryptedBond == false` on the same peripheral), and `.alreadyProven`.
     - **Gen5 (`ClientHelloOutcome.classify`):** `fd4b0002-…` carries both `GET_HELLO (0x91)` and later commands. Record `clientHelloWriteAt = Date()` when sending `0x91`. Only treat `didWriteValueFor` as `.firstBond`/`.reprove` when **both** `characteristic.uuid == fd4b0002-…` **and** `clientHelloWriteAt != nil` (`helloOutstanding == true`). Log `unverifiedBondTimingLine` if `elapsedMs < 8 ms` (`minPlausibleAttRoundTripMs`).
3. **Bond Refusal Give-Up & Hello Suppression (`BondRefusalGiveUp` & `HelloSuppression.swift`):**
   - **Active Auth Refusal (`authRefusal == true`):** After `giveUpThreshold = 5` consecutive refusals, pause active scanning (`autoReconnectPausedForBondLoop = true`), park **one** passive standing connect (`standingConnectWhilePausedIfDue`, 10-min refresh floor `bondLoopSalvageFloorSeconds = 600 s`), and run at most one `salvageProbeIfBondLoopPaused` on `UIApplication.didBecomeActiveNotification` per 10 min (`edge` also auto-clears after `BondRefusalGiveUp.cooldown = 30 min`).
   - **Unanswered Gen5 Handshake (`helloUnacked == true`, SMP `Pairing Not Supported`):** After `unansweredGiveUpThreshold = 3` drops where `0x91` received no callback before disconnect, latch `HelloSuppressionStore` (`UserDefaults` key `"noop.helloUnanswered.<lowercased-cb-uuid>"`) so automatic reconnects skip `0x91` rather than dropping the link every 3.15 s (`userInitiated` `connect()` still grants 1 retry).
4. **Post-Bond Timeout Loop (`PostBondTimeoutLoopDetector`) & Marginal Radio (`MarginalRadioDetector` / `FrameCorruptionDetector`):**
   - `PostBondTimeoutLoopDetector(tripThreshold: 2, quickTimeoutWindow: 8.0 s)`: 2 consecutive encrypted bonds that disconnect with timeout (`CBError.connectionTimeout`) within `8 s` $\to$ surface forget-and-re-pair guide.
   - `MarginalRadioDetector(tripThreshold: 2, quickTimeoutWindow: 20.0 s)` + `edge`'s `FrameCorruptionDetector(windowSize: 50, rateThreshold: 0.20, minSamples: 20)`: if arming high-rate Gen4 `R10/R11` causes 2 timeouts within `20 s` or $\ge 20\%$ CRC corruption over $\ge 20$ frames, skip `0x3F` (`sendR10R11Realtime`) and fall back to low-bandwidth HR.

---

## Part 2: Corrected `edge` BLE State Machine, Wire Protocol, Byte-Offset Decoders & SQLite Substrate

### 2.1 Mandatory Corrections Over `noop`'s Protocol Implementation

Any port **must** enforce these four wire-level fixes from `edge-main/packages/openstrap_protocol` and `edge-main/lib/ble/ble_engine.dart`:

1. **Fix #1 — `0x78` (`SET_FF_VALUE` / Opcode `120`) `'2'` Disable Bug (`commands.dart`: `cmdSetConfigGen5`, `kGen5R22EnableFlags`):**
   - **Wire Truth:** WHOOP Gen5 feature flags use ASCII `'1'` (`0x31`) = **ENABLE** and ASCII `'2'` (`0x32`) = **DISABLE** (`'0'` / `0x30` is unset/rejected). `noop` sent `'2'` in a truncated 41-byte payload across 16 flags, actively **disabling** `enable_r22_packets` and `hr_ch_switching` in strap NVM.
   - **Exact 65-Byte Payload (`cmdSetConfigGen5`):**
     - `body[0] = 0x01` (revision)
     - `body[1..33]` = 32-byte ASCII flag name, NUL-padded (`0x00`)
     - `body[33..65]` = 32-byte ASCII flag value (`0x31` or `0x32` at `body[33]`, remaining 31 bytes `0x00`)
   - **Exact 8-Flag R22 Unlock Sequence (`kGen5R22EnableFlags`, opt-in only):**
     1. `"enable_r22_packets"` $\to$ `'1'` (`0x31`)
     2. `"enable_r22_v2_packets"` $\to$ `'1'` (`0x31`)
     3. `"enable_r22_v3_packets"` $\to$ `'1'` (`0x31`)
     4. `"enable_r22_v4_packets"` $\to$ `'1'` (`0x31`)
     5. `"enable_r22_v5_packets"` $\to$ `'1'` (`0x31`)
     6. `"enable_r22_v6_packets"` $\to$ `'1'` (`0x31`)
     7. `"enable_r22_v8_packets"` $\to$ `'1'` (`0x31`)
     8. `"disable_pip_r26_packets"` $\to$ **`'2'` (`0x32`)** *(double-negative: `'2'` disables the suppressor so `v26` PIP PPG packets flow; rollback flips `'1' \leftrightarrow '2'` on all 8 flags).*

2. **Fix #2 — `BATTERY_LEVEL` (`0x30`, Event ID `3`) Charging Offset & `EXTENDED_BATTERY_INFORMATION` (`63`) (`control.dart`: `parseEvent`):**
   - **Envelope (`0x30`):** `inner[0] = 0x30`, `seq = inner[1]`, `eid = u16@inner[2:4]`, `ts = u32@inner[4:8]`, `subsec = u16@inner[8:10]`, `bodyLen = u16@inner[10:12]`, `body = inner[12 : 12 + bodyLen]`.
   - **Event `3` (`BATTERY_LEVEL`, `body.length >= 12`):**
     - `body[0]` (`inner[12]`) = revision (`2`)
     - `battery_pct` = `round(u32@body[1:5] / 10.0, 1)` (`inner[13:17]`), valid iff `0.0 <= pct <= 100.0` (note: `GET_BATTERY_LEVEL` `0x24` reply on Gen5 is direct `u8` percent at `inner[5]`, whereas Gen4 `0x24` reply is `u16@inner[5:7] / 10.0`—do not conflate with Event `3`).
     - `battery_mv` = `u32@body[5:9]` (`inner[17:21]`), valid iff `2500 <= mv <= 4500`.
     - **`charging` = `body[9] != 0` (`inner[21]`, i.e., Gen4 `frame[25]` / Gen5 `frame[29]`).** (`noop` read `body[10]` / `inner[22]`, which is permanently `0x00`.)
   - **Event `63` (`EXTENDED_BATTERY_INFORMATION`, `ble_engine.dart` `_persistEvent`):**
     - `body[0] == 1` (Gen4, `body.length >= 13`) $\to$ `charge_units = u16@body[11:13]`
     - `body[0] == 3` (Gen5, `body.length >= 11`) $\to$ `charge_units = u16@body[9:11]`

3. **Fix #3 — Sub-Second `ts_subsec` Decode & Beat Timestamp Reconstruction (`records.dart`, `gen5_records.dart`, `lib/compute/substrate.dart`):**
   - Decode `tsSubsec = u16@inner[11:13]` (`1/32768 s` RTC crystal ticks, valid `0..32767`; `>= 32768` treated as absent) on **both** Gen4 `R24`/`v12` (`frame[15:17]`) and Gen5 `Gen5HistoricalHeader` (`frame[19:21]`), persisting to `decoded_onehz.ts_subsec`.
   - Reconstruct per-beat epoch milliseconds via `beatTimesMs(recTs, tsSubsec, rrIntervalsMs)` (`edge-main/lib/compute/substrate.dart`):
     $$\text{anchorMs} = \text{recTs} \times 1000 + \left\lfloor \frac{\text{tsSubsec} \times 1000}{32768} \right\rfloor$$
     Let the record's plausible beats ($250 \le \text{rr}_k \le 2400\text{ ms}$) be $b_0, \dots, b_{m-1}$ in wire order. The **last** beat $b_{m-1}$ ends at $\text{anchorMs}$; earlier beats walk backward:
     $$t_{m-1} = \text{anchorMs}, \qquad t_{j} = t_{j+1} - \text{round}(b_{j+1}) \quad (j = m-2 \dots 0)$$
     Persist $t_j$ to `decoded_rr.beat_ts_ms` (and `recTs * 1000` to `decoded_rr.rr_ts_ms`). If `tsSubsec == null`, `beat_ts_ms` is `NULL` and readers coalesce `COALESCE(beat_ts_ms, rr_ts_ms)`.
   - On read into `Substrate`, pass the sorted-record beat time array through `monotonizeBeatAxis(rrTsMs)`:
     $$\text{for } i = 1 \dots N-1:\quad \text{if } \text{rrTsMs}[i] < \text{rrTsMs}[i-1] \implies \text{rrTsMs}[i] = \text{rrTsMs}[i-1]$$
     *(Preserves true beat interval order while preventing record-seam anchor inversions from breaking binary-searched HRV windows.)*

4. **Fix #4 — Atomic Pre-ACK Commit, Gen5 `expectedPacketCount` Validation & Negative `0x17` ACK (`ble_engine.dart`, `ble_state.dart`, `commands.dart`):**
   - Never send `0x17` (`HISTORICAL_DATA_RESULT`) unconditionally.
   - **Burst Accounting (`BurstStats` + `FrameRoutePolicy`, `ble_engine.dart`, `ble_state.dart`):**
     - Between `METADATA HISTORY_START` (`0x31` sub `1`) and `METADATA HISTORY_END` (`0x31` sub `2`), route `0x31` metadata and `0x2F` data frames through **one serialized FIFO queue**. Non-data frames that the strap includes in its burst counter—`0x30` (`event`), `0x32` (`consoleLogs`), and Puffin `0x35`, `0x36`, `0x37`—are processed inline for immediacy **and** enqueue a count token at their exact arrival position (`FrameRoute.immediateAndCount`) so `BurstStats.totalTrafficPacketCount` is never reordered across `START`/`END` boundaries.
   - **Gen5 Packet-Count Gate (`BandProfile.gen5.burstCountGateEnforced == true`):**
     - Read `expectedPacketCount = u32@inner[9:13]` and verbatim 8-byte `token = inner[13:21]` (`batchId = u32@inner[17:21]`) from `HISTORY_END`.
     - Let $\text{actual} = \text{BurstStats.totalTrafficPacketCount} + \text{droppedThisBurst}$ (valid traffic frames received in this burst).
     - Slack rule: $\text{slack} = (\text{consecutiveFailedValidations} \ge 3) \ ? \ 2 : 0$.
     - **Pass iff:** $\text{expectedPacketCount} - \text{slack} \le \text{actual}$.
     - **On Shortfall (`!pass`):** Durable-commit whatever valid rows arrived (`INSERT OR REPLACE`), increment `consecutiveFailedValidations`, evaluate `TrimAckVerdict.blockedBurstShortfall`, and transmit **Negative ACK** `buildHistoryResultFail(seq, profile: .gen5)` $\to$ inner `[0x23, seq, 0x17, 0x00, 0x00]` (Gen4 fail shape: `[0x23, seq, 0x17, 0x00]`). The strap **retains** the flash pages and re-delivers the burst.
   - **Pre-ACK Durable Commit (`TrimAckPolicy.evaluate`):**
     - Check `TrimAckPolicy` **before** and **after** `await LocalDb.commitSyncBatch(...)` (which runs inside a single SQLite transaction under `PRAGMA synchronous = FULL` and returns only after `fsync`):
       1. `sessionCurrent == false` $\to$ `blockedStaleSession` (abort; never write old token to new link).
       2. `BurstTrimGuard.discarded == true` (idle watchdog fired) $\to$ `blockedDiscardedBurst` (abort; never trim an abandoned chunk).
       3. `commitDurable == false` $\to$ `blockedCommitFailed` (abort).
       4. `!hadDurableRows && droppedThisBurst > 0` (unless `droppedBelowFloorThisBurst == droppedThisBurst` and all were saved to `raw_archive_frames`) $\to$ `blockedNoDurableProgress` (refuse trim; escalate via `NoDurableProgressEscalation`: after 3 refusals $\to$ `SET_CLOCK` + reconnect; after 3 failed remedies $\to$ surface fault + exponential backoff up to $2^6$).
       5. Only on `TrimAckVerdict.send`: transmit `buildHistoryResultOk(seq, token8B)` $\to$ inner `[0x23, seq, 0x17, 0x01, ...token[0..7]]`, retrying up to `AckRetryPolicy(maxAttempts: 3, baseDelay: 200 ms)` (linear `200 ms, 400 ms, 600 ms`). Track per-token failures in `ChunkFailureLedger(quarantineThreshold: 3)`.

---

### 2.2 Wire Framing, Padding & CRCs (`framing.dart`, `band.dart`)

All multi-byte integers are **little-endian**. `inner` is `[pktType, seq, ...body]`, padded with `0x00` bytes to a 4-byte boundary: `innerPadded = pad4(inner)` (`pad = (4 - inner.length % 4) % 4`).

1. **CRC Primitives (`edge-main/packages/openstrap_protocol/lib/src/framing.dart`):**
   - **`crc8(bytes)`** (SMBus): width 8, poly `0x07`, init `0x00`, non-reflected, xorOut `0x00`.
   - **`crc16Modbus(bytes)`**: width 16, poly `0xA001` (reflected `0x8005`), init `0xFFFF`,xorOut `0x0000`.
   - **`crc32(bytes)`**: standard IEEE 802.3 / zlib reflected poly `0xEDB88320`, init `0xFFFFFFFF`, xorOut `0xFFFFFFFF`.
2. **Gen4 Frame (`FrameLayout.gen4`, 4-Byte Header):**
   - `declared = innerPadded.length + 4` (`u16` LE). Total wire length $= 4 + \text{declared}$ (`maxDeclaredLen = 4096`).
   - `frame[0] = 0xAA` (SOF)
   - `frame[1..3] = u16(declared)` LE
   - `frame[3] = crc8(frame[1..3])`
   - `frame[4 .. 4 + innerPadded.length] = innerPadded`
   - `frame[end-4 .. end] = u32(crc32(innerPadded))` LE
3. **Gen5 Frame (`FrameLayout.gen5`, 8-Byte Header):**
   - `declared = innerPadded.length + 4` (`u16` LE). Total wire length $= 8 + \text{declared}$ (`maxDeclaredLen = 3072`).
   - `frame[0] = 0xAA` (SOF)
   - `frame[1] = 0x01` (framing revision; verify `== 0x01` on rx)
   - `frame[2..4] = u16(declared)` LE
   - `frame[4..6]` = direction: **`[0x00, 0x01]`** host $\to$ strap; **`[0x01, 0x00]`** strap $\to$ host
   - `frame[6..8] = u16(crc16Modbus(frame[0..6]))` LE
   - `frame[8 .. 8 + innerPadded.length] = innerPadded`
   - `frame[end-4 .. end] = u32(crc32(innerPadded))` LE
4. **BLE Notification Reassembly (`FrameAccumulator`, `framing.dart`):**
   - Maintain a per-characteristic byte buffer (`data` `0005` fragments large `0x2F`/`0x2B` frames across multiple ATT notifications; `cmdFrom` `0003` and `events` `0004` each get their own accumulator).
   - Scan for `0xAA`. Validate header CRC (`crc8` on Gen4; `rev == 0x01` + `crc16Modbus` on Gen5) and `4 <= declared <= maxDeclaredLen`. If header check fails, advance by **1 byte** (a `0xAA` inside corrupt noise must not skip a real SOF behind it) and feed `FrameCorruptionDetector.feed(false)`. If buffer holds `< headerSize + declared` bytes, wait for next notification. Verify trailing `crc32`; if valid, emit `innerPadded` and advance by `headerSize + declared`.

---

### 2.3 BLE Connection, Bootstrap, Drain & Keepalive State Machine (`ble_engine.dart`, `ble_state.dart`, `sync_policy.dart`)

1. **Single Listening Mode (`BleConnState`):**
   - Phases: `idle` $\to$ `scanning` $\to$ `connecting` $\to$ `discovering` $\to$ `subscribing` $\to$ `settingUp` $\to$ **`listening`** (`reconnecting`, `error`). Once in `listening`, historical `0x2F` drains and live `0x28`/`0x2B`/`0x33` streams share the same persistent subscriptions with no disconnect/mode-flip.
2. **Sequence Number Discipline (`SeqAllocator`, `ble_state.dart`):**
   - Bootstrap commands use `seq = 0..4`.
   - Sync/Offload ACKs (`nextSync()`) use **`0x05..0xFF`**, wrapping to `0x05`.
   - Live/Control commands (`nextLive()`) use **`0xA0..0xFF`**, wrapping to `0xA0` (never colliding with sync ACKs).
3. **Exact Post-Subscribe Bootstrap Sequences (`ble_engine.dart`):**
   - **Gen4 Bootstrap:**
     1. Subscribe `61080003` (`cmdFrom`), `61080004` (`events`), `61080005` (`data`), optional `61080007` (`memfault`).
     2. Send `GET_CLOCK (0x0B, [])` (confirmed write forces encryption if needed) + `GET_BATTERY_LEVEL (0x1A, [])`.
     3. On `clock_epoch` (or timeout): check `ClockPolicy.phoneClockSuspect(deviceClock, wallNow)` (`deviceClock >= 1700000000 && deviceClock > wallNow + 86400`). If suspect and `< suspectGraceSeconds` (`12 h`), **defer** `SET_CLOCK` and history drain so valid strap flash is not gate-dropped/trimmed against a bad phone clock. Otherwise, if `ClockPolicy.shouldSetClock` (`|wall - device| > 86400` or `device < 1700000000`), send 8-byte `SET_CLOCK (0x0A)`.
     4. Send `initPackets`: `GET_HELLO_HARVARD (0x23, [0x00])`, `GET_ADVERTISING_NAME_HARVARD (0x4C, [0x00])`, `GET_DATA_RANGE (0x22, [0x00])`, `GET_ALARM_TIME (0x43, [0x01])`, and `SEND_HISTORICAL_DATA (0x16, [0x00])`.
   - **Gen5 Bootstrap:**
     1. Subscribe `fd4b0003`, `fd4b0004`, `fd4b0005`, optional `fd4b0007`.
     2. Send mandatory **`GET_HELLO (0x91, [0x01])`**. Require `cmd_status == 1` and 104-byte `Gen5HelloInfo` (`body.length >= 104`). Extract `serial`, `firmwareVersion`, `batteryPct`, `charging`, `wristOn`, `tsSecondsOrNull` (primary Gen5 RTC read), and `isMaverick` (`helloRevision == 1 && opticalDiscriminator < 38` $\implies$ WHOOP MG). Flag `isDataLockedFirmware` if `firmwareVersion.startsWith("50.43.")`.
     3. Evaluate `ClockPolicy` against `hello.tsSecondsOrNull` (or `GET_CLOCK (0x0B, [])`); send 8-byte `SET_CLOCK (0x0A)` only when needed (`0x92` `setClockMaverick` is **never** sent—rejected on firmware `50.35.2.0`).
     4. Send `GET_CUSTOM_ADVERTISING_NAME (0x8D, [0x01])`; if `hello.charging == true`, send `GET_BATTERY_PACK_INFO (0x97, [0x01])`.
     5. *(Optional, user-confirmed only)* Send 8-flag `0x78` R22 unlock sequence.
     6. Send **`GET_DATA_RANGE (0x22, [])`** (persists ring telemetry to `band_backlog` and sets `[sessionOldestUnix, sessionNewestUnix]` on `RecordGate`).
     7. Send **`SEND_HISTORICAL_DATA (0x16, [])`** (rate-floored by `kHistoricalSendFloorSeconds = 5 s`).
4. **Historical Offload Watchdogs & Auto-Continuation (`sync_policy.dart`, `ble_state.dart`):**
   - **First-Start Watchdog:** `kHistoryFirstStartTimeoutSeconds = 10 s` from `0x16` write to first `HISTORY_START`/`HISTORY_COMPLETE` (Gen4: any history frame). On expiry: send `ABORT_HISTORICAL_TRANSMITS (0x14, [0x00])`, wait `kHistoricalAbortRetryDelaySeconds = 3 s`, retry once (`kHistoryNoStartRetriesPerSession = 1`).
   - **Mid-Burst Idle Watchdog:** `kBackfillIdleTimeoutSeconds = 60 s` without offload progress $\to$ call `BurstTrimGuard.discardOpenChunk()` (poisons any late `HISTORY_END` until next `HISTORY_START`), drop uncommitted buffer, send `0x14`, wait `3 s`, retry.
   - **Stop Condition (`DrainStopEvaluator`):** Offload completes **only** on `METADATA HISTORY_COMPLETE` (`0x31` sub `3`), link loss, or `600 s` safety cap—never abort early because `rec_ts` approached wall-now.
   - **Auto-Continue (`BackfillContinuation.shouldAutoContinue`):** After `HISTORY_COMPLETE` or idle-cap, immediately re-issue `0x16` (up to `defaultMaxAutoContinueSeconds = 600 s`, `defaultMaxAutoContinues = 6` unproductive rounds) when connected, `lastTrimAdvanced == true`, and `(strapNewestTs - RecordGate.frontierTs > 300 s || rowsPersistedThisSession > 0)`.
5. **Periodic Backfill, iOS Background Band Prompts & Keepalive (`sync_policy.dart`):**
   - **Periodic Backfill (`BackfillPolicy`):** `periodicFloorSeconds = 900 s` (`15 min`, `30 s` slack), `eventFloorSeconds = 90 s` (on strap `0x30` event / foreground), exponential empty-sync backoff $2^{k-2}$ capped at $4\times$ after `emptyBackoffThreshold = 3` empty syncs.
   - **iOS Background Prompt (`BandPromptPolicy`):** When iOS enters background, turn **off** continuous 1 Hz live HR (`0x03 [0]`) to save ~86,400 app wakes/day, and send `ENTER_HIGH_FREQ_SYNC (0x60)` with `intervalSeconds = 900 s`, `duration = 7200 s` (`2 h` lease, renewed past halfway; smart-wake window overrides with `intervalSeconds = 61 s`—Gen5 rejects $\le 60\text{ s}$). Each `HIGH_FREQ_SYNC_PROMPT` (`EventId = 96`) wakes iOS via `bluetooth-central` and runs one flash drain.
   - **Keepalive & Liveness Fuse:** Every `kKeepAliveIntervalSeconds = 30 s` while awake: send `LINK_VALID (0x01, [0x00])` (10 s foreground / 60 s idle), force `GET_BATTERY_LEVEL (0x1A)` after `kNoStreamPollSilenceSeconds = 45 s` of rx silence, re-verify RTC every `kRtcReverifyIntervalSeconds = 21,600 s` (`6 h`), and tear down/reconnect if `livenessSilence >= kLivenessFuseSeconds` (`120 s`). On app resume, apply `resumeLinkAction` (`trust` if `<30 s` live / `<90 s` no-stream; `probe` if quiet without stream; `reconnect` if live stream went silent).
6. **Live Sync Progress Telemetry (`SyncProgressState`, published to UI on every burst & every 25 decoded records):**
   Expose an observable `@Published var syncProgress: SyncProgressState` on `BleEngine` / `DrainController`:
   - `isSyncing: Bool` — `true` from `SEND_HISTORICAL_DATA (0x16)` until `METADATA HISTORY_COMPLETE (0x31 sub 3)` (including across `BackfillContinuation` auto-continue rounds).
   - `windowStartTs: Int64?` — set at drain start to `max(RecordGate.frontierTs, bandBacklog.rangeOldest)` (the oldest unsynced timestamp on the strap).
   - `windowEndTs: Int64?` — set at drain start to `bandBacklog.rangeNewest` (the newest timestamp sitting on the strap).
   - `syncedUpToTs: Int64?` — updated continuously as each valid `0x2F` record (`R24`/`v12`/`v18`) is decoded (`max(syncedUpToTs, record.tsEpoch)`), and durably locked on every `commitSyncBatch` + `0x17` ACK.
   - `recordsSyncedThisSession: Int` — running count of valid `0x2F` records persisted in the current sync session.
   - `burstPacketsReceived: Int` & `burstPacketsExpected: Int?` — live packet counter within the active `HISTORY_START`..`HISTORY_END` burst.
   - **Computed Progress Fraction (`0.0 ... 1.0`):**
     $$\text{progress} = \begin{cases} \text{clamp}\!\left(\dfrac{\text{syncedUpToTs} - \text{windowStartTs}}{\max(1,\ \text{windowEndTs} - \text{windowStartTs})},\ 0.0,\ 1.0\right) & \text{if } \text{windowStartTs} < \text{windowEndTs} \\ 1.0 & \text{otherwise} \end{cases}$$
   - **Human-Readable Status String:**
     - While `isSyncing == true` and `syncedUpToTs != nil`: `"Syncing · Up to \(formatLocalTime(syncedUpToTs)) (\(Int(progress * 100))%)"` (e.g., `"Syncing · Up to 27 Nov, 02:45 PM (74%)"`).
     - While `isSyncing == true` and `syncedUpToTs == nil`: `"Checking strap flash backlog…"`
     - When idle (`isSyncing == false`) and `RecordGate.frontierTs > 0`: `"Synced up to \(formatLocalTime(frontierTs))"` (plus `"· \(remainingHours)h pending on strap"` if `rangeNewest - frontierTs > 300`).
     
---

### 2.4 Complete Command Opcode Catalog (`PacketType.command = 0x23`)
Source: `edge-main/packages/openstrap_protocol/lib/src/constants.dart` & `commands.dart`. Inner frame is `[0x23, seq, opcode, ...payload]`:

| Opcode | Name | Gen4 Payload | Gen5 Payload | Usage / Safety Gate |
|---|---|---|---|---|
| `0x01` (1) | `linkValid` | `[0x00]` | `[0x00]` | Keepalive heartbeat. |
| `0x03` (3) | `toggleRealtimeHr` | `[0\|1]` | `[0\|1]` | Live `0x28` HR/RR stream on/off. |
| `0x0A` (10) | `setClock` | `<u32 sec><u16 subsec><0,0>` (8B) | `<u32 sec><u16 subsec><0,0>` (8B) | Shared RTC set (`subsec = (ms * 32768) ~/ 1000`). |
| `0x0B` (11) | `getClock` | `[]` | `[]` | Shared RTC read. |
| `0x13` (19) | `runHapticPatternMaverick` | — | `[0x01, 47, 152, 0×8, loop]` | Gen5 manual haptic buzz. |
| `0x14` (20) | `abortHistoricalTransmits` | `[0x00]` | `[0x00]` | Watchdog recovery abort. |
| `0x16` (22) | `sendHistoricalData` | `[0x00]` | `[]` (pads to 4B inner) | Starts `0x2F` flash drain (5 s floor). |
| `0x17` (23) | `historicalDataResult` | OK: `[0x01, 8B token]`<br>Fail: `[0x00]` | OK: `[0x01, 8B token]`<br>Fail: `[0x00, 0x00]` | **Flash trim ACK** (post-commit only) / NACK. |
| `0x1A` (26) | `getBatteryLevel` | `[]` | `[]` | Live battery poll (`u16/10` Gen4, `u8` Gen5). |
| `0x22` (34) | `getDataRange` | `[0x00]` | `[]` | Reads flash `[oldest, newest]` + page ring metrics. |
| `0x23` (35) | `getHelloHarvard` | `[0x00]` | — | Gen4 serial/battery/commit hello. |
| `0x3F` (63) | `sendR10R11Realtime` | `[0\|1]` | — | Gen4 high-rate live `0x2B` `R10` stream. |
| `0x42` (66) | `setAlarmTime` | `[0x01, u32 sec, u16 sub, u16 0]` (9B) | `[0x04, id=1, u32 sec, u16 sub, 12B haptics, 0]` (21B) | Arms wake alarm in **strap RTC frame** (`wallEpoch - ClockRef.driftSec`). |
| `0x43` (67) | `getAlarmTime` | `[0x01]` | `[0x04, id=1]` | Reads armed alarm epoch & active state. |
| `0x44` (68) | `runAlarm` | `[0x01]` | — | Gen4 test alarm buzz. |
| `0x45` (69) | `disableAlarm` | `[0x01]` | `[0x02, 0xFF\|id]` | Disarms wake alarm. |
| `0x4C` / `0x4D` | `get/setAdvNameHarvard` | `[0x00]` / `[0x01, len, ascii, u32 0]` | — | Gen4 BLE name read/write. |
| `0x4F` (79) | `runHapticsPattern` | `[pattern, 0, 0, 0, 0]` | — | Gen4 haptic buzz. |
| `0x60` / `0x61` | `enter/exitHighFreqSync` | `[0x02, u16 intSec, u16 durSec]` / `[]` | `[0x02, u16 intSec, u16 durSec]` / `[]` | Gen5 requires `intSec > 60` and `durSec < 28800`. |
| `0x6A` (106) | `toggleImuMode` | `[0\|1]` | `[0x01, 0\|1]` | Foreground 100 Hz live IMU (`0x33` Gen4 / `0x2B R21` Gen5) for pedometer. |
| `0x6B` / `0x6C` | `enable/toggleOptical` | `[0x01, 0\|1]` / `[0x01, 0x00]` | **DO NOT AUTO-SEND** on Gen5 | Gen5 `0x6B` is persistent flash optical save. |
| `0x78` (120) | `setFfValue` | — | `[0x01, name:32B, val:32B]` (65B) | Explicit user opt-in (`allowDangerous: true`) for 8 R22 flags. |
| `0x7B..0x7D`, `0x8B` | `Labrador` MG ECG | — | `[0x01, arg]` | **Maverick-only** (`hello.isMaverick`): `0x7B` wrist `1\|2`, `0x7C` `1=stop\|2=start\|3=restart`, `0x7D` raw save `0\|1`, `0x8B` filtered `0\|1`. |
| `0x8D` / `0x8C` | `get/setCustomAdvName` | — | `[0x01]` / `[0x01, len, ascii, u32 0]` | Gen5 BLE name read/write. |
| `0x91` (145) | `getHello` | — | `[0x01]` | Mandatory Gen5 bootstrap hello. |
| `0x97` (151) | `getBatteryPackInfo` | — | `[0x01]` | Gen5 battery pack telemetry when `charging == true`. |
| **Hard-Blocked (`dangerousCmds`)** | Never auto-sent (`commands.dart`) | `0x0E`, `0x0F` (`forgetBonds`), `0x19` (`forceTrim`), `0x1D` (`reboot`), `0x20` (`powerCycle`), `0x21` (`setReadPointer`), `0x24..0x26`, `0x53`, `0x77`, `0x78`, `0x8A`, `0x8E..0x90`, `0x92`, `0x94`, `0x95`, `0x99`, `0x9A` | Blocked in `BleEngine._sendCmd` unless an explicit, user-gated token authorizes (`0x78` R22 or `FirmwareFlashController`). |

---

### 2.5 Byte-Exact Record, Stream & Control Decoders

All offsets below list **`inner[k]`** (after unwrapping header/CRC) and **frame-absolute** (`Gen4 = k + 4`, `Gen5 = k + 8`). Multi-byte types: `u16`/`i16`/`u32`/`i32`/`f32` IEEE-754 little-endian. Wire RR plausibility gate: `kMinRrMs = 200`, `kMaxRrMs = 2500` (`records.dart`).

#### A. Gen4 Historical `0x2F` (`records.dart`: `parseR24`, `FirmwareAwareR24Decoder`; `control.dart`: `parseR10Lite`)
Shared Gen4 `0x2F` prefix: `pkt = inner[0] (0x2F)`, `histVersion = inner[1]`, `hdrFlags = inner[2]`, `counter = u32@inner[3:7]` (`frame[7:11]`), `tsEpoch = u32@inner[7:11]` (`frame[11:15]`), `tsSubsec = u16@inner[11:13]` (`frame[15:17]`, valid `< 32768`).

1. **`histVersion == 24` or `12` (`R24`, Trusted Layout):**
   - Length handling (`FirmwareAwareR24Decoder`): canonical `inner.length >= 89`; 88-byte `v12` records are zero-padded by 1 byte to `89`; truncated firmware variants down to `inner.length >= 72` zero-pad missing tail fields.
   - `hr = inner[17]` (`frame[21]`) $\to$ substrate gates `[25, 230]`, `0`/out-of-range stored as `NULL` in `decoded_onehz.hr` (record still kept).
   - `rrCount = inner[18]` (`frame[22]`, reject if `> 4`).
   - `rrIntervalsMs`: up to `rrCount` `i16` values at `inner[19:21]`, `inner[21:23]`, `inner[23:25]`, `inner[25:27]` (`frame[23..31]`), keeping `200 <= v <= 2500`.
   - `ppgGreen = u16@inner[29:31]` (`frame[33:35]`).
   - `accelG = [f32@inner[36:40], f32@inner[40:44], f32@inner[44:48]]` (`frame[40..52]`, 3-axis gravity vector in $g$).
   - `spo2RedRaw = u16@inner[64:66]` (`frame[68:70]`), `spo2IrRaw = u16@inner[66:68]` (`frame[70:72]`). *(Persisted raw; SpO2 derivation is permanently refused because `ir - red` is a fixed session offset.)*
   - `skinTempRaw = u16@inner[68:70]` (`frame[72:74]`) $\to$ `decoded_onehz.skin_temp_raw` (`0` $\to$ `NULL`).
   - `ambientRaw = u16@inner[70:72]` (`frame[74:76]`) $\to$ `decoded_onehz.ambient_raw` (`0` $\to$ `NULL`).
2. **`histVersion == 7, 9, 18` on Gen4 (Plausibility-Gated Legacy Revisions):**
   - `accelG` at `inner[36/40/44]` accepted iff finite and $0.5 \le \sqrt{x^2+y^2+z^2} \le 1.8\text{ g}$.
   - `hr` offset is revision-specific: `v7` $\to$ `inner[27]`, `v9` $\to$ `inner[17]`, `v18` $\to$ `inner[14]`, accepted iff `25 <= hr <= 230`.
   - **Suppress** RR, SpO2, skin-temp, and ambient (unconfirmed offsets on these revisions).
3. **`histVersion == 25` on Gen4 (~24 Hz PPG Burst, `inner.length >= 75`):**
   - **Refuse from `decoded_onehz`!** Archive raw bytes in `raw_archive_frames` (`reason = 'undecodable_rec_v25'`). Writing `v25` to `decoded_onehz` would overwrite the same second's `v24` HR/RR with `hr = NULL` and bogus pseudo-gravity.
4. **`histVersion == 10` on Gen4 (`parseR10Lite`, `inner.length >= 685`):**
   - `counter = u32@inner[3:7]`, `tsEpoch = u32@inner[7:11]`, `hr = inner[17]` $\to$ `samples` table (`hr`), `rrCount = inner[18]` (up to `kMaxRrPerRecord = 8` `i16` slots at `inner[19..35]`, `200..2500 ms`) $\to$ `decoded_rr`.

#### B. Gen5 Historical `0x2F` (`gen5_records.dart`: `parseGen5Historical` & `labrador.dart`: `LabradorR16Raw`)
Shared 13-byte `Gen5HistoricalHeader` (`inner[0:13]`, `frame[8:21]`):
- `inner[0] == 0x2F`, `version = inner[1]` (`frame[9]`), `flags = inner[2]` (`frame[10]`, bit 7: `1` = 25 Hz optical, `0` = 50 Hz optical), `recordIndex = u32@inner[3:7]` (`frame[11:15]`), `unix = u32@inner[7:11]` (`frame[15:19]`), `tsSubsec = u16@inner[11:13]` (`frame[19:21]`, `< 32768`). Body starts at `inner[13]` (`body[b] = inner[13 + b] = frame[21 + b]`).

1. **`version == 18` (`Gen5HistorySample`, `inner.length >= 109`, nominal `112`):**
   - `heartRate`: `u8@inner[14]` (`body[1]`, `frame[22]`) — gated `25..230`, else `NULL` in `decoded_onehz.hr` (record still kept!).
   - `rrCount`: `u8@inner[15]` (`body[2]`, `frame[23]`, max `4`); `rrIntervalsMs`: `4 × i16@inner[16..24]` (`frame[24..32]`, `200..2500 ms`) $\to$ `decoded_rr` with `beat_ts_ms`.
   - `cardiacFlags`: `u8@inner[25]`, `hrQualityFlags`: `u8@inner[28]`, `heartRateAlt`: `u8@inner[29]` (`frame[37]`, `25..230` $\to$ `hr_alt`), `rrPacked`: `u16@inner[30:32]`, `cardiacStatusRaw`: `u8@inner[32]`.
   - `dynamicAccelerationG`: `f32@inner[33:37]` (`frame[41:45]`, gated finite `0.0 <= v <= 16.0 g`) $\to$ `dyn_accel_g`.
   - `gravityG`: `3 × f32@inner[37:41], [41:45], [45:49]` (`frame[45..57]`, each gated `[-16, +16] g`) $\to$ `ax, ay, az`.
   - `stepMotionCounter`: `u16@inner[49:51]` (`frame[57:59]`) $\to$ `step_count` (cumulative `u16` modulo `65536`).
   - `stepCadence`: `u8@inner[51]` (`frame[59]`) $\to$ `step_cadence`.
   - `activityClass`: `u8@inner[55]` (`frame[63]`, gated `{0, 1, 2}`) $\to$ `activity_class`.
   - `tempAux1C`: `i16@inner[61:63] / 10.0` (`frame[69:71]`, signed, stored **unconditionally**) $\to$ `temp_ch2_c`.
   - `tempAux2C`: `i16@inner[63:65] / 10.0` (`frame[71:73]`, signed, stored **unconditionally**) $\to$ `temp_ch3_c`.
   - `skinTempC`: **`i16@inner[65:67] / 100.0`** (`frame[73:75]`, **signed `i16`**; if raw `== -5000` (`kGen5SkinTempUnavailableRaw`) or outside `[-40, 60] °C`, store `NULL` in `skin_temp_c` without dropping `temp_ch2_c`/`temp_ch3_c`).
   - `statusWord/1/2`: `u16@inner[67:69], [69:71], [71:73]`.
   - `sleepStateByte`: `u8@inner[73]` (`frame[81]`) $\to$ `band_sleep_state = (inner[73] >> 4) & 0x03` (`0`=wake, `1`=still, `2`=sleep, `3`=up).
   - `spo2CandidateRaw`: `u8@inner[74]` (not persisted to `decoded_onehz`), `pdMeanB/A`: `u8@inner[98/99]`, `psnrB/A`: `i8@inner[100/101]`.
   - `signalQualityLogVariance`: `f32@inner[105:109]` (`frame[113:117]`) $\to$ `signal_quality_logvar`.
2. **Gen5 Deep Buffers (`v20`, `v21`, `v22`, `v26`) & MG Raw ECG (`r16`):**
   - `version == 20` (`Gen5OpticalBuffer`, `inner.length == 2128`): `sampleRateHz = u16@inner[15:17]`, 5 × 422B blocks at `inner[18..2128]` (count + LED/TIA metadata + 2 × 50 sign-extended 20-bit `i32` PPG samples) $\to$ archive frame in `raw_archive_frames` (`undecodable_rec_v20`).
   - `version == 21` (`Gen5ImuBuffer`, `inner.length == 1232`, `countA = u16@16` in `1..100`, `countB = u16@622` in `1..100`): `accelX/Y/Z` `100 × i16 / 4096.0 g` at `inner[20 / 220 / 420]`, `gyroX/Y/Z` `100 × i16 * 2000.0 / 32768.0 dps` at `inner[632 / 832 / 1032]` $\to$ on `0x2F`, archive to `raw_archive_frames` (`undecodable_rec_v21`); on live `0x2B`, feed 100 Hz pedometer $\to$ `live_coverage`.
   - `version == 22` (`Gen5ResearchRecord`, `inner.length == 176`, `tag = inner[13]` in `1..6`): optical deltas (`1..5`), `pipRecordUnix` (`tag == 5`), or 3 × 25 `i16` accel (`tag == 6`) $\to$ archive to `raw_archive_frames` (`undecodable_rec_v22`).
   - `version == 26` (`Gen5PpgWaveform`, `inner.length == 76`): `pipStateCounter = u16@13`, `firstSampleAdc = i32@15`, 24 saturated `i16` deltas `@19..67`, `accelDeltaG = f32@67`, `channelStateWord = u16@71`, `primaryFlags = u8@73`, `morphology = u8@74` $\to$ archive to `raw_archive_frames` (`undecodable_rec_v26`).
   - `version == 16` (`LabradorR16Raw`, `inner.length >= 13`): `sequence = u32@3`, `strapSeconds = u32@7`, `subseconds = u16@11` $\to$ commit full `inner` hex to `ecg_raw_packet`.

#### C. Live Streams (`0x28`, `0x2B`, `0x33`) & Control Responses (`0x24`, `0x31`)
1. **`0x28` (`realtimeData`, RAM-only per Invariant 14):**
   - `parseRealtimeHr`: `ts = u32@inner[2:6]`, `subsec = u16@inner[6:8]`, `hr = inner[8]` (`1..250`), `rrCount = inner[9]` (**must cap `0 < rrCount <= 4`** so `wearing`/`location` are never read as RR!), `rrMs = u16@inner[10, 12, 14, 16]` (`200..2500 ms`), `wearing = inner[18] == 1` (`parseRealtimeHrV2` rev `2` adds `locationRaw = inner[19]`).
2. **`0x33` (`realtimeImuStream`, Gen4 100 Hz IMU, `inner.length >= 84`):**
   - `frameAccel`: `ts = u32@inner[4:8]`, `idx = u16@inner[14:16]`, 10 samples of `(x, y, z)` as `i16 / 4096.0 g` at `inner[24..44]`, `inner[44..64]`, `inner[64..84]`. Feeds `pedometer` $\to$ `live_coverage` (RAM-only raw bytes).
3. **`0x2B` (`realtimeRawData`):**
   - `inner[1] == 10` (Gen4 `R10`): `parseR10Lite` + `decodeR10Imu` (`accel` at `inner[85 / 285 / 485]` `/ 4096.0 g`, `gyro` at `inner[688 / 888 / 1088]`) $\to$ live HR/RR + fallback pedometer $\to$ `live_coverage`.
   - `isGen5ImuBuffer(inner)` (Gen5 `R21`, `1232 B`): `frameAccelGen5Live` $\to$ 100 Hz pedometer $\to$ `live_coverage`.
   - `inner[1] == 17` (MG `LabradorR17`, `inner.length >= 26`): `sequence = u32@3`, `strapSeconds = u32@7`, `subseconds = u16@11`, `quality = inner[13]`, `flags = inner[14]`, `result = inner[15]`, `s2State = inner[16]`, `progress = inner[17]`, `unreadable = inner[18]`, `averageHr = inner[19]`, `liveHr = inner[20]`, `variabilityRaw = u16@21`, `sampleCount = u16@24` (`<= 100`), `samples = sampleCount × i16@26..` (µV at 100 Hz) $\to$ persisted to `ecg_reading` + `ecg_reading_packet`.
4. **`0x24` (`commandResponse`, `control.dart`):**
   - Header: `inner[0] = 0x24`, `seq = inner[1]`, `opcode = inner[2]`, `req_seq = inner[3]`, `cmd_status = inner[4]` (`0`=fail, `1`=ok, `2`=deferred, `3`=unimplemented), `body = inner[5..]`.
   - **`0x91` (`getHello`, Gen5, require `cmd_status == 1` & `body.length >= 104`):** `helloRevision = body[0]`, `batteryPct = u32@body[1:5] <= 1000 ? round(u32/10, 1) : null`, `charging = (body[5] & 1) != 0`, `tsSeconds = u32@body[6:10]`, `tsSubseconds = u32@body[10:14]`, `serial = cstr(body[14:25])`, `commitHex = body[25:49]`, `cpuHex = body[49:79]`, `hardwareFamily = u32@body[79:83]`, `pcbaRevision = u32@body[83:87]`, `opticalDiscriminator = u32@body[87:91]` (`48..85` = WHOOP 5.0, `< 38` with `rev == 1` = WHOOP MG), `fw = body[91].body[92].body[93].u32@body[94:98]`, `sigproc = body[98..101]`, `hrBroadcast = body[101] != 0`, `wristOn = body[102] == 1`, `errorByte = i8@body[103]`.
   - **`0x22` (`getDataRange`, require `body[0] == 1` & `cmd_status == 1` on Gen5, `body.length >= 61`):** `writePage = u32@body[9:13]`, `trimPage = u32@body[13:17]`, `wrapCount = u32@body[17:21]`, `capacity = u32@body[21:25]`, `usedRecords = u32@body[25:29]`, `freeRecords = u32@body[29:33]`, `rangeOldest = u32@body[33:37]`, `rangeNewest = u32@body[57:61]` $\to$ `band_backlog`.
   - **`0x0B` (`getClock`):** `clock_epoch = u32@body[0:4]` (`inner[5:9]`; on `0x93` `getClockGen5`, `u32@body[1:5]`).
5. **`0x31` (`metadata`, `parseMetadata`):**
   - `sub = inner[2]` (`1 = HISTORY_START`, `2 = HISTORY_END`, `3 = HISTORY_COMPLETE`), `strapClockEpoch = u32@inner[3:7]`, `strapClockSubsec = u16@inner[7:9]`, `expectedPacketCount = u32@inner[9:13]`, `token = inner[13:21]` (8 bytes echoed verbatim in `0x17`).

---

### 2.6 SQLite Schema & Persistence Contract (`edge-main/lib/data/db.dart`)

Open SQLite in WAL mode (`rawQuery('PRAGMA journal_mode=WAL')`—never `execute` on Darwin). Run `commitSyncBatch` inside one transaction with `PRAGMA synchronous = FULL` around historical offloads.

```sql
-- 1. 1 Hz Biometric Ledger (INSERT OR REPLACE — newest wins; device_id '' = primary WHOOP)
CREATE TABLE IF NOT EXISTS decoded_onehz (
  device_id TEXT NOT NULL DEFAULT '',
  ts_ms INTEGER NOT NULL DEFAULT 0,          -- rec_ts * 1000
  rec_ts INTEGER NOT NULL,                   -- UTC epoch seconds
  counter INTEGER NOT NULL,                  -- u32 strap record index
  hr INTEGER,                                -- bpm [25..230]; NULL when 0/off-skin/invalid
  ax REAL, ay REAL, az REAL,                 -- 3-axis gravity/accel (g); NULL when absent
  spo2_red_raw INTEGER, spo2_ir_raw INTEGER, -- Gen4 raw u16 optics
  skin_temp_raw INTEGER,                     -- Gen4 raw u16 thermistor ADC (>0, NULL if 0)
  ambient_raw INTEGER,                       -- Gen4 raw u16 ambient (>0, NULL if 0)
  step_count INTEGER,                        -- Gen5 u16 cumulative step counter
  step_cadence INTEGER,                      -- Gen5 u8 spm
  activity_class INTEGER,                    -- Gen5 u8 {0,1,2}
  skin_temp_c REAL,                          -- Gen5 signed i16/100 °C (-50.00 -> NULL)
  hr_alt INTEGER,                            -- Gen5 u8 alt HR
  temp_ch2_c REAL, temp_ch3_c REAL,          -- Gen5 signed i16/10 °C (stored unconditionally)
  signal_quality_logvar REAL,                -- Gen5 f32
  dyn_accel_g REAL,                          -- Gen5 f32 [0..16 g]
  ts_subsec INTEGER,                         -- u16 1/32768 s crystal ticks [0..32767]
  band_sleep_state INTEGER,                  -- Gen5 u8 (byte73 >> 4) & 3: 0=wake,1=still,2=sleep,3=up
  device_family TEXT,                        -- 'gen4' | 'gen5'
  source TEXT,                               -- NULL for primary WHOOP
  dev_rmssd_ms REAL, dev_resp_brpm REAL,
  PRIMARY KEY (device_id, ts_ms)
);
CREATE INDEX IF NOT EXISTS idx_decoded_onehz_rec_ts ON decoded_onehz(rec_ts);

-- 2. Beat-to-Beat RR Intervals (Deleted & re-inserted atomically for every replaced (device_id, ts_ms))
CREATE TABLE IF NOT EXISTS decoded_rr (
  device_id TEXT NOT NULL DEFAULT '',
  ts_ms INTEGER NOT NULL DEFAULT 0,          -- rec_ts * 1000
  rec_ts INTEGER NOT NULL,
  beat_index INTEGER NOT NULL,               -- 0..3 (v24/v12/v18) or 0..7 (R10)
  rr_ts_ms INTEGER NOT NULL,                 -- rec_ts * 1000
  rr_ms INTEGER NOT NULL,                    -- wire-gated [200..2500 ms]
  beat_ts_ms INTEGER,                        -- reconstructed sub-second beat end ms
  device_family TEXT,
  source TEXT,
  PRIMARY KEY (device_id, ts_ms, beat_index)
);
CREATE INDEX IF NOT EXISTS idx_decoded_rr_rec_ts ON decoded_rr(rec_ts);

-- 3. Real Measured Step Windows (100 Hz Band IMU & Phone Pedometer)
CREATE TABLE IF NOT EXISTS live_coverage (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  start_ts INTEGER NOT NULL,                 -- epoch seconds (band clock base)
  end_ts INTEGER NOT NULL,                   -- epoch seconds (> start_ts)
  steps INTEGER NOT NULL,                    -- >= 0 (0 allowed for confirmed-still phone hours)
  day TEXT NOT NULL,                         -- LOCAL YYYY-MM-DD (dayLabelOf)
  source TEXT NOT NULL DEFAULT 'band',       -- 'band' | 'phone'
  device_id TEXT NOT NULL DEFAULT ''
);
CREATE INDEX IF NOT EXISTS idx_live_coverage_day ON live_coverage(day);

-- 4. Raw Archive (v20/v21/v22/v25/v26, unmapped revisions & gate-dropped frames)
CREATE TABLE IF NOT EXISTS raw_archive_frames (
  device_id TEXT NOT NULL DEFAULT '',
  hash BLOB NOT NULL,                        -- SHA-1 of raw frame bytes
  counter INTEGER,
  packet_type INTEGER NOT NULL,
  rec_ts INTEGER,
  captured_at INTEGER NOT NULL,
  reason TEXT NOT NULL,
  hex TEXT,
  frame BLOB,
  UNIQUE (device_id, hash)
);

-- 5. Events, Battery, Backlog, Sync Cursor, Derived Day Bundles & Trailing Baselines
CREATE TABLE IF NOT EXISTS band_events (
  device_id TEXT NOT NULL DEFAULT '',
  hex TEXT NOT NULL,
  event_id INTEGER NOT NULL,
  name TEXT NOT NULL,
  ts INTEGER NOT NULL,
  payload_json TEXT NOT NULL DEFAULT '{}',
  captured_at INTEGER NOT NULL,
  PRIMARY KEY (device_id, hex)
);

CREATE TABLE IF NOT EXISTS band_battery (
  device_id TEXT NOT NULL DEFAULT '',
  ts INTEGER NOT NULL,
  battery_pct REAL,
  charging INTEGER,
  wrist_on INTEGER,
  millivolts INTEGER,
  charge_units INTEGER,
  source TEXT NOT NULL,
  PRIMARY KEY (device_id, ts, source)
);

CREATE TABLE IF NOT EXISTS band_backlog (
  device_id TEXT NOT NULL DEFAULT '',
  ts INTEGER NOT NULL,
  written INTEGER, used INTEGER, capacity INTEGER,
  trim_page INTEGER, wrap_count INTEGER, free_records INTEGER,
  device_family TEXT,
  PRIMARY KEY (device_id, ts)
);

CREATE TABLE IF NOT EXISTS sync_cursor (
  key TEXT PRIMARY KEY,                      -- 'rec_ts_hw', 'counter_hw', 'decoded_pruned_before', etc.
  val INTEGER,
  text_val TEXT
);

CREATE TABLE IF NOT EXISTS day_result (
  day_id TEXT NOT NULL,                      -- LOCAL YYYY-MM-DD
  algo_version INTEGER NOT NULL,             -- kAlgoVersion (133)
  payload_json TEXT NOT NULL,
  finalized INTEGER NOT NULL DEFAULT 0,      -- 1 once dataEdge > endSec + 48h & !tonightPending
  partial INTEGER NOT NULL DEFAULT 0,
  source TEXT,                               -- 'band'
  device_family TEXT,
  computed_at INTEGER NOT NULL,
  PRIMARY KEY (day_id, algo_version)
);

CREATE TABLE IF NOT EXISTS metric_series (
  date TEXT NOT NULL,                        -- LOCAL YYYY-MM-DD
  key TEXT NOT NULL,                         -- 'ln_rmssd', 'rmssd', 'rhr', 'resp_rate', 'skin_temp_adc', 'quiet_hrr', 'readiness_z', 'hr_ceiling_bpm', 'dyn_p90', ...
  value REAL,
  PRIMARY KEY (date, key)                    -- INSERT OR REPLACE; delete row when re-derive abstains
);

CREATE TABLE IF NOT EXISTS baselines (
  key TEXT PRIMARY KEY,                      -- 'sleep_user_profile', 'frozen_readiness_pin', 'movement_floor', 'crossday_bundle', ...
  payload_json TEXT NOT NULL,
  updated_at INTEGER NOT NULL
);

-- 6. Activity Proposals & Nap Edits (ActivityStore — proposals never auto-write sessions or credit sleep)
CREATE TABLE IF NOT EXISTS workout_suggestions (
  id TEXT PRIMARY KEY,                       -- '<YYYY-MM-DD>:<start_ts>'
  date TEXT NOT NULL,
  start_ts INTEGER NOT NULL,
  end_ts INTEGER NOT NULL,
  avg_bpm INTEGER,
  peak_bpm INTEGER,
  duration_min INTEGER,
  sport TEXT,
  dismissed INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS activity_suggestions (
  id TEXT PRIMARY KEY,
  kind TEXT NOT NULL,                        -- 'workout' | 'nap'
  day_id TEXT NOT NULL,
  start_ts INTEGER NOT NULL,
  end_ts INTEGER NOT NULL,
  detection_start INTEGER NOT NULL,
  detection_end INTEGER NOT NULL,
  details_json TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'pending',    -- 'pending' | 'accepted' | 'discarded' | 'superseded'
  revision INTEGER NOT NULL DEFAULT 0,
  linked_id TEXT,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS activity_pending ON activity_suggestions(status, start_ts);

CREATE TABLE IF NOT EXISTS sleep_nap (
  day_id TEXT NOT NULL,                      -- LOCAL YYYY-MM-DD
  start_ts INTEGER NOT NULL,
  end_ts INTEGER NOT NULL,
  source TEXT NOT NULL,                      -- 'manual' | 'accepted' | 'rejected'
  payload_json TEXT,                         -- detector snapshot when accepted; NULL for manual
  created_at INTEGER NOT NULL,
  PRIMARY KEY (day_id, start_ts)
);
```

*(MG ECG tables `ecg_reading`, `ecg_reading_packet`, `ecg_raw_packet` and lossless cold-storage `substrate_archive` follow `edge-main/lib/data/db.dart` §1.1 verbatim.)*

**Hard Persistence Invariants (`edge-main/AGENTS.md` §3):**
- Replacing `(device_id, ts_ms)` in `decoded_onehz` **must** `DELETE FROM decoded_rr WHERE device_id = ? AND ts_ms = ?` before inserting the new record's beats in the **same** batch.
- Raw pruning (`rawRetentionDays = 5` days behind `dataEdge`, cut at local midnight) **never** prunes a day that is not yet finalized (`finalized == 1`, reached when `endSec + 48 h < dataNowSec` and `!tonightPending`), capped at `_maxRawHoldDays = 14` days. Compress pruned days into `substrate_archive` first.

---

## Part 3: Downstream Analytics Engines (`lib/compute` & `openstrap_analytics`)

All heavy analytics run off the UI thread (`Isolate.run` / Swift background actor). Every absent or insufficient input yields `null` / `Metric.absent` (`"—"`)—**never** impute a default, population constant, or fallback metric.

### 3.1 Substrate Gates & Calendar-Day Windowing (`substrate.dart`, `derive_prepare.dart`)

1. **Substrate Read-Time Plausibility Gates (`edge-main/lib/compute/substrate.dart`):**
   - **Heart Rate (`plausibleHrOrNull`):** `25 <= hr <= 230` bpm (`kMinPlausibleHr = 25`, `kMaxPlausibleHr = 230`); `NULL` or out-of-range maps to `0` ("off-skin / no usable HR this second").
   - **RR Intervals (`plausibleRrOrNull`):** `250.0 <= rrMs <= 2400.0` ms (`kMinPlausibleRrMs = 250`, `kMaxPlausibleRrMs = 2400`). Beat timestamps use `COALESCE(beat_ts_ms, rr_ts_ms)` followed by `monotonizeBeatAxis(rrTsMs)`.
   - **1 Hz Gravity/Accel (`accelPlausible`):** Let $m^2 = a_x^2 + a_y^2 + a_z^2$. Valid iff finite and $0 < m^2 \le 16.0\text{ g}^2$ (`kMaxSustainedAccelG = 4.0`). Exact `(0, 0, 0)` is **absent** (`valid = false`), **never** a still wrist (`(0,0,0)` has `zAngle = 0°` and would fake 100% immobility).
   - **Skin Temp Array (`derive_prepare.dart`):** Per day, populate `sleepSkinTemp` in one consistent sensor unit: Gen4 uses `skin_temp_raw` (integer ADC counts $> 0$), Gen5 uses `round(skin_temp_c * 100)` (integer centi-°C $> 0$). Never mix Gen4 and Gen5 units in one baseline (`LocalDb.familySeamKeys = {'skin_temp_adc'}`).
2. **Calendar-Day & Nocturnal Search Model (`calendarDays`, `substrate.dart`; `PreparedDerivationDay`, `derive_prepare.dart`):**
   - Each day `YYYY-MM-DD` (`localDateLabel`) spans `[dayStart, dayEnd)` from local midnight `DateTime(y, m, d)` to next local midnight `DateTime(y, m, d + 1)` (DST-exact; never `dayStart + 86400`).
   - **Nocturnal Search Slice:** `[dayStart - kNocturnalSearchLookbackSec, dayEnd)` where `kNocturnalSearchLookbackSec = 12 * 3600` (previous local **12:00 noon** through this day's **24:00 midnight**). A detected main sleep belongs to day `D` iff its **untrimmed** wake (`ownerSec = offsetSec + (bandOffsetTrimSec ?? 0)`) satisfies `dayStart <= ownerSec < dayEnd` (or user override targets `D`).
   - **Wake Span Exclusion (`_asleepAt`, `onehz_pipeline.dart`):** Day `D`'s waking series excludes **both**:
     1. This morning's sleep `[sleepOnsetSec, sleepOffsetSec)`, **and**
     2. **`tonightSleepOnsetSec`**: if day `D+1`'s main sleep started before `D`'s midnight (e.g., 22:30), all seconds `t >= tonightSleepOnsetSec` are asleep, not waking (excluded from Strain, TRIMP, HR zones, active calories, HR dip, active minutes, and naps). If `D+1` has not yet been staged, `tonightPending = true` prevents finalizing `D` until the next pass.
   - **Nap Slice:** `[dayStart, dayEnd + napBoundaryBufferSec)` (`napBoundaryBufferSec = 3 * 3600`) so naps straddling midnight are not bisected; `NapWindow.startsAtRecordEdge` (`napLeadingEdgeContiguitySec = 60 s`) prevents double-counting on `D+1`.

---

### 3.2 HRV & Nocturnal RHR Engine

All HRV, RHR, Respiration, and Baevsky Stress calculations run **strictly over the sleep-window substrate** (`sleepRrMs`, `sleepRrTsMs`, `sleepHr`, `sleepTsSec`).

#### 3.2.1 RR Artifact Correction (`correctRr`, `foundations/rr_correction.dart`, `rr_correction_kernel.dart`)
Implements Lipponen & Tarvainen (2019) beat classification + Peltola (2012) correction policy (`alpha = 5.2`, `windowBeats = 91`, `minThresholdMs = 100.0 ms`, `reanchorGapMs = 1000.0 ms`, `maxArtifactRun = kMaxArtifactRun = 32`):

1. **Gap-Aware Beat Clock (`_beatTimes`):**
   - Origin $= \text{rrTsMs}[0] - \text{rrMs}[0]$. For beat $i$: if $(\text{rrTsMs}[i] - \text{rrTsMs}[i-1]) - \text{rrMs}[i] > 1000\text{ ms}$ (sensor dropout) and $\text{anchored} > \text{cur}$, re-anchor $\text{cur} = \text{rrTsMs}[i] - \text{origin}$; else advance $\text{cur} \leftarrow \text{cur} + \text{rrMs}[i]$.
2. **Sliding Dispersion Thresholds (`_slidingThreshold`, `_slidingMedian`, $w = 91$, half-window $h = 45$):**
   - $dRR[0] = 0$, $dRR[i] = RR[i] - RR[i-1]$.
   - Quartile deviation on the **signed** window: $\text{QD}(W) = (Q_{75}(W) - Q_{25}(W)) / 2$, $\text{th}_1[i] = \max(5.2 \cdot \text{QD}(dRR_{i-45..i+45}), 100.0)$.
   - Leave-one-out local median $\text{med}[i] = \text{median}(RR_{i-45..i+45} \setminus \{RR[i]\})$.
   - Asymmetric median deviation:
     $$mRR[i] = \begin{cases} 2(RR[i] - \text{med}[i]) & \text{if } RR[i] < \text{med}[i] \\ RR[i] - \text{med}[i] & \text{otherwise} \end{cases}$$
   - $\text{th}_2[i] = \max(5.2 \cdot \text{QD}(mRR_{i-45..i+45}), 100.0)$.
3. **Beat Classification (`classifyBeat`) & Compensatory Demotion (`isRecoveryBeat`):**
   - If $RR[i] > 2000$ or $(|mRR[i]| > \text{th}_2[i] \land mRR[i] > 0)$: `missed` if $RR[i] > 1.5 \cdot \text{med}[i]$ else `longShort`.
   - Else if $RR[i] < 300$ or $(|mRR[i]| > \text{th}_2[i] \land mRR[i] < 0)$: `extra` if $RR[i] < 0.6 \cdot \text{med}[i]$ else `longShort`.
   - Else if $|dRR[i]| > \text{th}_1[i]$: `ectopic`. Else `normal`.
   - **Compensatory Pair Rule:** If beat $k$ is `ectopic`, beat $k-1$ is non-`normal`, $dRR[k] \cdot dRR[k-1] < 0$, $300 \le RR[k] \le 2000$, and $|RR[k] - \text{med}[k]| \le 0.20 \cdot \text{med}[k]$, demote beat $k$ back to `normal`.
4. **Capped Run Split & Correction Policy:**
   - Any contiguous artifact run $> 32$ beats (`kMaxArtifactRun`) becomes `BeatClass.gap` and splits the series into independent segments (`RrCapWindow.evaluate`).
   - **Isolated single artifact (`runLen == 1`):** Replace value via Catmull-Rom cubic spline (`splineMid`) at $t = 0.5$ using up to 2 surrounding `normal` beats on each side ($p_0, p_1$ left; $p_2, p_3$ right, duplicating $p_1$ or $p_2$ if only 1 neighbor exists):
     $$\widehat{NN} = 0.5 \left( 2p_1 + (-p_0 + p_2)(0.5) + (2p_0 - 5p_1 + 4p_2 - p_3)(0.25) + (-p_0 + 3p_1 - 3p_2 + p_3)(0.125) \right)$$
     Keep its real timestamp `tAll[i]`. If either side has no normal anchor, drop it.
   - **Multi-beat artifact run (`runLen >= 2`):** **Drop** all beats in the run (never interpolate across multi-beat runs); `tAll` preserves the elapsed wall gap so downstream successive differences know a seam occurred.
   - $\text{cleanFraction} = N_{\text{normal}} / N_{\text{input}}$, $\text{artifactFraction} = \text{clamp}(1 - \text{cleanFraction}, 0, 1)$.

#### 3.2.2 Overcount & Timing-Jitter Refusal Gates (`hrv_time.dart`, `rmssd_gate.dart`)
1. **RR Overcount Gate (`rrCoverage`, `hrv_time.dart`):**
   - Over sleep spans $\ge 600\text{ s}$ (`kRrCoverageMinSpanSec`): sum all plausible intervals $v \in [300, 2400]\text{ ms}$:
     $$\text{spanSec} = \frac{\max(\text{rrTsMs}) - \min(\text{rrTsMs}) + \text{firstPlausibleRrMs}}{1000}, \qquad \text{coverage} = \frac{\sum v / 1000}{\text{spanSec}}$$
   - If $\text{coverage} > 1.10$ (`kRrCoverageCeiling`, duplicated/interleaved beats), `overCounted == true` $\implies$ **refuse every RMSSD/pNN50/SDNN-window metric**.
2. **Lag-1 Autocorrelation & Spectral Jitter Gate (`nnDiffAcf1`, `nnDiffNoiseShare`):**
   - Pool contiguous successive-difference runs $\{d_{r,k}\}$ ($d_{r,k} = NN_i - NN_{i-1}$ only across seam-free adjacent beats). If total diffs $< 30$ (`_acf1MinDiffs`), `acf1 = null` (no gate). Otherwise, with grand mean $\bar{d}$:
     $$\text{ACF}_1 = \frac{\sum_r \sum_{k \ge 1} (d_{r,k-1} - \bar{d})(d_{r,k} - \bar{d})}{\sum_r \sum_{k \ge 0} (d_{r,k} - \bar{d})^2}$$
   - **Primary Gate:** Pure differenced white timing jitter has $\text{ACF}_1 = -0.5$. Floor is **`kNnDiffAcf1Floor = -0.35`**. If $\text{ACF}_1 \ge -0.35$, night passes.
   - **Slow-HR RSA Spectral Exemption (`nnDiffNoiseShare`, `rmssd_gate.dart`):** When $\text{ACF}_1 < -0.35$ (which can happen physiologically if resting HR is ~42 bpm and breathing is ~18 br/min $\implies 0.43\text{ cycles/beat}$), integrate each run back to RR levels, take 64-beat Hann-windowed Welch PSD (50% overlap, bins $k = 10 \dots 32$ covering $0.156\text{–}0.50\text{ cycles/beat}$). Require $\ge 20$ segments ($\ge 15$ power-effective segments $(\sum P_s)^2 / \sum P_s^2$), not on a coarse quantization lattice (`coarseLattice`), peak bin $< 31$ (not Nyquist alternation), `psd[32] <= 0.2 * psd[peak]`, and `psd[peak] >= 4.5 * median(band)`. Estimate white noise share:
     $$\text{noiseShare} = 1 - \frac{\text{vettedMsd} - 2 \cdot \text{floor}}{\max(\text{vettedMsd}, \text{allMsd})}$$
     Exempt iff $\text{noiseShare} < 0.70$ (`kNnDiffNoiseShareCeiling`), keeping only individual 5-min windows that clear on their own (`minSegments = 4`).
   - **Steady-Breathing Rescue (`_steadyBreathingWindows`, `steadyBreathingFrom`):** If still refused across $\ge 12$ windows, pool 128-beat Hann PSDs both on cycles/beat and rescaled by `meanRrMs[w] / median(meanRrMs)` onto Hz. If the Hz-aligned peak in `8–30 br/min` has prominence $\ge \max(2.5, 1.5 + 7/\sqrt{N_w})$ and $\ge 1.1\times$ the beat-axis prominence, publish the mean of the $\ge 6$ windows within $|\ln(f_w / f_0)| \le 0.15$ at floor confidence `0.30`.

#### 3.2.3 Canonical Nightly Headline HRV (`sleepSessionRmssdDetail`, `hrv_time.dart`)
**This is the sole estimator stored as `scalars.rmssd` and logged into `scalars.ln_rmssd = ln(rmssd)` for Recovery:**
1. Slice raw `sleepRrMs` / `sleepRrTsMs` to beats with `startSec <= round(rrTsMs[i]/1000) < endSec`, bucketed into consecutive **5-minute (`windowSec = 300 s`)** bins `idx = (tsSec - startSec) ~/ 300`.
2. Reject any bin whose beats bank `bankedMs > 1.10 * (winSec * 1000 + overhangMs)` (`overCountedWindows`).
3. Clean each bin via `_cleanWindowRuns`:
   - Keep `300 <= rr <= 2000 ms`.
   - 4-neighbor Malik ectopic filter (`radius = 2`, `threshold = 0.20`): drop beat $i$ if $|nn[i] - \text{median}(\{nn_{i-2}, nn_{i-1}, nn_{i+1}, nn_{i+2}\})| / \text{med} > 0.20$.
   - Break contiguous runs at any dropped beat **or** any timestamp step `nnTs[i] - lastTs > nn[i] + 1000.0 ms`.
4. Compute within-window $\text{RMSSD}_w = \sqrt{\frac{1}{N_d} \sum (d_k)^2}$ over contiguous intra-run differences. Drop thin windows with **$N_d < 20$** (`kMinDiffsPerRmssdWindow = 20`).
5. Apply the pooled jitter gate (§3.2.2). Over surviving windows $W_{\text{kept}}$, **Headline RMSSD** is the unweighted **arithmetic mean**:
   $$\text{RMSSD}_{\text{headline}} = \frac{1}{|W_{\text{kept}}|} \sum_{w \in W_{\text{kept}}} \text{RMSSD}_w, \qquad \text{confidence} = \text{clamp}\!\left(\text{clamp}\!\left(\frac{|W_{\text{kept}}|}{12}, 0, 1\right) \cdot \left(1 - \frac{\text{ACF}_1}{-0.35}\right), 0.30, 0.95\right)$$

*(Secondary HRV outputs published alongside in `onehz_pipeline.dart`: `nocturnalRmssd` = **median** of 5-min `correctRr` NN windows masked to NREM; `hrvTime` = whole-sleep `sdnn`, `sdann`, `sdnnIndex`, `pnn50`; `sleepSdnnIndex` = mean of 5-min window SDNNs with $\ge 21$ beats for Apple Health export; `hrvCv = sdnn / meanNn * 100`; `hrvFreq` = Welch-averaged Lomb–Scargle PSD (`cyclesPerSegment = 10`, `oversample = 4`, 50% overlap, segment completeness $\ge 80\%$ & max gap $\le 20\%$) over VLF `0.003–0.04 Hz`, LF `0.04–0.15 Hz`, HF `0.15–0.40 Hz` in $\text{ms}^2$, suppressing HF/LF-HF/total when `artifactFraction > 0.15`; `rsaRespRate` = median Lomb–Scargle peak over 300 s 50%-overlapping sub-windows with $\ge 80\%$ beat coverage, beat Nyquist `min(0.5, 0.5 / medianBeatSec) >= 0.40 Hz`, and $\ge 50\%$ sub-window consensus within $\pm 2.0\text{ br/min}$; `stressScoreFromSi` = $100 \cdot \ln(\text{clamp}(\text{SI}, 5, 600) / 5) / \ln(600 / 5)$.)*

#### 3.2.4 Nocturnal Resting Heart Rate (`nocturnalRhr`, `clinical/nocturnal.dart`)
1. **Hard Sleep Duration Gate (`onehz_pipeline.dart`):** Require a scored sleep window with **`tstSec >= kRhrMinSleepSec` (`10,800 s` = 3 hours)**. Shorter nights or days without sleep return `Metric.absent`—**never** fall back to daytime HR.
2. **Lowest 30-Minute Wall-Clock Trough:**
   - Measure `cadence = sampleCadenceSeconds(sleepTs)` (`1.0 s` on WHOOP). Expected samples per 30-min (`1800 s`) window: `perWindow = 1800 / cadence`.
   - Slide `[lo, hi]` across `sleepTs` maintaining `sleepTs[hi] - sleepTs[lo] < 1800 s`. Count valid on-skin samples (`hr > 0`) in `[lo, hi]`.
   - Once `sleepTs[hi] >= sleepTs.first + 1800 - cadence`, a window is eligible iff `validCount >= ceil(0.90 * perWindow)` (`minCoverage = 0.90`).
   - **`rhrToday` (`low30Mean`)** $= \min_{\text{eligible}} (\text{sumValid} / \text{validCount})$; `nadir` (`p1`) $= P_1(\text{validSleepHr})$.

---

### 3.3 Sleep Segmentation & 4-Class Cardiorespiratory Staging

Single-source invariant (`segmentSleep`, `sleep/segment.dart`): **one** segmentation produces the window and per-second `stages4` (`'wake' | 'light' | 'deep' | 'rem' | 'unobserved'`), and every sleep metric (`tst_sec`, `waso_sec`, `efficiency_pct`, stage minutes, awakenings, hypnogram) is tallied from `stages4`.

#### 3.3.1 Wrist-Angle Immobility & Candidate Session Detection (`van_hees.dart`, `advanced_stager.dart`)
1. **Van Hees Z-Angle Immobility (`immobilityMask`, `van_hees.dart`):**
   - Only run auto accel detection when `accelPresentFraction >= 0.50` (`kMinAccelCoverageForVanHees`).
   - Per valid 1 Hz gravity sample:
     $$z_{\text{angle}}(t) = \text{atan2}\!\left(a_z, \sqrt{a_x^2 + a_y^2}\right) \cdot \frac{180}{\pi}$$
   - Smooth with a 5-second centered rolling median (`smoothSec = 5`). Compute 5-second step difference $\Delta z(t) = |\tilde{z}(t) - \tilde{z}(t - 5)|$ (`NaN` if any sample in $[t-5, t]$ is invalid).
   - Second $i$ is `immobile[i] = true` iff all 300 forward samples $[i, i+300)$ (`sustainedMin = 5 min`) are valid and $\max_{k \in (i, i+300)} \Delta z(k) < 5.0^\circ$ (`angleThresholdDeg = 5°`).
2. **Session Spine & Guards (`AdvancedSleepStager.detectSleep`, `advanced_stager.dart`):**
   - Consecutive gravity delta $|\Delta \vec{g}(i)| = \|\vec{g}_i - \vec{g}_{i-1}\|_2 < 0.01\text{ g/s} \times \text{cadence}$. Over a centered 15-min window (`stillWindowMin = 15`), flag sample `still` if $\ge 70\%$ (`stillFraction = 0.70`) of samples are below threshold.
   - Build contiguous runs (splitting on gaps $> 20\text{ min}$ unless gravity is sparse and HR across $\le 90\text{ min}$ gap stays $\le 1.05 \times \text{medianHR}$), merge short bouts $< 15\text{ min}$ (`mergeMin = 15`).
   - **Candidate Session Gates:**
     - Duration $> 60\text{ min}$ (`minSleepMin = 60`), **except** one short fragmented morning re-onset per overnight chain within `nightContinuationGapMin = 90 min`; hard max `16 h` (`maxMainSleepSpanS = 57,600 s`).
     - HR confirmation: session resting HR $\le 1.05 \times$ baseline median HR.
     - Off-wrist guard: fraction of span in `>= 20 min` HR gaps or `WRIST_OFF` $< 50\%$.
     - Daytime center guard: sessions centered in `11:00..20:00` local are rejected unless continuing an overnight chain within `180 min` with HR $\le 0.90 \times$ baseline or Gen5 `bandSleepState == 2` over $\ge 60\%$ of the bout.
3. **Group Bridging, Habitual Midsleep Selection, Gen5 Offset Trim & HR-Dip Fallback (`segment.dart`, `band_offset.dart`, `hr_fallback.dart`):**
   - Bridge adjacent sessions separated by $< 60\text{ min}$ (or $\le 90\text{ min}$ for overnight chains). If `recordContinues == true`, drop groups ending within `900 s` (`kUnfinishedNightEdgeSec`) of the slice cut.
   - **Main Sleep Group Selector (`_pickMainSleepGroup`):** Score each group by:
     $$\text{score}(g) = \text{asleepMin}(g) + \text{alignmentBonus}(g)$$
     where `alignmentBonus` is `90.0 min` when circular distance between `localSecOfDay(g.midsleepSec)` and `targetMidsleepSec` is $\le 2\text{ h}$, tapering linearly to `0` at $\ge 5\text{ h}$. `targetMidsleepSec` is the circular mean of longest daily sleeps across $\ge 14$ prior stored days (`habitualMidsleepSecFromHistory`, DST-resolved at each historical night's instant), or **03:30 local (`12,600 s`)** on cold start.
   - **Auto Path Minimum:** `inBed = end - start >= 3 * 3600 s` (`_minQualifyingSleepSec = 10,800 s`).
   - **Gen5 Band-State Lie-In Trim (`bandTrimmedOffsetSec`, `band_offset.dart`):** On Gen5 auto nights where `band_sleep_state` covers $\ge 80\%$ of `[start, end)`, find the **last** second with `state == 2` (`SLEEP`). If `end - (lastSleepSec + 1) >= 600 s` (`10 min`), `(lastSleepSec + 1) - start >= 3 h`, tail coverage $\ge 95\%$, max tail gap $\le 300\text{ s}$, and `STILL` (`state == 1`) in tail $\le 60\text{ s}$, trim `end = lastSleepSec + 1` and record `band_offset_trim_sec`.
   - **HR-Led Fallback (`hrLedSleepWindow`, `hr_fallback.dart`):** If van Hees/accel fails, smooth valid HR with a 300 s median, threshold at $0.90 \times \text{median}(\text{daytimeHrBaseline})$ (or $P_{30}$ of window HR), bridge gaps $< 30\text{ min}$ (breaking on sample holes $> 5\text{ min}$), and accept the longest run if $\ge 3\text{ h}$ (`kFallbackNightMinSec`) and not starting `10:00–19:00` local (`sleepSource = 'auto_fallback'`, flag `SLEEP_FALLBACK`).

#### 3.3.2 4-Class Cardiorespiratory Stager (`cardioStager`, `sleep/cardio_stager.dart`, `stager.dart`)
Stages **30-second epochs** (`_epochSec = 30`); requires valid HR in $\ge 50\%$ of epochs (`minHrCoverage = 0.50`), else abstains:

1. **Per-Epoch Feature Extraction (`cardioEpochFeatures`):**
   - **Local-Posture ENMO (`motion[e]`):** Compute $\|\vec{a}_i\|_2$. To eliminate static wrist-posture calibration offsets, take a **5-minute (`±150 s`)** local median $g_{\text{ref}}[e]$ around epoch $e$, then $\text{motion}[e] = \frac{1}{30}\sum_{i \in e} \max(0, \|\vec{a}_i\|_2 - g_{\text{ref}}[e])$.
   - **Cardiac (`hr[e]`, `hrSd[e]`):** Mean and sample SD (`>= 2` valid samples, else `0`) of `hr > 0` inside epoch $e$.
   - **RR Window Features (`cleanRrBeatsBetween`: keep `300..2000 ms`, drop jumps `|ΔRR| > 200 ms`, mark `seam` if rejected beat or gap `> v + 1000 ms`):**
     - Over **`±150 s` (`5 min`)** centered on epoch $e$: `rmssd[e]` ($\ge 5$ beats & $\ge 4$ non-seam pairs) and `sdnn[e]` ($\ge 5$ beats).
     - Over **`±90 s` (`3 min`)** centered on epoch $e$ (`remFeaturesFromBeats`, $\ge 16$ beats):
       - $R(k)$ (`rk[e]`): mean $|\Delta \text{IHR}|$ where $\text{IHR}_k = 60000 / RR_k$ bpm over $\ge 15$ non-seam pairs.
       - `lfhf[e]`: Lomb–Scargle PSD on native beat times (`240`-point grid from $\text{clamp}(1/\text{span}, 0.0005, 0.04)\text{ Hz}$ to $0.40\text{ Hz}$), $\text{bandPower}(0.04, 0.15) / \text{bandPower}(0.15, 0.40)$.
2. **Local Rolling & Personal-Blended Baselines (`classifyCardioEpochs`):**
   - Whole-night motion median `motMed` and `motMad = 1.4826 * MAD(motion)` (`motUsable = motMad > 0`). Blend local thresholds with persisted `SleepUserProfile` (`baselines` key `'sleep_user_profile'`, 14-night EWMA, $\alpha = \max(1/n, 2/15)$) using weight $p_w = \text{clamp}(\text{nights} / 28, 0.0, 0.5)$: $\text{blend}(L, P) = (1 - p_w)L + p_w P$.
   - `stillCut = blend(motMed + 1.5 * motMad, profile.enmoStillCut)` (`still(e): motion[e] <= stillCut`).
   - `bigMoveCut = blend(motMed + 5.0 * motMad, profile.enmoMoveCut)` (`bigMove(e): motion[e] > bigMoveCut`).
   - **90-Minute Ultradian Rolling HR Baselines (`±180` epochs = 361-epoch window of `still` epochs):**
     - `hrMedLocal[e] = blend(P_50(win), profile.hrSleepMedian)`
     - `hrArousalLocal[e] = blend(P_50(win) + max(6.0, SD(win)), profile.hrArousal)`
     - `hrP25Local[e] = blend(P_25(win), profile.hrFloorP25)`
   - **Night `RobustScale` (`median` + `1.4826 * MAD`, requiring $\ge 4$ `still` epochs):** Compute $z_{\text{rk}}[e]$, $z_{\text{sdnn}}[e]$, $z_{\text{lfhf}}[e]$, and $z_{\text{hrSd}}[e]$ (using `still` epochs with `hrSd > 0`).
3. **Per-Epoch Classification Rules (DREAMT Cohen's $d$ Linear Discriminant):**
   - **WAKE:** `hr[e] >= hrArousalLocal[e]` **OR** `(bigMove(e) && (hr[e] >= hrMedLocal[e] || bigMove(e - 1)))`.
   - **Weighted Stage Scores (`weightedAxisScore` = $\frac{\sum_{z_i \neq \text{null}} w_i z_i}{\sum_{z_i \neq \text{null}} |w_i|}$):**
     $$S_{\text{REM}}[e] = \text{score}\big((z_{\text{rk}}, +0.43),\ (z_{\text{sdnn}}, +0.32),\ (z_{\text{hrSd}}, +0.27),\ (z_{\text{lfhf}}, +0.12)\big)$$
     $$S_{\text{Deep}}[e] = \text{score}\big((z_{\text{rk}}, -0.53),\ (z_{\text{hrSd}}, -0.43),\ (z_{\text{sdnn}}, -0.41),\ (z_{\text{lfhf}}, -0.33)\big)$$
   - **REM:** Not wake, `S_REM[e] > 0.50` (`kDefaultRemScoreCut`), `!bigMove(e)` (atonia), **and** `hr[e] >= hrP25Local[e]`.
   - **NREM (`deep` vs `light`):** Otherwise `SleepStage.nrem`, with `deepFlag[e] = (S_Deep[e] > 0.30)` (`kDefaultDeepScoreCut`).
4. **4-Step Continuity Post-Processing (per contiguous run):**
   1. `_modeFilterStages`: 3-epoch categorical mode filter (`s[i-1] == s[i+1] != s[i]` $\implies$ flip `s[i]`).
   2. `_websterRescore` (arousal bridging against immutable pre-pass snapshot): wake bout between first/last sleep epoch bridged to NREM if flanking sleep `max(before, after)` satisfies $\ge 15\text{ min} \to \text{wake} \le 4\text{ min}$, $\ge 10\text{ min} \to \text{wake} \le 3\text{ min}$, or $\ge 4\text{ min} \to \text{wake} \le 1\text{ min}$.
   3. `consolidateSleepStages`: (a) bridge NREM gaps $< 5\text{ min}$ flanked on both sides by REM when `left + right >= gap` and `left + right + gap >= 5 min`; (b) iteratively merge any NREM/REM bout $< 5\text{ min}$ into the longer adjacent asleep bout.
   4. Clear `deepFlag[e]` wherever final stage $\neq \text{NREM}$, then `_mergeShortDeep`: clear `deepFlag` runs shorter than `3 min` (`6` epochs) to `light`.
5. **Per-Second Expansion, Unobserved Mask & Accounting (`segmentSleep`):**
   - Expand 30 s epochs to per-second `stages4[0..inBed-1]`. Mark second $s$ `observed[s] = true` iff a valid accel sample exists at $s$ **and** a valid `hr > 0` sample exists within `±15 s` (`_hrEvidenceHalfWinSec`) **and** `stages4[s] != 'unobserved'`. Unobserved seconds get `'unobserved'`.
   - If `observedSec < 0.50 * inBed` (`kMinObservedFractionForSleep`), return `SleepSegmentation.unobservedWindow` (absent).
   - Over `observed` seconds only: `tstSec = light + deep + rem`, `wasoSec = observed wake between firstSleep and lastSleep`, **`efficiencyPct = 100.0 * tstSec / observedSec`**, `sustainedAwakenings` = WASO wake runs $\ge 300\text{ s}$ (broken by `'unobserved'`).
   - Confidence: `stagingConf = (0.35 + 0.25 * rrCov) * hrCov`, `windowConf = clamp(inBed / 25200, 0.30, 0.95)`, `confidence = clamp((windowConf + stagingConf) / 2, 0, 0.60)`.

---

### 3.4 Recovery / Readiness Score & Personal Baselines

#### 3.4.1 Trailing Self-Excluded Baseline Snapshot (`_BaselineHistoryCache`, `derivation_engine.dart`)
- Rebuilt directly from `metric_series` (excluding imported days and cross-generation `skin_temp_adc` seam days).
- For target day `D`, **`valuesBefore(key, D)`** binary-searches dates **strictly `< D`** and takes at most the **trailing 28 valid days** (`_baselineWindowDays = 28`), oldest $\to$ newest. Self-exclusion (`date < D`) is mandatory so repeated same-day derivations remain idempotent and never pollute their own MAD/median.

#### 3.4.2 Canonical Glass-Box Readiness Composite (`readinessComposite`, `wellness/readiness_composite.dart`)
1. **The Four Nightly Inputs & Sign Orientations:**
   - **`HRV` (`hrvInput`):** `v = ln(sleepSessionRmssd)` (when `sleepSessionRmssd > 0`), `baseline = valuesBefore('ln_rmssd', D)`, `goodSign = +1`, `weight = 0.40`, `quantum = 0`.
   - **`RHR` (`rhrInput`):** `v = nocturnalRhr.low30Mean` (requires `tstSec >= 3 h`), `baseline = valuesBefore('rhr', D)`, `goodSign = -1`, `weight = 0.30`, `quantum = 1.0`.
   - **`RR` (`respInput`):** `v = rsaRespRate.brpm`, `baseline = valuesBefore('resp_rate', D)`, `goodSign = -1`, `weight = 0.20`, `quantum = 0`.
   - **`temp` (`tempInput` + `nightlySkinTemp`, `wellness/temp_circadian.dart`):**
     - On Gen4 (`settleBandLow = 40.0` ADC counts, `minSamples = 60`): keep sleep samples $x \ge \text{median}(v) - 40.0$. `settledFraction = kept.length / v.length`, `skinTempNightly = mean(kept)`. (Note: Gen5 currently has `settleBandLow = null`, so `settledFraction = null` and `tempInput` cleanly refuses Gen5's temp driver rather than guessing a band; Gen5 still publishes `skin_temp_dev_c = (mean - median(history)) / 100` after 14 nights.)
     - **Gate:** Refused unless `settledFraction != null && settledFraction >= 0.80` (`kMinSettledFraction = 0.80`; unsettled nights are also withheld from `metric_series['skin_temp_adc']`). When settled: `baseline = valuesBefore('skin_temp_adc', D)`, `goodSign = -1`, `weight = 0.10`, `quantum = 1.0`.
2. **Per-Input Standardization & Quantum Guard:**
   - Require `baseline.length >= 14` (`readinessCompositeMinBaseline = 14`).
   - If `quantum > 0`, check `dispersionBelowQuantum(baseline, quantum)` (`foundations/baseline.dart`): if $\ge 50\%$ of baseline values sit on integer multiples of `quantum` **and** `stddev(baseline) < quantum`, **refuse** the input (prevents a 58/59 bpm alternating baseline from exploding $z$ on rounding noise).
   - Compute `rz = robustZ(v, baseline) = (v - median(baseline)) / (1.4826 * MAD(baseline))`. If `MAD == 0` (and `dispersionBelowQuantum` passed), fall back to `z = (v - mean) / stddev`.
   - Oriented score: $z_i^* = \text{goodSign}_i \cdot z_i$.
3. **Autonomic Grouping & Weight Renormalization (`combineReadinessZ`):**
   - `HRV` and `RHR` measure the same autonomic axis ($r = 0.82$) and form **one combined Autonomic group** of weight $W_{\text{auto}} = 0.70$, split evenly across whichever of `{HRV, RHR}` is present ($n_{\text{auto}} \in \{1, 2\} \implies 0.70 / n_{\text{auto}}$ each). `RR` (`0.20`) and `temp` (`0.10`) carry their own weights.
   - Let $W_{\text{sum}} = (\text{if } n_{\text{auto}} > 0 \text{ then } 0.70 \text{ else } 0) + \sum_{i \notin \{\text{HRV, RHR}\}} w_i$.
   - **Cold-Start / Thin-Input Gate:** Require **`used.length >= 2`** (`readinessCompositeMinInputs = 2`) **and** **`W_sum >= 0.50`** (`readinessCompositeMinWeight = 0.50`), else abstain (`Metric.absent`).
   - Composite $z$:
     $$Z_{\text{comp}} = \frac{1}{W_{\text{sum}}} \left( \sum_{i \in \text{auto}} \frac{0.70}{n_{\text{auto}}} z_i^* + \sum_{j \notin \text{auto}} w_j z_j^* \right)$$
4. **Personal Spread & Re-Centered Logistic Mapping (`calibratedReadinessScore`):**
   - Let `zHistory = valuesBefore('readiness_z', D)` (up to 28 prior composite $z$'s):
   - **Calibrating (`zHistory.length < 14`, `readinessCalibrationMinNights = 14`):**
     $$\text{score} = \frac{100}{1 + e^{-Z_{\text{comp}}}}$$
   - **Calibrated (`zHistory.length >= 14`):**
     $$\hat{\sigma} = \max\big(0.30,\ 1.4826 \cdot \text{MAD}(\text{zHistory})\big), \qquad \hat{c} = \text{clamp}\big(\text{median}(\text{zHistory}),\ -0.50,\ +0.50\big)$$
     $$\text{score} = \frac{100}{1 + \exp\!\big(-0.65 \cdot (Z_{\text{comp}} - \hat{c}) / \hat{\sigma}\big)}$$
     *(Maps typical days near 50 and aligns score cutoffs `26 / 37 / 61` to the 5th / 20th / 75th percentiles of $\mathcal{N}(0, 0.65^2)$.)*
5. **Saturation Guard & Morning Freeze (`headlineReadinessScalar`, `overnightSettled`, `nextFrozenHeadline`):**
   - **Z-Cap (`kReadinessZCap = 5.0`):** If $|Z_{\text{comp}}| > 5.0$, `headlineReadinessScalar` returns `null` (withholds degenerate-baseline rail saturation from both UI and `readiness_z` history, emitting `unstable_baseline:`).
   - **Morning Pin (`derivation_engine.dart`):** Once `dataEdgeSec >= sleepOffsetSec + 3600` (`_headlineFreezeMarginSec = 1 h`) on a `pinnableNight` (`localWakeHour >= 3` and `sleepOffsetSec - sleepOnsetSec >= 3 h`), pin the rounded readiness headline in `baselines['frozen_readiness_pin']` so later daytime drains never drift the morning recovery score (only re-pins if `wakeSec` shifts by $\ge 3600\text{ s}$).

*(Supporting baselines: `readinessLnRmssd` in `clinical/readiness_lnrmssd.dart` computes the 7-calendar-day Plews `lnRMSSD` stack requiring $\ge 4$ nights, `SWC = 0.5 * spread`, and small-$n$ empirical 68.27% widening multipliers `(2: 2.144, 3: 2.851, 4: 1.884, ..., 14: 1.172, 28: 1.085)`; `Baselines` in `foundations/ewma_baselines.dart` maintains Winsorized-EWMA personal centers with `winsorK = 3.0`, `hardOutlierK = 5.0`, `halfLifeB = 14 d` / `earlyHalfLifeB = 3 d` for `<8` nights, `halfLifeS = 21 d`, and `Deviation.z = (v - baseline) / (1.253 * spread)`.)*

---

### 3.5 Strain, Heart-Rate Zones, Energy & `live_coverage` Steps

#### 3.5.1 Waking HR Series & Anchors (`onehz_pipeline.dart`, `hr_max.dart`, `derivation_engine.dart`)
1. **Wake Per-Minute HR (`_perMinuteWakeSeries`):** Bucket valid `dayHr[i] > 0` samples outside `[sleepOnsetSec, sleepOffsetSec)` and `< tonightSleepOnsetSec` by `minuteKey = tsSec ~/ 60`, taking the arithmetic mean BPM of each covered minute (`hrPerMin`).
2. **HRmax Anchor (`estimatedMaxHr`):** Tanaka (2001) $\text{HR}_{\max} = 208.0 - 0.7 \times \text{age}$ (requires plausible profile age; never `220 - age`).
3. **Resting HR Anchor (`rhrForTrimp`):** `rhrToday` (this morning's `nocturnalRhr.low30Mean`) $\to$ `profile.restingHrManual` $\to$ `rhrFallbackFromHistory(rhrHistory)` (median of trailing `rhr` when $\ge 3$ prior nights exist; `null` on cold start $\implies$ Strain abstains).

#### 3.5.2 Banister TRIMP, Personal Quiet-Waking Baseline & 0–21 Strain (`clinical/load_trimp.dart`)
1. **Sex-Specific Banister Weighting (`StrainScorer.banisterY`):**
   For fractional heart-rate reserve $x = \text{clamp}\!\left(\frac{\text{HR} - \text{RHR}}{\text{HR}_{\max} - \text{RHR}},\ 0.0,\ 1.0\right)$:
   $$y(x) = \begin{cases} 0.64 \cdot e^{1.92 x} & \text{male / default} \\ 0.86 \cdot e^{1.67 x} & \text{female} \end{cases}$$
   Gross daily Banister TRIMP (`banisterTrimp`): $\text{TRIMP} = \sum_{i} 1.0 \cdot x_i \cdot y(x_i)$.
2. **Personal Quiet-Waking %HRR (`dailyQuietWakingHrr` & `personalQuietWakingHrr`):**
   - Each day with $\ge 360$ valid wake minutes (`quietHrrTraitMinMinutes = 360`) banks its own `quietToday` $= \text{median}(\{x_i\})$ into `metric_series['quiet_hrr']`, provided $0 < \text{quietToday} \le 0.40$ (`maxQuietHrr`).
   - To score day `D`, load `priorLevels = valuesBefore('quiet_hrr', D)` (up to `quietHrrWindowDays = 28` **strictly prior** days).
   - **Cold-Start Gate:** Require **`priorLevels.length >= 3`** (`quietHrrMinDays = 3`; settled confidence `0.60` at `>= 7` days, calibrating `0.45` at `3..6` days; **never** substitute a population `0.20` constant). Let $Q = \text{median}(\text{priorLevels})$.
3. **Exercise-Protected Net TRIMP (`NetTrimp` / `netTrimpAboveQuiet`):**
   - Quiet rate per minute: $r_Q = Q \cdot y(Q)$.
   - For each valid wake minute $i$, let $e_i = x_i \cdot y(x_i) - r_Q$:
     - If $x_i \ge 0.40$ (`exerciseFloorHrr = 0.40`, ACSM moderate intensity): add $e_i$ to `exercise` ($\ge 0$).
     - If $x_i < 0.40$: add $e_i$ to `living` (signed; noise around $Q$ cancels across the day).
   - **Guarded Net Load:**
     $$\text{net} = \text{exercise} + \max(0.0,\ \text{living})$$
     *(Ensures quiet afternoon sitting below $Q$ can never debit a morning workout, while an inactive day fluctuating around $Q$ still nets to $\approx 0$.)*
4. **0–21 Logarithmic Strain Map (`strainFromNetTrimp`) & Session Floor:**
   With `maximalNetTrimp = 400.0` and `strainCurvature = 15.0`:
   $$u = \min\!\left(1.0,\ \frac{\text{net}}{400.0}\right), \qquad \text{Strain} = \text{clamp}\!\left(21.0 \cdot \frac{\ln(1 + 14 u)}{\ln(15)},\ 0.0,\ 21.0\right)$$
   - **Workout Floor (`strainFlooredAtSessions`, `derivation_engine.dart`):** Raise day `Strain` (and `strainCurveFlooredAtSessions`) to $\max(\text{Strain}, \max_{s \in \text{done, !private}} s.\text{strain})$ when day `Strain != null`.
   - **Chronic/Acute Load (`ctlAtlTsb`):** Requires $\ge 14$ days of daily TRIMP; primes both accumulators with the mean of the first `7` days, then folds EWMAs with $\lambda_{\text{CTL}} = 1 - e^{-1/42}$, $\lambda_{\text{ATL}} = 1 - e^{-1/7}$, $\text{TSB} = \text{CTL} - \text{ATL}$.

#### 3.5.3 Display Heart-Rate Zones (`trainingZones`, `hr_max.dart`, `hr_zones.dart`, `observed_max_hr.dart`)
- **Observed HR Ceiling (`sessionHrCeiling`):** Highest BPM sustained continuously for **`15 s`** (`maxGap = 2 s`, `< 240 bpm`) with a 3-second trailing mean accel deviation $|\|\vec{a}\| - 1| \ge 0.10\text{ g}$ (Gen4) or $\ge 0.04\text{ g}$ (Gen5), taken strictly before today (`maxBefore('hr_ceiling_bpm', D)`).
- **Zone Anchor Priority (`trainingZones`):**
  1. `manual` (`profile.hr_zone_bounds`, 5 strictly ascending BPMs $\ge 30$).
  2. If `observedCeilingBpm >= estimatedMaxHr`: `karvonen` (`rhr_28d_median + pct * (obs - rhr_28d_median)` for `[0.50, 0.60, 0.70, 0.80, 0.90, 1.00]` when $\ge 14$ RHR days exist), else `observed` (`pct * obs`).
  3. Otherwise `tanaka` (`pct * (208 - 0.7 * age)`).

#### 3.5.4 Single-Pass Daily Energy (`wakeDayEnergy` & `Calories.dailyEnergy`, `workout/calories.dart`)
- Requires non-null `age`, `sex`, `weightKg`, **`heightCm`**, `restingHr`, and `hrmax` (abstains if any is missing).
- **Basal (`Mifflin–St Jeor`):** $\text{BMR}_{\text{day}} = 10\text{kg} + 6.25\text{cm} - 5\text{age} + s$ ($s = +5$ male, $-161$ female, $-78$ nonbinary), pro-rated over covered calendar minutes (`basalPerMin = BMR_day / 1440`).
- **HR-Flex Active Gate (`activeGateHr`):** $\text{gateBpm} = \text{RHR} + 0.40 \cdot (\text{HR}_{\max} - \text{RHR})$.
  - Wake minutes $\ge \text{gateBpm}$ bill Keytel (2005) active surplus $\max(0, \text{Keytel}(\min(\text{HR}, \text{HR}_{\max})) - \text{basalPerMin})$ (`male`: $(0.6309\text{HR} + 0.1988\text{kg} + 0.2017\text{age} - 55.0969)/4.184\text{ kcal/min}$; `female`: $(0.4472\text{HR} - 0.1263\text{kg} + 0.0740\text{age} - 20.4022)/4.184\text{ kcal/min}$).
  - Wake minutes $< \text{gateBpm}$ with measured walking cadence $c \ge 100\text{ spm}$ (`cadenceSpmForMinutes` from resolved `live_coverage` spans) bill Tudor-Locke CADENCE-Adults surplus $(\text{MET} - 1) \cdot \text{basalPerMin}$ where $\text{MET} = \min(6.0, 3.0 + 0.1(c - 100))$.
  - Zero-HR workout gap credit: add `session.calories` for `done`, non-private workouts whose `[start_ts, end_ts]` had **zero** valid HR samples in `daySub`.
  - Invariant: `calories_total == calories_basal + calories_active`.

#### 3.5.5 Real-Measured Steps & `live_coverage` Source Ladder (`motion/steps.dart`, `live_coverage_policy.dart`, `step_calibration.dart`, `substrate.dart`)
1 Hz wrist accelerometry **never** estimates steps (`v57` deletion: human gait `1.4–2.5 Hz` aliases above the `0.5 Hz` Nyquist limit; 1 Hz accel only produces `active_min` via `>5°` z-angle changes over $\ge 20\%$ of a wake minute and `movement_min` via frozen personal `dyn_p90` floor). Steps come strictly from gait-capable sensors:

1. **Tier 1A — Foreground 100 Hz Stride-Periodicity Pedometer (`pedometer`, `motion/steps.dart`):**
   - Runs on live `0x33` (Gen4), `0x2B R10` (Gen4 fallback), or `0x2B R21` (Gen5) $\|\vec{a}\|_2$ at `fs = 100 Hz`:
   - Band-pass $\|\vec{a}\|$ (two `0.1 s` moving averages minus `1.0 s` moving average), decimate $> 50\text{ Hz}$ to `50 Hz`, evaluate `4.0 s` windows at `1.0 s` hops.
   - Normalized autocorrelation over lags `0.2..2.0 s`; find shortest peak $P \in [0.25, 1.6]\text{ s}$ within `0.80 * bestPeak`. If $P \ge 0.90\text{ s}$ or half-lag $\text{AC}(P/2) > -0.40$, $P$ is a stride $\implies \text{stepS} = P / 2$, else $\text{stepS} = P$ (valid $\text{stepS} \in [0.25, 1.0]\text{ s} \equiv 60\text{–}240\text{ spm}$).
   - Gait gate with hysteresis: `sd >= 0.04 g` and stride-lag $\text{AC}(2 \cdot \text{stepS}) \ge 0.60$ to start, $\ge 0.20$ to continue, over runs $\ge 8\text{ s}$ (`minRun = 8`), crediting $\sum \text{segS} / \text{stepS}$.
   - Persist session window via `deriveLiveCoverageWindow` (`duty = sampledS / hullS >= 0.50` uses hull, else `sampledS`, floored at `ceil(steps * 60 / 240)`) to `live_coverage` (`source = 'band'`).
2. **Tier 1B — `live_coverage` Overlap & Confirmed-Still Ladder (`resolveDaySteps`, `live_coverage_policy.dart`):**
   - Pre-pass `_vetoAgainstConfirmedStill`: if a phone `steps == 0` hour overlaps a band span whose density `spm = steps * 60 / dur < 40.0` (`kConfirmedStillMinSpm = 40`, rejecting 22–27 spm dishwashing/driving false positives), void the overlapping portion.
   - Rank each span: **`rank = 2`** (`fromBand && spm >= 10.0`, `kBandSpanMinSpm`), **`rank = 1`** (`phone`), **`rank = 0`** (`fromBand && spm < 10.0`).
   - Sort descending by `rank`, then `startTs`, `endTs`, `deviceId`. Resolve greedily: subtract pro-rata overlap `alreadyCounted += h.credited * overlapSec / h.dur` from higher-ranked spans (or equal-ranked spans from a *different* `deviceId`), clamping at `0`. Sum `liveStepsReal = strap + phone`.
3. **Tier 1C — Gen5 Cumulative Hardware Step Counter & Multiplicative Calibration (`counterDeltasFromSubstrate`, `step_calibration.dart`):**
   - On Gen5 (`cumulativeCounterModulus = 65536`), walk consecutive `step_count` records:
     $$\Delta_{\text{raw}} = c_i - c_{i-1}, \qquad \Delta = \begin{cases} \Delta_{\text{raw}} + 65536 & \text{if } \Delta_{\text{raw}} < 0 \\ \Delta_{\text{raw}} & \text{otherwise} \end{cases}$$
   - **Plausibility Budget (separates `u16` wraparound from reboot reset):** `budget = clamp(ts_i - ts_{i-1}, 60, 3600) * 5` (`maxStepsPerSecond = 5`, min floor `300` steps). If $\Delta > \text{budget}$, treat as counter reset and drop boundary (`null`); else add $\Delta$ to `rawBand`.
   - **Calibration (`estimateStepCalibration`):** Across $\ge 3$ phone-only days (`referenceSteps >= 1000` & `counterTicks >= 300`), shrink ratio $R = \sum \text{ref} / \sum \text{ticks}$ toward `1.0` with `3.0` pseudo-days:
     $$\text{factor} = \text{clamp}\!\left(\frac{N \cdot R + 3.0 \times 1.0}{N + 3.0},\ 0.50,\ 2.00\right), \qquad \text{calibratedBand} = \text{round}(\text{rawBand} \times \text{factor})$$
   - **Final Daily Step Total (`_writeSteps`, `derivation_engine.dart`):** `steps = max(calibratedBand ?? 0, liveStepsReal)` (never summed, so overlapping sources never double-count; `null` / `"—"` if `steps == 0` and no gait sensor covered the day).

---

### 3.6 `tempIllnessFlag`, Auto-Workout Suggestions & Daytime Nap Detection (`edge`)

#### 3.6.1 Cycle-Aware Skin-Temperature Illness Flag (`tempIllnessFlag`, `wellness/temp_health.dart`)
- **Sources:**
  - `edge-main/packages/openstrap_analytics/lib/src/onehz/wellness/temp_health.dart` (`TempFlag`, `TempIllnessDay`, `tempIllnessFlag`, `tempIllnessMinBaseline`)
  - `edge-main/packages/openstrap_analytics/lib/src/onehz/wellness/temp_circadian.dart` (`nightlySkinTemp`, `kMinSettledFraction`)
  - `edge-main/lib/compute/onehz_pipeline.dart` (`skinTempAmbientR`, `skinTempIllnessEligible`, `kSkinTempAmbientMaxR`, `kSkinTempAmbientMinPairs`)
  - `edge-main/lib/compute/crossday_pipeline.dart` (`buildCrossDayBundle`, `_lutealFlags`)

1. **Input Pre-Gating (Raw Sensor Units Only — Never Pre-Scored `skin_temp_z`):**
   `tempIllnessFlag` standardizes internally once; passing `skin_temp_z` standardizes twice and decays multi-night fevers below threshold. Each night $i$ supplies `nightlyTemp[i]` built from `scalars.skin_temp_adc` after four gates:
   - **Settled-Night Gate (`nightlySkinTemp`):** Sample must sit $\ge \text{median}(\text{night}) - \text{settleBandLow}$ (`40.0` ADC counts on `gen4`; `minSamples = 60`), and `settledFraction >= 0.80` (`kMinSettledFraction = 0.80`). Unsettled nights emit `null`.
   - **Same-Family Seam Mask (`crossday_pipeline.dart`):** Keep only nights matching the newest stamped night's `device_family` (`gen4` raw ADC counts vs `gen5` centi-°C; unstamped legacy rows match `gen4`/`gen5` bands only).
   - **WHOOP 4 Ambient-Tracking Exclusion (`skinTempAmbientR`, `skinTempIllnessEligible`):** On `gen4` (or unstamped), pair consecutive 1-minute means $(m, \bar{T}_{\text{skin},m}, \bar{T}_{\text{amb},m})$ where $m_k = m_{k-1} + 1$. Over $\ge 30$ first-difference pairs (`kSkinTempAmbientMinPairs = 30`), compute Pearson $r(\Delta T_{\text{skin}}, \Delta T_{\text{amb}})$. Eligible iff `r != null && |r| < 0.80` (`kSkinTempAmbientMaxR = 0.80`); warm-bedroom nights (`|r| >= 0.80` or unmeasured) are nulled out of `tempAlertList`.
   - **Overnight-Settled Gate (`settled()`):** If day $i$ has `unsettled == true` (`!overnightSettled`, i.e., `dataEdgeSec < sleepOffsetSec + 3600`), pass `null` so a half-drained morning never fires an alert.
2. **Logged Cycle Second-Half (`luteal`) Annotation (`_lutealFlags`):**
   Given user-logged cycle start dates (`cycle_log` where `kind = 'start'`), sorted ascending as UTC midnights:
   - Completed cycle lengths: $g_k = \text{days}(\text{start}_k - \text{start}_{k-1})$ filtered to $15 \le g_k \le 60$; `medianGap = median(g)` (`null` if no valid completed gap exists).
   - For night $d_i$, find nearest preceding $\text{start}_{s} \le d_i$, $\text{elapsed} = \text{days}(d_i - \text{start}_s)$, and cycle length $L = \text{days}(\text{start}_{s+1} - \text{start}_s)$ if closed, else `medianGap`.
   - `luteal[i] = true` iff $L \ge 15$, $\text{elapsed} \le 1.5 L$, and $\text{elapsed} \ge L / 2$.
3. **Exact Formula, Thresholds & Persistence Machine:**
   Constants: `baselineDays = 21`, `minBaseline = tempIllnessMinBaseline = 7`, `zThresh = 2.0`, `persistDays = 2`, `maxGapNights = 2`.
   - **Trailing Calendar Window:** For night $i$ at calendar day index $\text{day}[i]$, gather valid prior values:
     $$W_i = \big\{\,\text{nightlyTemp}[j] \neq \text{null} \;\big|\; j < i \;\land\; \text{day}[i] - \text{day}[j] \le 21\,\big\}$$
   - If `nightlyTemp[i] == null` or $|W_i| < 7$: emit `TempFlag.normal`, `z = null`, `confidence = 0.0` (with `note = "need_baseline:have=|W_i|,need=7"` when `nightlyTemp[i] != null`). **Do not reset** `elevatedRun` on unscored nights.
   - **Robust Modified $z$-Score (`robustBaseline`):**
     $$c_i = \text{median}(W_i), \qquad s_i = 1.4826 \times \text{median}_{x \in W_i}|x - c_i|, \qquad z_i = \frac{\text{nightlyTemp}[i] - c_i}{s_i}$$
     If $s_i = 0$ (degenerate quantized MAD), emit `TempFlag.normal`, `z = null`, `confidence = 0.0`.
   - **Gap-Aware Consecutive Run:**
     - If $\text{day}[i] - \text{lastScoredDay} > 1 + \text{maxGapNights}$ ($> 3$ calendar days), reset `elevatedRun = 0`.
     - Set `lastScoredDay = day[i]`.
     - Let `elevated = (z_i >= 2.0)`. Update `elevatedRun = elevated ? elevatedRun + 1 : 0`.
   - **Decision Table (`TempIllnessDay`):**

     | Condition | `flag` (`TempFlag`) | `confidence` |
     |---|---|---|
     | $z_i < 2.0$ | `normal` | `0.60` |
     | $z_i \ge 2.0 \land \text{elevatedRun} < 2$ | `normal` | `0.30` |
     | $z_i \ge 2.0 \land \text{elevatedRun} \ge 2 \land \text{luteal}[i]$ | `lutealConfound` | `0.35` |
     | $z_i \ge 2.0 \land \text{elevatedRun} \ge 2 \land \neg\text{luteal}[i]$ | `elevated` | `0.70` |

   - **Output Model (`crossday.temp_illness`):** Publishes the newest settled scored night (`TempIllnessDay.toJson()`): `{'date': YYYY-MM-DD, 'flag': String, 'z': double?, 'luteal': bool, 'confidence': double, 'note'?: String}`.

#### 3.6.2 Auto-Workout Suggestion Detector (`AutoWorkoutDetector` / `autoDetectWorkouts`, `workout/auto_detect.dart`)
- **Sources:**
  - `edge-main/packages/openstrap_analytics/lib/src/onehz/workout/auto_detect.dart` (`AutoWorkoutDetector`, `autoDetectWorkouts`, `DetectedWorkout`, `SavedWorkoutSpan`, `MotionPoint`)
  - `edge-main/lib/compute/derivation_engine.dart` (`DerivationEngine._computeWorkouts`)
  - `edge-main/lib/data/db.dart` (`workout_suggestions`) and `edge-main/lib/data/activity_store.dart` (`ActivityStore`, `activity_suggestions`)

1. **Coordinator Pre-Gates & Constants:**
   - **Pre-Gate (`_computeWorkouts`):** Requires `daySub.length >= 60`, $\ge 60$ valid `hr > 0` samples, non-null `maxHr` (`round(208 - 0.7 * age)`), and **non-null nocturnal `rhrScalar`** (`rhr = round(rhrScalar)` — if the day has no scored sleep RHR, `edge` skips auto-detection rather than falling back to `defaultRestingHR = 60`).
   - **Constants (`AutoWorkoutDetector`):** `hrrFloorFraction = 0.45`, `elevatedMarginBPM = 40`, `minSustainedMin = 12.0` (`720 s`), `maxWorkoutMin = 120` (`7200 s`), `maxDipS = 90 s`, `maxGapS = 90 s`, `mergeGapS = 300 s` (`5 min`), `restBridgeMaxS = 900 s` (`15 min`), `restBridgeHrrFraction = 0.15`, `motionConfirmMean = 0.15 g`, `onsetLookbackS = 180 s`, `onsetWindowS = 180 s`, `onsetRiseBpm = 25.0 bpm`.
2. **Step-by-Step Detection Pipeline:**
   - **Elevation Floor:**
     $$\text{floor} = \max\!\big(\text{RHR} + 40,\ \text{round}(\text{RHR} + 0.45 \cdot (\text{HR}_{\max} - \text{RHR}))\big)$$
   - **Span Growth with Dip & Hole Guards:** Sort valid `(hrTs, hrBpm)` ascending. If `spanStart != null` and `ts[k] - ts[k - 1] > 90 s` (`maxGapS`, missing data), close span immediately. If `bpm[k] >= floor`, open/extend `spanEnd = ts[k]` and clear `dipStart`; else if `spanStart != null`, set `dipStart ??= ts[k]` and close span if `ts[k] - dipStart > 90 s` (`maxDipS`). Retain closed spans iff `spanEnd - spanStart >= 720 s` (`12 min`).
   - **Pass 1 Merge (Unconditional Short Gap):** Merge adjacent spans when `next.start - cur.end < 300 s` (`5 min`).
   - **Pass 2 Merge (Observed Unrecovered Rest Bridge):** Bridge `gap = next.start - cur.end <= 900 s` (`15 min`) into one `_Window` (recording `(cur.end, next.start)` in `rests`) iff **all** hold:
     1. Combined duration `next.end - cur.start <= 7200 s` (`120 min`).
     2. Combined `[cur.start, next.end]` does not overlap any `SavedWorkoutSpan` (`aStart <= bEnd && bStart <= aEnd`; live workouts use `end = dataNowSec`).
     3. `_restBridgeHolds`: no timestamp gap `> 90 s` across `[cur.end, next.start]`, $\ge 1$ HR sample strictly inside `(cur.end, next.start)`, and mean HR strictly inside the pause satisfies:
        $$\overline{\text{HR}}_{\text{rest}} \ge \min\!\big(\text{floor},\ \text{round}(\text{RHR} + 0.15 \cdot (\text{HR}_{\max} - \text{RHR}))\big)$$
   - **Candidate Validation & Low-Wrist-Motion Exercise-Onset Bypass:**
     - Reject if `end - start > 7200 s` or overlaps any `SavedWorkoutSpan`.
     - **Effort Mean Gate:** Mean HR over non-rest samples (`!span.inRest(ts)`) must satisfy $\overline{\text{HR}}_{\text{effort}} \ge \text{floor}$.
     - **Motion Confirmation (`MotionPoint`):** Built only from seconds where `accelPresentAt(i)` is true: $\text{intensity}_k = \|\vec{g}_k - \vec{g}_{k-1}\|_2$ (`0.0` at $k=0$). Compute `meanMotion` over non-rest motion points in `[start, end]`.
       - If `cnt == 0` (`meanMotion == null`): pass on HR alone (missing accel is not stillness).
       - If `meanMotion < 0.15 g`: reject **unless** phase-II cardiac onset holds (captures stationary-wrist cycling/rowing while rejecting slow fever/stress drift):
         $$\overline{\text{HR}}_{[\text{start},\ \min(\text{end}+1,\ \text{start}+180))} - \overline{\text{HR}}_{[\text{start}-180,\ \text{start})} \ge 25.0\text{ bpm}$$
         (Both 180 s windows must be non-empty.)
   - **Proposal Persistence (`DetectedWorkout` $\to$ `workout_suggestions` / `activity_suggestions`):** Proposal ID `'$date:$startSec'`, `{start_sec, end_sec, avg_bpm, peak_bpm, duration_min: (end - start) ~/ 60, sport: 'detected'}` (+ post-bout `hrr_bpm`, `hrr_tau_s`). Never auto-inserted into `sessions`; surfaced in `ActivityStore.pending` for `pendingShownForSec = 7 * 86400 s` (`7 days`).

#### 3.6.3 Daytime Nap Detection & Review-Gated Nap Edits (`detectNaps`, `_attachNaps`, `applyNapEdits`)
- **Sources:**
  - `edge-main/packages/openstrap_analytics/lib/src/onehz/sleep/nap.dart` (`detectNaps`, `NapWindow`, `SleepWindowSpan`)
  - `edge-main/lib/compute/derive_prepare.dart` (`napBoundaryBufferSec`, `napLeadingEdgeContiguitySec`) and `edge-main/lib/compute/derivation_engine.dart` (`_attachNaps`)
  - `edge-main/lib/compute/nap_edits.dart` (`NapEdit`, `applyNapEdits`, `dropOversizedNaps`, `kMinManualNapSec`, `kMaxNapSec`)

1. **Constants & Extended Search Slice:**
   - Slice `napSub = [dayStart, dayEnd + 10,800 s)` (`napBoundaryBufferSec = 3 h`) so cross-midnight naps are detected whole on the day they started.
   - `minNapSec = 900 s` (`15 min`), `maxNapSec = 21,600 s` (`6 h` inside `detectNaps`), **coordinator & manual hard cap `kMaxNapSec = 10,800 s` (`3 h`)**, `kMinManualNapSec = 300 s` (`5 min`), `napBridgeSec = 300 s` (`5 min`), `napChainGapSec = 3600 s` (`60 min`), `napRestingHrMult = 0.95`, `minAwakeHrSamples = 600` (`10 min`), `minNapHrCoverage = 0.50`, `minNapAccelCoverage = 0.50`, `maxNapOffWristFraction = 0.50`, `napNightContinuationSec = 5400 s` (`90 min`), `napNightTailMaxSec = 3600 s` (`60 min`), `napLeadingEdgeContiguitySec = 60 s`.
2. **Detection & Rejection Pipeline:**
   - **Stillness & Bridging:** Run `immobilityMask(accel)` (`angleThresholdDeg = 5.0°`, `smoothSec = 5 s`, `sustainedMin = 5 min`, `vanHeesMaxCadenceSec = 5 s`). `stillAt(k): deltaDeg[k] < 5.0° && (k == 0 || 0 < tsMs[k] - tsMs[k-1] <= 5000 ms)`. Keep contiguous `stillAt` runs spanning $\ge 300\text{ s}$ wall-clock; bridge runs separated by `< 300 s` (`napBridgeSec`).
   - **Chain Propagation:** Walk backward from `end >= n` across `< 3600 s` gaps to mark `unfinished` (defers tonight's pre-`03:00` sleep); walk forward from `start == 0` across `< 3600 s` gaps to mark `startsAtRecordEdge`.
   - **Per-Candidate Gates:** Reject `unfinished`; require `900 <= tib <= 10,800 s` (`kMaxNapSec`); zero overlap with untrimmed `[onsetSec, napExcludeEndSec)`; `accelSec / tib >= 0.50`; `hrSec / tib >= 0.50`; union overlap with `wristOff` `< 0.50` and `charging` `< 0.50`; not a dropped night tail (`tib <= 3600 s` starting within `<= 5400 s` after `mainEndAbs`); not `startsAtRecordEdge` when `firstTs <= dayStart + 60 s` (owned by yesterday); `absStart < dayEnd`; no overlap with `tonightSleep` or `rejectedSleep`.
   - **Leave-Candidate-Out Awake HR Dip Gate:** Pool all valid `hr > 0` seconds outside `mainSleep` and outside `deferredSec` (keeping other sedentary wake stretches), remove `[start, end)`, require `>= 600` samples, and require:
     $$\text{median}(\text{boutHr}) \le 0.95 \times \text{median}(\text{awakeHr})$$
   - **Accounting, Confidence & Proposal Credit (`sleep_nap`):** `tstSec = min(tibSec, samplesToSec(stillSamples))`. Confidence $\in [0.20, 0.85]$:
     $$\text{conf} = \text{clamp}\!\left(0.20 + 0.30\,\text{clamp}\!\left(\frac{\text{base} - \text{medHr}}{0.20\,\text{base}},0,1\right) + 0.25\,\text{cov}_{\text{HR}} + 0.15\,\frac{\text{tst}}{\text{tib}} + 0.10\,\text{clamp}\!\left(1 - \frac{\max(f_{\text{off}}, f_{\text{chg}})}{0.50},0,1\right),\ 0.20,\ 0.85\right)$$
     Unreviewed detections queue in `activity_suggestions` (`kind = 'nap'`) without crediting sleep need. `scalars.nap_min` sums `round(tstSec / 60)` over `dropOversizedNaps(applyNapEdits([], napEdits))` (accepted snapshots + manual entries, with rejected windows suppressing any overlapping detection).

---

## Part 4: Weekly Longevity & Step-Calibration Analytics (`noop`)

*(Architectural note: `edge` intentionally deleted `vo2maxEstimate` and `physiologicalAge` in `kAlgoVersion = 70`—see `edge-main/lib/compute/crossday_pipeline.dart`—whereas `noop` ships the peer-reviewed weekly engines and Gen5/Gen4 step-calibration filters below.)*

### 4.1 `VO2 Max` (`vo2max_est`) & `Fitness Age` (`fitness_age`)

- **Sources:**
  - `noop-main/Packages/StrandAnalytics/Sources/StrandAnalytics/FitnessAgeEngine.swift` (Kotlin twin: `noop-main/android/app/src/main/java/com/noop/analytics/FitnessAgeEngine.kt`)
  - `noop-main/Packages/StrandAnalytics/Sources/StrandAnalytics/WorkoutDetector.swift` (`Calories.vo2maxFor`)
  - `noop-main/Strand/Data/IntelligenceEngine.swift` (`fitnessAgeRows`, `saturdayKey`, `vo2MaxProvenance`)
  - `noop-main/Packages/WhoopStore/Sources/WhoopStore/ScoreInputProvenanceStore.swift` (`Vo2MaxEstimator`: `"nes"` | `"uth"`)

1. **Weekly Rollup Window & Readiness Gate:**
   - Stamped weekly onto `satKey = saturdayKey(onOrBefore: newestDay)` under `deviceId = "<activeId>-noop"` in `metricSeries`.
   - Input window `faGate7`: newest **7 calendar days** from the union of persisted `DailyMetric` rows and freshly scored days.
   - **Hard Gate (`FitnessAgeEngine.assessReadiness`):** Requires `age > 0`, `!sex.isEmpty`, and **`rhrDays >= 4`** (`minCoverageDays = 4` nights with valid `restingHr` in `faGate7`; `goodCoverageDays = 6` upgrades confidence from `.estimate` to `.ready`).
   - **Aggregated Inputs:** $\text{RHR} = \text{median}(\{\text{restingHr} \in \text{faGate7}\})$; active days $D_{\text{active}} = \{d \in \text{faGate7} \mid d.\text{strain} \ge 30.0\}$ *(note: `noop` `strain` is `0–100` Effort, not `edge`'s `0–21` Strain)*; $\overline{S}_{\text{active}} = \text{mean}_{d \in D_{\text{active}}}(d.\text{strain})$ (`0` if empty).
2. **Reconstructed HUNT1 Physical Activity Index (`PAI` $\in [0, 15]$):**
   `physicalActivityIndexFromStrain(activeDaysPerWeek: |D_active|, meanActiveStrain: S_active)`:
   $$f = \begin{cases} 0.0 & |D_{\text{active}}| < 1 \\ 0.5 & |D_{\text{active}}| = 1 \\ 1.0 & |D_{\text{active}}| = 2 \\ 2.5 & |D_{\text{active}}| \in \{3, 4\} \\ 5.0 & |D_{\text{active}}| \ge 5 \end{cases}, \qquad \text{PAI} = \begin{cases} 0.0 & f = 0 \\ f \times \text{clamp}\!\left(\dfrac{\overline{S}_{\text{active}}}{30.0},\ 0.0,\ 3.0\right) & f > 0 \end{cases}$$
   *(For HR-zone callers, `physicalActivityIndex` also defines discrete HUNT1 buckets: `intensity` $= 1.0$ (`highIntensityFrac < 0.15`), $2.0$ (`< 0.50`), $3.0$ (`>= 0.50`) $\times$ `duration` $= 0.10$ (`< 15 min`), $0.38$ (`< 30 min`), $0.75$ (`< 60 min`), $1.0$ (`>= 60 min`).)*
3. **Exact `VO2 Max` (`vo2max_est`) Dual-Estimator Formulas:**
   Sex coefficients (`isFemale = sex.lowercased() == "female"`, non-binary uses male tuple):
   - **Male / Non-binary:** $(I, c_{\text{age}}, c_{\text{wc}}, c_{\text{RHR}}, c_{\text{PAI}}) = (100.27,\ 0.296,\ 0.369,\ 0.155,\ 0.226)$, $\text{SEE} = 5.70$.
   - **Female:** $(I, c_{\text{age}}, c_{\text{wc}}, c_{\text{RHR}}, c_{\text{PAI}}) = (74.74,\ 0.247,\ 0.259,\ 0.114,\ 0.198)$, $\text{SEE} = 5.14$.
   - **Primary (`waistCm > 0`, `Vo2MaxEstimator.nes` — Nes et al. 2011 HUNT3):**
     $$\text{VO}_{2\max,\text{Nes}} = I - c_{\text{age}}\cdot\text{age} + c_{\text{PAI}}\cdot\text{PAI} - c_{\text{wc}}\cdot\text{waistCm} - c_{\text{RHR}}\cdot\text{RHR}$$
   - **Fallback (`waistCm <= 0`, `Vo2MaxEstimator.uth` — Uth et al. 2004 HR-Ratio):**
     $$\text{VO}_{2\max,\text{Uth}} = 15.3 \times \frac{208.0 - 0.7 \times \text{age}}{\text{RHR}}$$
     *(Persisted to `metricSeries` key `"vo2max_est"` alongside `scoreInputProvenance.sourceId = "nes" | "uth"`.)*
4. **Exact `Fitness Age` (`fitness_age`) Formula:**
   Self-consistent inversion of Nes 2011 against **`restingHRReference = 65.0` bpm** and **`paiReference = 5.0`** (`waistCm` cancels analytically; clamped to `[minAge, maxAge] = [20.0, 80.0]`, displayed with `displayBandYears = ±5.0`):
   $$\text{FitnessAge} = \text{clamp}\!\left(\text{age} + \frac{c_{\text{RHR}}(\text{RHR} - 65.0) - c_{\text{PAI}}(\text{PAI} - 5.0)}{c_{\text{age}}},\ 20.0,\ 80.0\right), \qquad \Delta\text{Years} = \text{age} - \text{FitnessAge}$$

---

### 4.2 `Vitality` (`0–100`) & `Body Age` (`body_age`)

- **Sources:**
  - `noop-main/Packages/StrandAnalytics/Sources/StrandAnalytics/VitalityEngine.swift` (Kotlin twin: `noop-main/android/app/src/main/java/com/noop/analytics/VitalityEngine.kt`)
  - `noop-main/Strand/Data/IntelligenceEngine.swift` (`VitalityEngine` weekly rollup)

1. **Weekly Input Aggregations (`fa7` = Last 7 Computed Days) & Gate:**
   Requires `chronoAge > 0` and **`factorsUsed >= 3`** (`VitalityEngine.minFactors = 3`). Over `fa7`:
   - `restingHR`: $\text{median}(\text{fa7.restingHr})$
   - `sleepHours`: $\text{mean}(\{s / 60.0 > 0 \mid s \in \text{fa7.totalSleepMin}\})$
   - `sleepConsistency` (`VitalityEngine.sleepConsistency`): requires $\ge 3$ nights with $h_i > 0$; let $\mu = \frac{1}{N}\sum h_i$ and $\sigma_{\text{pop}} = \sqrt{\frac{1}{N}\sum (h_i - \mu)^2}$:
     $$\text{sleepConsistency} = \text{clamp}\!\left(1.0 - \frac{\sigma_{\text{pop}}}{\mu},\ 0.0,\ 1.0\right)$$
   - `rmssd`: $\text{median}(\text{fa7.avgHrv})$
   - `rmssdNorm(forAge:)`: piecewise-linear interpolation across nocturnal RMSSD 50th-percentile decade anchors (clamped below 20 and above 80): `[(20, 47.0), (30, 40.0), (40, 33.0), (50, 29.0), (60, 25.0), (70, 22.0), (80, 20.0)]` ms.
   - `steps`: $\text{mean}(\text{fa7.steps})$
   - *(Note: `VitalityEngine.Inputs` also supports optional `vo2max` + `expectedVO2max`, omitted by `IntelligenceEngine` so cardio fitness is not double-counted alongside `FitnessAge`.)*
2. **Per-Factor All-Cause Mortality Log-Hazards ($\ln h_k$):**
   Positive $\ln h_k$ ages the user; negative $\ln h_k$ is protective:

   | Factor Key | Formula for $\ln h_k$ | Reference / Bounds |
   |---|---|---|
   | `"rhr"` | $\left(\dfrac{\text{restingHR} - 65.0}{10.0}\right) \times 0.100$ | Ref `65 bpm` (unclamped) |
   | `"vo2max"` *(optional)* | $\text{clamp}\!\left(\dfrac{\text{expectedVO2max} - \text{vo2max}}{3.5},\ -4.0,\ +4.0\right) \times 0.130$ | `1 MET = 3.5 mL/kg/min` |
   | `"sleep"` | $\text{clamp}\!\big(\max(0.0,\ |\text{sleepHours} - 7.5| - 0.5),\ 0.0,\ 3.0\big) \times 0.110$ | Neutral band `7.0..8.0 h` |
   | `"consistency"` | $\big(0.75 - \text{clamp}(\text{sleepConsistency},\ 0.0,\ 1.0)\big) \times 0.450$ | Ref `0.75` |
   | `"hrv"` | $\text{clamp}\!\left(\dfrac{\text{rmssdNorm} - \text{rmssd}}{\text{rmssdNorm}},\ -1.0,\ +1.0\right) \times 0.160$ | Age-interpolated `rmssdNorm` |
   | `"steps"` | $\text{clamp}\!\left(\dfrac{7000.0 - \text{clamp}(\text{steps},\ 0.0,\ 11000.0)}{1000.0},\ -4.0,\ +4.0\right) \times 0.064$ | Ref `7,000`; protection caps at `11,000` |

3. **Gompertz `Body Age` & `0–100` `Vitality` Equations:**
   Constants: `overlapShrink = 0.75`, `lnHazardPerYear = ln(2) / 8.0 = 0.08664339756999316`, `minBodyAge = 20.0`, `maxBodyAge = 90.0`, `vitalityPerYear = 2.5`, `bandYears = 5.0`.
   $$\ln H_{\text{net}} = 0.75 \sum_{k=1}^{M} \ln h_k \quad (M \ge 3)$$
   $$\Delta\text{Age} = \frac{\ln H_{\text{net}}}{\ln(2) / 8.0}$$
   $$\text{BodyAge} = \text{clamp}\!\big(\text{chronoAge} + \Delta\text{Age},\ 20.0,\ 90.0\big), \qquad \Delta\text{Younger} = \text{chronoAge} - \text{BodyAge}$$
   $$\text{Vitality} = \text{clamp}\!\big(50.0 + 2.5 \times \Delta\text{Younger},\ 0.0,\ 100.0\big)$$
   *(Persisted weekly on `satKey` to `metricSeries` keys `"vitality"` and `"body_age"`.)*

---

### 4.3 `noop` Step Divisor (`stepTicksPerStep`) & Wrist-Motion Filtering

- **Sources:**
  - `noop-main/Packages/StrandAnalytics/Sources/StrandAnalytics/StepsCounter.swift`
  - `noop-main/Packages/StrandAnalytics/Sources/StrandAnalytics/SleepAwareStepCounter.swift`
  - `noop-main/Strand/Data/DayCycleIntelligenceIntegration.swift`
  - `noop-main/Packages/StrandAnalytics/Sources/StrandAnalytics/AnalyticsEngine.swift` and `noop-main/Strand/Data/Profile.swift`
  - `noop-main/Packages/StrandAnalytics/Sources/StrandAnalytics/StepsEstimateEngine.swift`

1. **WHOOP 5.0 / MG (`step_motion_counter@57` + `activityClass` + `stepTicksPerStep`):**
   Unlike `edge` (§3.5.5 Tier 1C, which multiplies raw `u16` deltas by a phone-fitted Bayesian-shrunk factor $\in [0.5, 2.0]$), `noop` filters non-locomotion wrist ticks at sample level and divides by a user-configured `stepTicksPerStep` divisor:
   - **Wrap-Aware `u16` Increment:** `delta = (cur.counter - prev.counter) & 0xFFFF` across time-sorted `StepSample` rows (`cur.ts > prev.ts`).
   - **Firmware `activityClass` Wrist-Motion Gate (`StepsCounter.shouldCountDelta`):** If any sample in the window carries Gen5 `v18` `activity_class` (`frame[63]` / `inner[55]`): accept `delta` **iff** `cur.activityClass` $\in \{1\text{ (walk)},\ 2\text{ (run)}\}$; **reject** `0` (`still` / non-gait arm motion) and `nil` (legacy unclassed windows accept all plausible deltas).
   - **Reboot / Rate Plausibility Gate (`StepsCounter.isPlausibleDelta`):** `maxStepDelta = 512`, `maxTicksPerSecond = 4`. Accept iff `1 <= delta < 512`, `elapsed = cur.ts - prev.ts > 0`, and:
     $$\text{delta} \le \begin{cases} 511 & \text{elapsed} \ge 128\text{ s} \\ 4 \times \text{elapsed} & 0 < \text{elapsed} < 128\text{ s} \end{cases}$$
   - **Sleep-Stage Bout Coherence Filter (`SleepAwareStepCounter` in Sleep-Onset Cycle Mode):** Outside `SleepSession` (`context == 0`) or inside a `wake`-labelled stage (`context == 1`), accept `delta` immediately. Inside asleep stages (`context == 2`), buffer consecutive deltas into a pending bout, flushing whenever `cur.ts - last.ts > 3 s` (`maxSecondsBetweenGaitDeltas = 3`), and credit **only** coherent gait bouts (`samples >= 5`, `duration >= 4 s`, `ticks >= 6`; isolated nocturnal wrist tosses are rejected).
   - **`stepTicksPerStep` Divisor (`UserDefaults` key `"profile.stepTicksPerStep"`):** Default `1.0`, clamped `[0.5, 30.0]`:
     $$\text{steps} = \text{round}\!\left(\frac{\text{totalTicks}}{\max(\text{stepTicksPerStep},\ 0.5)}\right)$$
2. **WHOOP 4.0 (`StepsEstimateEngine` Gravity-Delta Volume Calibration):**
   *(Contrast: `edge` deleted 1 Hz step estimation in `v57` due to sub-Nyquist gait aliasing and uses live `0x33` 100 Hz stride autocorrelation instead; `noop` does not decode `0x33` and estimates WHOOP 4.0 steps on phone-less days via `StepsEstimateEngine`.)*
   - **Daily Motion Intensity:** Over sorted 1 Hz `GravitySample` vectors, $\text{motion} = \sum_{i=1}^{N-1} \|\vec{g}_i - \vec{g}_{i-1}\|_2$.
   - **Personal Calibration (`calibrate`, 60-day scan window):** Admissible day requires strap `motion >= 1.0` (`minMotionForFit = 1.0`) and phone `steps > 0`. If `stepsManualCoefficient > 0`, `k = manualOverride` (`confidence = 1.0`). Else require $\ge 3$ admissible days (`minCalibrationDays = 3`, `goodCalibrationDays = 14`) and fit $k$ as the **motion-weighted median** of $r_d = \text{steps}_d / \text{motion}_d$ with weights $w_d = \text{motion}_d$:
     $$\text{MAD}_w = \text{weightedMedian}(|r_d - k|,\ w_d), \qquad \text{conf} = \text{clamp}\!\left(0.5\,\min\!\left(1,\frac{N}{14}\right) + 0.5\,\max\!\left(0, 1 - \frac{\text{MAD}_w}{k}\right),\ 0,\ 1\right)$$
   - **Daily Estimate (`"steps_est"`):** If `motion >= 1.0`, $\text{steps}_{\text{est}} = \text{clamp}(\text{round}(\text{motion} \times k),\ 0,\ 60000)$ (`maxDailySteps = 60_000`), else `nil`.

---

## Part 5: Guided Breathing, Alertness Forecast & Exercise $\text{VO}_2\max$

### 5.1 `noop` Guided Breathing & Haptic Biofeedback (`Breathe` + L1/L2/L3)

*(Module note: in `noop`, `Rhythm` — `noop-main/Strand/Screens/RhythmView.swift` — is the opt-in Poincaré R-R scatter visualization over `RhythmScreener`. All guided breathing, resonance sweeps, below-HR pacing, and stress-onset nudges live under **Breathe**.)*

- **Sources:**
  - Stage & cue schedule model: `noop-main/Packages/StrandAnalytics/Sources/StrandAnalytics/BreathProtocol.swift` (`BreathProtocolMode`, `BreathStage`, `BreathProtocol`, `BreathProtocolPlayer`)
  - 22-protocol catalog: `noop-main/Packages/StrandAnalytics/Sources/StrandAnalytics/BreathProtocolCatalog.swift` (`BreathProtocolCatalog.all`, `watchSubsetIds`)
  - Pure haptic pacer: `noop-main/Packages/StrandAnalytics/Sources/StrandAnalytics/BreathPacer.swift` (`BreathPhase`, `BreathCue`, `BreathPacer`)
  - L1 RSA resonance sweep: `noop-main/Packages/StrandAnalytics/Sources/StrandAnalytics/ResonanceEngine.swift` (`ResonanceEngine`, `scorePace`, `sweep`)
  - L2 below-HR relaxation metronome: `noop-main/Packages/StrandAnalytics/Sources/StrandAnalytics/HRDownPacer.swift` (`HRDownPacer`, `Config`, `next`, `rampedDelta`)
  - L3 JITAI stress-onset detector: `noop-main/Packages/StrandAnalytics/Sources/StrandAnalytics/StressOnsetDetector.swift` (`StressOnsetDetector`)
  - UI, synthesized audio, live RMSSD coherence & controller: `noop-main/Strand/Screens/BreathingView.swift` (`BreathingView`, `BreathTonePlayer`), `noop-main/Strand/Screens/BiofeedbackController.swift`, `noop-main/Strand/Screens/BiofeedbackPrefs.swift`, `noop-main/Strand/App/AppModel.swift` (`buzz(loops:)`), and `noop-main/NOOPWatch/WatchBreatheView.swift`

#### 1. Supported Protocols & Exact Phase Durations (`BreathProtocolCatalog.all`)
Session duration overrides in UI: `Open` (`nil`), `5 min` (`300 s`), `10 min` (`600 s`), `15 min` (`900 s`). Note: **no physiological sigh** (`inhale + top-up inhale + long exhale`) exists in either repository's catalog.

| ID (`proto.id`) | Title | Category / Mode | Exact Stage Sequence (`type: durationMs` [+ `label`]) | Cycle (`s`) / Rate (`br/min`) | Default Duration |
|---|---|---|---|---|---|
| `relax_4_6` \* | Relax 4-6 | `.ans` / `.playable` | `inhale: 4000` $\to$ `exhale: 6000` | `10.0 s` / `6.0` | `5 min` |
| `coherence_5_5` \* | Coherence 5.5 | `.ans` / `.playable` | `inhale: 5500` $\to$ `exhale: 5500` | `11.0 s` / `5.45` | `10 min` |
| `box_4_4_4_4` \* | Box 4-4-4-4 | `.ans` / `.playable` | `inhale: 4000` $\to$ `hold: 4000` $\to$ `exhale: 4000` $\to$ `hold: 4000` | `16.0 s` / `3.75` | `5 min` |
| `deep_4_2_6` \* | Deep Breathing | `.ans` / `.playable` | `inhale: 4000` $\to$ `hold: 2000` $\to$ `exhale: 6000` | `12.0 s` / `5.0` | `5 min` |
| `diaphragmatic_4_2_6` | Diaphragmatic | `.ans` / `.playable` | `inhale: 4000 ("Belly in")` $\to$ `hold: 2000` $\to$ `exhale: 6000 ("Belly out")` | `12.0 s` / `5.0` | `5 min` |
| `nadi_shodhana` | Alternate Nostril | `.ans` / `.playable` | `inhale: 4000 ("Inhale left")` $\to$ `hold: 4000` $\to$ `exhale: 4000 ("Exhale right")` $\to$ `inhale: 4000 ("Inhale right")` $\to$ `hold: 4000` $\to$ `exhale: 4000 ("Exhale left")` | `24.0 s` (`2` breaths) | `5 min` |
| `four_seven_eight` \* | 4-7-8 | `.ans` / `.playable` | `inhale: 4000` $\to$ `hold: 7000` $\to$ `exhale: 8000` | `19.0 s` / `3.16` | `5 min` |
| `buteyko` | Buteyko | `.ans` / `.playable` | `inhale: 2500` $\to$ `exhale: 3500` $\to$ `hold: 3500` | `9.5 s` / `6.32` | `5 min` |
| `tummo` | Tummo | `.ans` / `.playable` | `exhale: 1000 ("Force out")` $\to$ `hold: 10000 ("Hold empty")` $\to$ `inhale: 7000` $\to$ `hold: 15000 ("Hold full")` $\to$ `exhale: 7000` | `40.0 s` | `5 min` |
| `ujjayi` | Ujjayi | `.ans` / `.playable` | `inhale: 4500` $\to$ `exhale: 4500` | `9.0 s` / `6.67` | `10 min` |
| `bhastrika` | Bhastrika | `.ans` / `.playable` | `inhale: 1000` $\to$ `exhale: 1000` | `2.0 s` / `30.0` | `5 min` |
| `qigong` | Qi Gong Breath | `.ans` / `.playable` | `inhale: 4500` $\to$ `hold: 1500` $\to$ `exhale: 4500` $\to$ `hold: 1500` | `12.0 s` / `5.0` | `15 min` |
| `soma` | Soma | `.ans` / `.playable` | `inhale: 2000` $\to$ `exhale: 2000` | `4.0 s` / `15.0` | `10 min` |
| `buteyko_reduced` | Buteyko Reduced | `.ans` / `.playable` | `inhale: 2000` $\to$ `exhale: 3000` $\to$ `hold: 4000` | `9.0 s` / `6.67` | `15 min` |
| `coherent_6_6` \* | Coherent 6-6 | `.ans` / `.playable` | `inhale: 6000` $\to$ `exhale: 6000` | `12.0 s` / `5.0` | `10 min` |
| `kapalabhati` | Kapalabhati | `.ans` / `.guided` | `[]` *(timer + coaching text only; no auto-pacer)* | — | `5 min` |
| `holotropic` | Holotropic | `.ans` / `.guided` | `[]` *(timer + coaching text only)* | — | `15 min` |
| `wim_hof` | Wim Hof | `.ans` / `.guided` | `[]` *(timer + coaching text only)* | — | `15 min` |
| `shamanic` | Shamanic Breath | `.ans` / `.guided` | `[]` *(timer + coaching text only)* | — | `10 min` |
| `presence_regular` \* | Presence Regular | `.presence` / `.playable` | `inhale: 3800` $\to$ `exhale: 3800` (CCB, no holds) | `7.6 s` / `7.89` | `15 min` |
| `presence_mid` \* | Presence Mid | `.presence` / `.playable` | `inhale: 2400` $\to$ `exhale: 2400` | `4.8 s` / `12.5` | `15 min` |
| `presence_punching` \* | Presence Punching | `.presence` / `.playable` | `inhale: 1900` $\to$ `exhale: 1900` *(drowsiness push-through)* | `3.8 s` / `15.79` | `15 min` |
| `.resonance` *(dynamic)* | Locked Resonance | `.biofeedback` | `cycleMs = round(60000 / bpm)`, `inhaleMs = round(0.40 * cycleMs)`, `exhaleMs = cycleMs - inhaleMs` (`40:60` split, `bpm ∈ [3.0, 12.0]`) | `lockedBpm ?? 5.5` | `10 min` |

*(\* Included in Apple Watch `BreathProtocolCatalog.watchSubsetIds`; `WatchBreatheView` plays watchOS Taptic Engine single tap on inhale, double tap on exhale, silent on hold.)*

#### 2. Strap Haptic & Synthesized Audio Cues
- **Strap BLE Haptics (`BreathPacer`, `BreathProtocolPlayer`, `AppModel.buzz`):**
  - Loop counts: **`inhale` $\to$ `loops = 1`** (single light pulse); **`exhale` $\to$ `loops = 2`** (double pulse); **`hold` / `textOnly` $\to$ `loops = 0`** (silent).
  - Command sent on bonded strap (gated by `HapticPrefs.breathing`): `Cmd.runHapticsPattern` (`0x4F`) with 5-byte payload `[2, loops, 0, 0, 0]` (`patternId = 2`).
  - On session stop or link drop (`#769`), sends `STOP_HAPTICS` (`opcode 122 / 0x7A`, payload `[0x00]`) on WHOOP 4.0 to clear any mid-pattern motor wedge.
- **Synthesized Audio Pacer (`BreathTonePlayer` in `BreathingView.swift`):**
  - Opt-in (`@AppStorage("breathe.audioCues") = false`), `AVAudioSession.Category.ambient` with `.mixWithOthers` (honors iOS silent switch).
  - Procedurally generated `44,100 Hz` mono sine PCM buffers (`duration = 0.45 s`, `peak = 0.28`, linear attack `0.02 s`, linear release `0.18 s`):
    - **Inhale:** `440 Hz` (`A4`)
    - **Exhale:** `330 Hz` (`E4`)
    - **Hold / Text-Only:** silent.

#### 3. Live HRV / Coherence Proxy, L1 Resonance Sweep, L2 `Calm me` & L3 Stress Nudge
1. **Fixed-Pace Live RMSSD Coherence Proxy (`BreathingView.ingest`):**
   - Rolling buffer of latest **`rrWindow = 30`** raw R-R intervals: $\text{RMSSD} = \sqrt{\frac{1}{N-1}\sum_{i=1}^{N-1}(RR_i - RR_{i-1})^2}$.
   - Visual tube fill & qualitative label:
     $$\text{coherenceFraction} = \text{clamp}\!\left(\frac{\text{RMSSD}}{120.0},\ 0.0,\ 1.0\right), \qquad \text{label} = \begin{cases} \text{"Building"} & \text{RMSSD} < 20\text{ ms} \\ \text{"Settling"} & 20 \le \text{RMSSD} < 45\text{ ms} \\ \text{"Coherent"} & 45 \le \text{RMSSD} < 80\text{ ms} \\ \text{"Deep calm"} & \text{RMSSD} \ge 80\text{ ms} \end{cases}$$
   - Session outcome (if `sessionSeconds >= 120` and `baselineRmssd` captured in first `60 s`): `round((meanSessionRmssd - baselineRmssd) / baselineRmssd * 100)% vs start · peak <max> ms`.
2. **L1 Personal Resonance Sweep (`ResonanceEngine` + `BiofeedbackController.startSweep`):**
   - Paces each candidate (`40:60` inhale:exhale via `BreathPacer`) for `secondsPerPace = 120 s`:
     - **Full sweep (~13 min):** `[4.5, 5.0, 5.5, 6.0, 6.5, 7.0]` br/min.
     - **Quick sweep (~7 min):** `[4.5, 5.5, 6.5]` br/min.
   - Drops leading **`transientDropSeconds = 30 s`** per pace; cleans steady-window beats (`300 < rrMs < 2000` + `HRVAnalyzer.cleanRR`, requiring `cleanMs.count >= minBeatsPerPace`).
   - Buckets beats into paced cycles `idx = Int(Double(beat.ts - firstTs) / cycleSec)` and computes per-cycle peak-to-trough instantaneous HR swing $\Delta\text{IHR}_c = \max_{b \in c}(60000/RR_b) - \min_{b \in c}(60000/RR_b)$ (`>= 2` beats/cycle).
   - Requires `scoredCycles >= 3` (`minCyclesPerPace = 3`) $\implies \text{rsaAmplitude} = \text{mean}(\Delta\text{IHR}_c)$.
   - Across the sweep, requires **`scored.count >= 3`** (`minScoredPaces = 3`), else falls back to `fallbackBpm = 5.5` (`didLock = false`). Winner maximizes `rsaAmplitude` (tie-break: higher `rmssd`, then lower `bpm`), persisted to `UserDefaults` `"biofeedback.resonanceBpm"`.
3. **L2 `Calm me` Below-HR Metronome (`HRDownPacer`):**
   - Entry gate: bonded strap + live HR $H_0 \in [55, 120]\text{ bpm}$. Max duration `maxDurationSeconds = 180 s` (`3 min`); auto-stops early with `.settled` when `currentHR <= calmTargetBpm` (`60.0 bpm`).
   - Linearly ramps offset $\Delta(t)$ from `startDeltaBpm = 3.0` to `maxDeltaBpm = 8.0` over `deltaRampSeconds = 120.0 s`:
     $$\Delta(t) = 3.0 + 5.0 \times \text{clamp}\!\left(\frac{t}{120.0},\ 0.0,\ 1.0\right)$$
   - Target rate (floored at `hrFloorBpm = 50.0 bpm` and strictly below live HR):
     $$T(t) = \min\!\big(\max(50.0,\ \text{currentHR} - \Delta(t)),\ \max(50.0,\ \text{currentHR} - 1.0)\big), \qquad \text{intervalMs} = \text{round}\!\left(\frac{60000}{T(t)}\right)$$
   - Fires `loops = 1` light buzz per `intervalMs`.
4. **L3 Passive Stress-Onset Breathing Nudge (`StressOnsetDetector`):**
   - Tracks 60-beat fast RMSSD (`fastWindowBeats = 60`) against a slow EMA baseline (`baselineEmaAlpha = 0.98`: $B_t = 0.98 B_{t-1} + 0.02\,\text{RMSSD}_{\text{fast}}$).
   - Fires a `loops = 1` buzz + 1-minute resonance breathing prompt when $\text{RMSSD}_{\text{fast}} < 0.60 \times B_t$ (`dropRatio = 0.6`) on a fresh downward edge sustained for **`sustainSeconds = 60 s`**, while `55 <= currentHR <= 100 bpm`, wrist motion `< SedentaryDetector.defaultMoveThresholdG` (exercise gate), outside quiet hours (`22:00–07:00`), and $\ge 900\text{ s}$ (`15 min`) since last fire.

---

### 5.2 `edge` Guided Breathing (`Mind` / `CalmBreathing`), Spectral Coherence & Alertness Forecast

- **Sources:**
  - Phase & interval engine: `edge-main/lib/stress/breath_phases.dart` (`BreathPhaseKind`, `BreathPattern`, `kBreathPatterns`, `phaseAt`, `intervalPattern`)
  - Session controller & haptics: `edge-main/lib/state/breathing_controller.dart` (`BreathingController`) and `edge-main/lib/ble/ble_engine.dart` (`buzzPattern`)
  - UI & 3-pace sweep: `edge-main/lib/ui2/screens/calm_breathing.dart` (`CalmBreathing`, `kPaceSweepRates`, `sweepWinner`, `agreedPace`), `edge-main/lib/ui2/screens/wellness_screen.dart` (`WellnessScreen` `Mind` tab)
  - McCraty Lomb–Scargle coherence: `edge-main/packages/openstrap_analytics/lib/src/onehz/clinical/cardiac_coherence.dart` (`cardiacCoherence`, `CardiacCoherence`) and `edge-main/lib/data/local_repository_impl.dart` (`_breathingCoherenceCompute`)
  - Pre/post quiet-window Wilcoxon test & storage: `edge-main/lib/stress/session_effect.dart` (`breathingEffect`, `kBreathingWindow`, `kBreathingEffectPairs`) and `edge-main/lib/data/db.dart` (`breathing_session`)
  - Three-Process alertness forecast: `edge-main/packages/openstrap_analytics/lib/src/onehz/human/alertness_forecast.dart` (`alertnessForecast`, `AlertnessForecast`) and `edge-main/lib/ui2/screens/circadian_detail.dart`

#### 1. Supported Protocols, Phase Timings, Strap Haptics & SQLite DDL
Session lengths in `CalmBreathing`: `2 min`, `5 min`, `10 min`, rounded to whole breath cycles `rounds = round(minutes * 60 / cycleSeconds)` so a session never cuts off mid-breath (`seconds >= 60`, clamped to `target`, required to persist).

| Key (`pattern.key`) | Label | Exact Phases (`kind: seconds`) | Cycle (`s`) / Rate (`br/min`) | `pacedHz` | `coherenceRated` |
|---|---|---|---|---|---|
| `resonance` *(or `resonance_X_Y`)* | Resonance | `inhale: 5.45` $\to$ `exhale: 5.45` *(or `30/rate` each)* | `10.90 s` / `5.50` | `0.0917 Hz` | **`true`** |
| `box` | Box | `inhale: 4.0` $\to$ `holdIn: 4.0` $\to$ `exhale: 4.0` $\to$ `holdOut: 4.0` | `16.0 s` / `3.75` | `0.0625 Hz` | `false` |
| `four_seven_eight` | 4-7-8 | `inhale: 4.0` $\to$ `holdIn: 7.0` $\to$ `exhale: 8.0` | `19.0 s` / `3.16` | `0.0526 Hz` | `false` |
| `extended_exhale` | Long exhale | `inhale: 4.0` $\to$ `exhale: 8.0` | `12.0 s` / `5.00` | `0.0833 Hz` | `false` |
| `interval` *(shared engine)* | Interval | `work: workSec` $\to$ `rest: restSec` | `work + rest` | — | `false` |

- **Strap Haptic Mapping (`BreathingController.buzzBreathPhase` $\to$ `BleEngine._sendBuzz`):**
  - **Gen4 (`0x4F` `runHapticsPattern`, payload `[pattern, 0, 0, 0, 0]`):** `inhale` / `work` $\to$ `pattern = 1`; `exhale` / `rest` $\to$ `pattern = 0`; `holdIn` / `holdOut` $\to$ `pattern = 2`; session complete $\to$ `pattern = 4`.
  - **Gen5 (`0x13` `runHapticPatternMaverick`):** plays fixed 12-byte Maverick `[0x01, 47, 152, 0×8, loop]` waveform on each transition.
  - **No audio cues** in `edge`; iOS Live Activity updates via `BreathingLiveActivity` (`ios/BreathingLiveActivityBridge.swift`).
- **`breathing_session` SQLite DDL (`LocalDb._createBreathingSessions`):**
  ```sql
  CREATE TABLE IF NOT EXISTS breathing_session (
    started_at INTEGER PRIMARY KEY,
    ended_at   INTEGER NOT NULL,
    pattern    TEXT NOT NULL,
    seconds    INTEGER NOT NULL,
    coherence  REAL,
    confidence REAL,
    pre_rmssd  REAL,
    post_rmssd REAL
  );
  ```

#### 2. Spectral Cardiac Coherence (`cardiacCoherence`, McCraty & Zayas 2014) & Pace Sweep
Recomputed every **`20 s`** (`_breathingRecomputeInterval`) over **all** live `0x28`/`R10` R-R frames accumulated since session start (only persisted when `pattern.coherenceRated == true`):
1. Clean live beats via `correctRr(rrMs, rrTsMs: rrTsMs)`. Require **`nnMs.length >= 20`** and **`spanSec >= 30 s`**.
2. Compute Lomb–Scargle PSD on a **`400`-point** frequency grid from `totalLoHz = clamp(1.0 / spanSec, 0.0033, 0.04) Hz` to `totalHiHz = 0.40 Hz`.
3. Find dominant peak $f_{\text{peak}}$ inside `[0.04, 0.26] Hz`. Integrate peak-window power (`±0.015 Hz`) and total power:
   $$P_{\text{peak}} = \int_{\max(f_{\text{lo}},\,f_{\text{peak}}-0.015)}^{\min(0.40,\,f_{\text{peak}}+0.015)} \text{PSD}(f)\,df, \qquad P_{\text{tot}} = \int_{f_{\text{lo}}}^{0.40} \text{PSD}(f)\,df$$
4. Require $P_{\text{tot}} - P_{\text{peak}} > 0$. Compute ratio, `0–100` saturating score, and pace-entrainment confidence (`onPace = |peakHz - pacedHz| < 0.02 Hz`):
   $$\text{ratio} = \frac{P_{\text{peak}}}{P_{\text{tot}} - P_{\text{peak}}}, \qquad \text{score} = \frac{100 \times \text{ratio}}{\text{ratio} + 1}, \qquad \text{conf} = \text{clamp}\!\left(\text{clamp}\!\left(\frac{\text{spanSec}}{180}, 0.3, 1.0\right) \times (\text{onPace} ? 1.0 : 0.85),\ 0.2, 0.9\right)$$
5. **Personal Pace Sweep (`RESP-06`, `CalmBreathing`):** Steps through **`kPaceSweepRates = [6.5, 5.5, 4.5]` br/min** at **`2 min` per block** (`6 min` total). Requires all 3 blocks to score with a strict unique maximum (`sweepWinner`), and updates the user's default resonance rate (`agreedPace` on profile `'breath_pace_wins'`) **only when 2 consecutive completed sweeps agree on the exact same rate**.
6. **Pre/Post Quiet-Window Wilcoxon Effect (`MIND-06`, `session_effect.dart`):** Optional **`2 min` (`kBreathingWindow`)** unpaced quiet windows before and after pacing record `pre_rmssd` and `post_rmssd`. Across **`>= 12` paired sessions** (`kBreathingEffectPairs = 12`), runs a two-sided tie-corrected, continuity-corrected Wilcoxon signed-rank normal approximation on $d_i = \text{post}_i - \text{pre}_i$, reporting a directional shift iff $p < 0.05$.

#### 3. Three-Process Alertness Curve (`alertnessForecast`, Åkerstedt & Folkard / Ingre 2014)
- **Strict No-Score Contract:** Outputs **only** a day-normalized unitless curve `shape` $\in [0, 1]$ at `0.25 h` (`15 min`) steps plus the lowest 2-hour `troughLabel` (`confidence = 0.35`)—never a `0–100` alertness score. Abstains if `wakeLocalHour` or `sleepDurationHours` is missing.
- **Parameters:** $S_u = 14.3$, $S_l = 2.4$, $\tau_w = 1 / 0.0353 \approx 28.33\text{ h}$, $\tau_s = 1 / 0.3813 \approx 2.62\text{ h}$, $C_a = 2.5$, $U_a = 0.5$, $U_m = -0.5$, $W_c = 5.72$, $\tau_{\text{inertia}} = 0.67\text{ h}$, acrophase $p = \text{circadianAcrophaseHours} ?? 16.8\text{ h}$.
- **Simulation over $t_i = \text{wakeLocalHour} + 0.25 i$ up to $H = \max(3.0,\ \min(18.0,\ 24.0 - \text{sleepDurationHours}))$:**
  - Initial homeostat at wake: $S_0 = 14.3 - (14.3 - 2.4)\,e^{-\text{sleepDurationHours} / \tau_s}$.
  - Step update ($\Delta t = 0.25\text{ h}$): if inside a `DaytimeSleepWindow` nap, $S_i = 14.3 - (14.3 - S_{i-1})e^{-\Delta t / \tau_s}$; else $S_i = 2.4 + (S_{i-1} - 2.4)e^{-\Delta t / \tau_w}$.
  - Circadian ($24\text{ h}$), Ultradian post-lunch dip ($12\text{ h}$, trough $3\text{ h}$ before $p$), and Sleep Inertia:
    $$C_i = 2.5\cos\!\left(\frac{2\pi(\text{clock}_i - p)}{24}\right), \quad U_i = -0.5 - 0.5\cos\!\left(\frac{2\pi(\text{clock}_i - (p - 3.0))}{12}\right), \quad W_i = 5.72\,e^{-(0.25 i) / 0.67}$$
  - Raw alertness $A_i = S_i + C_i + U_i - W_i$, min-max normalized to `shape[i] = (A_i - min A) / (max A - min A)`. Excluding the first `1.0 h` (sleep inertia), finds the minimum-sum `2.0 h` (`8`-step) window as `[troughStartHour, troughEndHour]`.

---

### 5.3 Exercise / GPS Workout $\text{VO}_2\max$ (`noop` vs `edge`)

#### 1. `noop`: No GPS-Pace $\text{VO}_2\max$ — Resting Uth Anchor for Fitness-Adjusted Keytel Calories
- **Sources:**
  - GPS recorder & filter: `noop-main/Strand/App/GpsWorkoutRecorder.swift` (`RouteMath`, `TrackFilter`)
  - Bout $\text{VO}_2\max$ & calorie model: `noop-main/Packages/StrandAnalytics/Sources/StrandAnalytics/WorkoutDetector.swift` (`Calories.vo2maxFor`, `Calories.activeKcalPerS`, `Calories.estimateBoutCalories`)
- **Exact Behavior:**
  - `GpsWorkoutRecorder` filters CoreLocation fixes (`0 <= accuracyM <= 50 m`, Haversine leg speed `<= 12 m/s`), computes total distance and `paceSecPerKm`, and encodes precision-5 polylines into `RouteStore`, **without computing any running/pace $\text{VO}_2\max$**.
  - Inside `WorkoutDetector` (`Calories.estimateBoutCalories`), `Calories.vo2maxFor(hrmax:restingHR:)` computes the **resting Uth–Sørensen (2004) HR-ratio** once per bout (when `restingHR > 0` and `hrmax > 0`):
    $$\text{VO}_{2\max,\text{Uth}} = 15.3 \times \frac{\text{HR}_{\max}}{\text{HR}_{\text{rest}}}$$
  - When present, `activeKcalPerS` switches from the fitness-blind Keytel equation to the **Keytel et al. (2005) fitness-adjusted active energy equation** above `activeThreshold = RHR + 0.30 * (HRmax - RHR)` (sample duration capped at `mergeGapS = 150 s`, `workoutDivisor = 251.04 = 60 * 4.184`):
    $$\dot{E}_{\text{kJ/min}} = c_{\text{HR}}\min(\text{HR}, \text{HR}_{\max}) + c_{\text{VO2}}\,\text{VO}_{2\max,\text{Uth}} + c_W\,\text{weightKg} + c_A\,\text{age} + c_\alpha, \qquad \dot{E}_{\text{kcal/s}} = \frac{\max(0,\ \dot{E}_{\text{kJ/min}})}{251.04}$$
    - **Male:** $(c_{\text{HR}}, c_{\text{VO2}}, c_W, c_A, c_\alpha) = (0.634,\ 0.404,\ 0.394,\ 0.271,\ -95.7735)$
    - **Female:** $(c_{\text{HR}}, c_{\text{VO2}}, c_W, c_A, c_\alpha) = (0.450,\ 0.380,\ 0.103,\ 0.274,\ -59.3954)$
    - **Non-binary (midpoint):** $(c_{\text{HR}}, c_{\text{VO2}}, c_W, c_A, c_\alpha) = (0.542,\ 0.392,\ 0.2485,\ 0.2725,\ -77.58445)$

#### 2. `edge`: True Submaximal GPS 1-km Split $\text{VO}_2\max$ (`vo2maxSubmaxEstimate`)
- **Sources:**
  - ACSM + Swain estimator: `edge-main/packages/openstrap_analytics/lib/src/onehz/clinical/vo2max.dart` (`vo2maxSubmaxEstimate`, `vo2maxMinBoutSec`, `vo2maxMinHrr`, `vo2maxMaxHrr`, `vo2maxRunThresholdMps`)
  - GPS split selector & session backfill: `edge-main/lib/data/local_repository_impl.dart` (`LocalRepositoryImpl._submaxVo2maxFromSplits`, `_netElevation`)
- **Split Selection & Persistence (`_submaxVo2maxFromSplits`):**
  1. Partition the session's `workout_route` GPS points and 1 Hz HR samples into `1000 m` splits (`rmath.computeSplits`), keeping only full splits (`meters >= 999 m`).
  2. Pick the full 1-km split with the **longest `durationSec`** (`speedMps = best.meters / best.durationSec`, `avgHrBpm = best.avgHr`).
  3. Compute net elevation across that split's `[startMs, endMs]` (`lastAlt - firstAlt` when both endpoints have GPS altitude, never summed point-to-point noise): $\text{gradePercent} = (\Delta\text{alt} / \text{meters}) \times 100$.
  4. Backfill `sessions.vo2max_estimate` once when `vo2maxSubmaxEstimate` is present.
- **Exact Gates & Equations (`vo2maxSubmaxEstimate`):**
  - **Gates:**
    1. `boutDurationSec >= 300 s` (`vo2maxMinBoutSec = 5 min`, steady-state HR floor).
    2. `speedMps > 0` and finite.
    3. `hrReserve = hrMaxBpm - restingHrBpm >= 20 bpm` (real wearer anchors required; never population RHR defaults).
    4. Fractional HR reserve $\% \text{HRR} = (\text{avgHrBpm} - \text{restingHrBpm}) / \text{hrReserve}$ must sit inside **`[0.40, 0.90]`** (`vo2maxMinHrr = 0.40`, `vo2maxMaxHrr = 0.90`).
  - **ACSM Submaximal Oxygen Cost ($\text{mL}\cdot\text{kg}^{-1}\cdot\text{min}^{-1}$):** Let $v = 60 \times \text{speedMps}$ ($\text{m/min}$) and $G = (\text{gradePercent} ?? 0) / 100$:
    $$\text{VO}_{2,\text{submax}} = \begin{cases} 0.2 v + 0.9 v G + 3.5 & \text{if } \text{speedMps} \ge 2.0\text{ m/s (running)} \\ 0.1 v + 1.8 v G + 3.5 & \text{if } \text{speedMps} < 2.0\text{ m/s (walking)} \end{cases}$$
  - **Swain & Leutholtz (1997) $\% \text{HRR} \approx \% \text{VO}_2\text{R}$ Extrapolation:**
    $$\text{VO}_{2\max} = 3.5 + \frac{\text{VO}_{2,\text{submax}} - 3.5}{\% \text{HRR}}$$
  - **Plausibility & Confidence:** Refuse unless $3.5 < \text{VO}_{2\max} \le 95.0$. Confidence peaks at `0.60` at band center $\% \text{HRR} = 0.65$ and tapers linearly to `0.35` at `0.40`/`0.90`:
    $$\text{conf} = \text{clamp}\!\left(0.60 - 0.25 \times \frac{|\% \text{HRR} - 0.65|}{0.25},\ 0.25,\ 0.60\right)$$

