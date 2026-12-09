1. **Supply reservations are settled by amount, and the "settle only once" rule is checked outside Station**

   - **Element**: `Station.reserveSupply(amount)` / `releaseSupply(amount)` / `consumeSupply(amount)`, `Station.completeBuild(facility)`, `TaskDispatcher.settleReservation(taskId, outcome)`, `Task.reservedSupply`.
   - **Principle**: Information hiding; coupling. This touches **D1**.
   - **Why it matters**:
     - The design says "每筆預留只結算一次，由 TaskDispatcher 依 Task.reservedSupply 檢查" and "SupplyStock 的 release() 與 consume() 只檢查 reserved ≥ amount". So the stock only protects the total `0 ≤ R ≤ F`. It does not protect each reservation.
     - There are also two ways to settle a BUILD reservation. Workflow step 3 says `completeBuild()` itself calls `SupplyStock.consume(spec.buildCost)`. IF-03 also gives TaskDispatcher `consumeSupply(amount)` and `settleReservation(taskId, outcome)`.
     - If both paths run, the build cost is taken twice. The second `consume` succeeds without any error whenever another reservation exists, such as a colonist's EAT reservation. That colonist's food then disappears.
     - D1's goal ("同一筆物資不會被重複占用") is only half inside Station. I think the trade-off is wrong here: the invariant D1 is meant to protect depends on member B's caller code.
   - **Concrete change**:
     - `reserveSupply(amount)` returns a small `SupplyReservation` object (`amount`, `settled`), or `null` on failure.
     - Replace the amount-based methods with `consumeSupply(reservation) -> bool` and `releaseSupply(reservation) -> bool`. Both refuse a reservation that is already settled.
     - `Task.reservedSupply: int` becomes `Task.reservation: SupplyReservation`.
     - Write down one settlement path for BUILD. For example, `completeBuild()` / `cancelBuild()` settle the reservation stored with the facility, and `settleReservation()` is used only for EAT.
   - **Regression unit test**:
     ```gdscript
     func test_reservation_cannot_be_settled_twice() -> void:
         var station := Station.new(TestConfig.station_with_supply(10))
         var build := station.reserveSupply(3)
         var eat := station.reserveSupply(1)
         assert_bool(station.consumeSupply(build)).is_true()
         assert_bool(station.consumeSupply(build)).is_false()
         var s := station.getSupply()
         assert_int(s.total).is_equal(7)
         assert_int(s.reserved).is_equal(1)   # the EAT reservation is untouched
     ```

2. **Station and TaskDispatcher depend on each other**

   - **Element**: The links `Station ..> TaskDispatcher` and `TaskDispatcher ..> Station` (IF-03), as used by `onFacilityDamaged()` and `requestBuild()`.
   - **Principle**: Coupling; DIP.
   - **Why it matters**:
     - The design calls this "這個雙向依賴是已知的耦合點" but does not deal with it.
     - Station is the domain model for Component 2. It depends on the concrete scheduler of Component 1, which member B owns.
     - Testing `dailyDecay()` or `damageFacilities()` therefore needs a working TaskDispatcher, with Colonists, Tasks and the 1-second delay.
     - `startNewGame()` has a construction-order cycle: one side's reference is `null` for a while.
     - Any change to TaskDispatcher's API forces member A to edit Station.
   - **Concrete change**:
     - Station no longer holds a TaskDispatcher reference. It emits a signal, `signal repair_needed(facility)`.
     - `requestBuild(spec, position)` returns the created facility, or `null`. TaskDispatcher creates the BUILD task itself.
     - TaskDispatcher connects to `repair_needed` when the game is set up.
     - Remove the `Station ..> TaskDispatcher` arrow. TaskDispatcher → Station stays, so the dependency goes one way.
   - **Regression unit test**:
     ```gdscript
     func test_station_works_without_dispatcher_and_signals_repair() -> void:
         var station := TestFactory.station_with_built_facility(Vector2i(0, 0))
         var got := []
         station.repair_needed.connect(func(f): got.append(f))
         station.damageFacilities({station.facilityAt(Vector2i(0, 0)): 10})
         assert_int(got.size()).is_equal(1)
     ```

3. **The repair de-duplication rule needs TaskDispatcher's task state, but Station applies it**

   - **Element**: `Station.onFacilityDamaged(facility)`: "僅在該設施目前尚無有效（未完成且未取消）的 REPAIR 工作時，才…建立 1 項維修工作".
   - **Principle**: Information hiding; cohesion.
   - **Why it matters**:
     - Whether a REPAIR task is "未完成且未取消" is `Task.status`, and Tasks are owned by TaskDispatcher. Station must either read the dispatcher's tasks (more coupling) or keep its own "has repair" flag.
     - The design does not say which. I am not sure which one is intended, so this is an unspecified owner rather than a confirmed bug.
     - If Station keeps a flag, `TaskDispatcher.cancelTask()` does not clear it. After a canceled repair, the facility would never get a repair task again and would decay to 100.
   - **Concrete change**:
     - Move the rule to the owner of the task state: `TaskDispatcher.requestRepair(facility) -> Task`. It returns the existing active REPAIR task for that target, or creates one.
     - `Station.onFacilityDamaged()` only emits `repair_needed` (see issue 2) and keeps no flag.
   - **Regression unit test**:
     ```gdscript
     func test_repair_request_is_idempotent_until_canceled() -> void:
         var d := TestFactory.dispatcher()
         var f := TestFactory.built_facility()
         var t1 := d.requestRepair(f)
         assert_object(d.requestRepair(f)).is_same(t1)
         d.cancelTask(t1.id)
         assert_object(d.requestRepair(f)).is_not_same(t1)
     ```

4. **Station is one wide interface used by four different clients**

   - **Element**: `Station`, with 20 public methods.
   - **Principle**: ISP; SRP and cohesion. This touches **D1**.
   - **Why it matters**:
     - Each client uses only a separate slice of Station:
       - TaskDispatcher uses supply, build, repair and operator methods.
       - Crises use `get*Facilities()` and `damageFacilities()`.
       - GameClock and CrisisManager use `integrity`, `isCommDown()`, `getSupply()`, `getAutoCount()` and `dailyDecay()`.
       - The UI uses IF-05.
     - Because every client gets the full object, the UI or a Crisis can call `reserveSupply()` or `completeBuild()`. D1 forbids this only in prose.
     - D1 names the trade-off ("有變成 god class 的風險"). I think it accepts more than it needs to. Information hiding requires one owner, not one wide interface. Narrow views keep D1's benefit.
   - **Concrete change**:
     - Keep Station as the only owner.
     - Add thin `RefCounted` views that forward only allowed calls: `StationStatus` (read-only IF-05/IF-08 queries), `CrisisTargets` (candidate lists and `damageFacilities`), `SupplyPort`, `ConstructionPort`.
     - Inject the matching view into each client instead of `Station`.
     - Later, and optional: move `dailyDecay` / `damageFacilities` / `computeIntegrity` into an internal `FacilityDamage` helper.
   - **Regression unit test**:
     ```gdscript
     func test_crisis_view_exposes_no_supply_or_build_methods() -> void:
         var view := CrisisTargets.new(TestFactory.station())
         for m in ["reserveSupply", "consumeSupply", "completeBuild", "assignOperator"]:
             assert_bool(view.has_method(m)).is_false()
     ```

5. **`produce()` and `isAssignable()` exist only on some subclasses, so callers have to check the type**

   - **Element**: `ManualFacility.produce()` / `isAssignable()`, `AutoFacility.produce()`, `FunctionFacility`, `Station.assignOperator()`, `Station.getAutoCount()`.
   - **Principle**: LSP and OCP. This touches **D2**.
   - **Why it matters**:
     - D2 itself says "呼叫端要先判斷設施類別". `assignOperator()` must reject "非 ManualFacility". IF-03's `isAssignable` is "僅 ManualFacility 具備".
     - A `Facility` cannot be swapped for its subclasses at those call sites, so every new category means editing each type check.
     - The class (subclass) is also stored twice, as the subclass and as `spec.category`. It is unclear which one `getAutoCount()` and the production loop should test.
     - No method in the design calls `produce()`; Station has nothing like a daily production step. I may have missed this, so please confirm who collects production.
     - I agree with inheritance for three fixed kinds (KISS). I disagree only with the "callers check the type" half of the trade-off, because it costs very little to avoid.
   - **Concrete change**:
     - On `Facility`, declare `produce() -> int` (returns 0), `isAssignable() -> bool` (returns false) and `countsAsAutomation() -> bool` (returns false). Subclasses override them.
     - Add `Station.collectProduction() -> int`, which sums `produce()` with no branching.
     - `getAutoCount()` uses `countsAsAutomation()`.
   - **Regression unit test**:
     ```gdscript
     func test_every_facility_answers_produce_and_isAssignable() -> void:
         for f in [TestFactory.manual(), TestFactory.auto(), TestFactory.function()]:
             assert_bool(f.has_method("produce") and f.has_method("isAssignable")).is_true()
         var fn := TestFactory.function()
         assert_int(fn.produce()).is_equal(0)
         assert_bool(TestFactory.station().assignOperator(fn, TestFactory.colonist())).is_false()
     ```

6. **`Facility.neighbors()` needs the station map**

   - **Element**: `Facility.neighbors()` ("回傳地圖上相鄰的已建成設施"); MeteorStrike calling `target.neighbors()`.
   - **Principle**: Coupling; information hiding (Law of Demeter, which **D1** cites).
   - **Why it matters**:
     - A Facility stores only `position`. To find its built neighbours it needs a reference back to Station's facility collection.
     - That back-reference is not in the diagram, and it turns `Station *-- Facility` into a two-way link.
     - A Facility can no longer be built or tested alone.
     - MeteorStrike walks the Facility graph itself, which goes against D1's "only through Station".
   - **Concrete change**:
     - Remove `Facility.neighbors()`. Add `Station.getNeighbors(facility) -> Array`, which Station computes from the grid it owns.
     - `dailyDecay()` and MeteorStrike (through the `CrisisTargets` view in issue 4) use it.
     - Write down the adjacency rule (4- or 8-neighbour). The design does not say which.
   - **Regression unit test**:
     ```gdscript
     func test_neighbors_come_from_station_and_skip_unbuilt() -> void:
         var s := TestFactory.station_with(
             [[Vector2i(0,0), true], [Vector2i(1,0), true], [Vector2i(0,1), false]])
         var n := s.getNeighbors(s.facilityAt(Vector2i(0,0)))
         assert_array(n).has_size(1)
         assert_bool(Facility.new(TestFactory.spec()).has_method("neighbors")).is_false()
     ```

7. **Live Facility objects with public mutators go out to crises and the UI**

   - **Element**: `getBuiltFacilities()` / `getOperatingFacilities()` / `getCommFacilities()` / `getDamagedFacilities()` returning `List<Facility>` (also through IF-05 to the UI); the public `Facility.takeDamage()` / `repair()`; Station setting "facility.built = true" although `built` is private.
   - **Principle**: Information hiding. This touches **D1**.
   - **Why it matters**:
     - GDScript does not enforce `-` visibility. D1's rule "不直接呼叫 Facility.takeDamage()" holds only by convention, while every client is handed objects that have the forbidden method.
     - A crisis or UI handler that calls `takeDamage()` skips `computeIntegrity()` and the creation of a repair task. That is the exact bug D1 exists to prevent, and nothing would report it.
   - **Concrete change** (pick one):
     - (a) Crisis candidates and IF-05 return a read-only `FacilityView` snapshot (`id`, `name`, `category`, `position`, `damage`, `operating`). `damageFacilities()` takes view ids.
     - (b) Cheaper: rename the mutators `_take_damage()`, `_repair()`, `_mark_built()` (the GDScript private convention), document "Station only", and add the test below.
   - **Regression unit test**:
     ```gdscript
     func test_damaged_list_is_read_only_snapshot() -> void:
         var s := TestFactory.station_with_damaged_facility(30)
         var before := s.computeIntegrity()
         var v = s.getDamagedFacilities()[0]
         assert_bool(v.has_method("takeDamage")).is_false()
         v.damage = 100            # mutating the snapshot ...
         assert_float(s.computeIntegrity()).is_equal(before)   # ... changes nothing
     ```

8. **The FR-STN-18 per-event cap needs `k`, but each crisis applies it**

   - **Element**: "單一危機事件…實際 damage 增量加總上限為 20 / k = 100 點" and "實作 `Crisis.severity` 的換算時要遵守", spread over MeteorStrike, CommInterference and EquipmentFailure.
   - **Principle**: Information hiding; cohesion. This touches **D4**.
   - **Why it matters**:
     - D4 hides `k` inside `computeIntegrity()` and the config, but the cap in damage points is `20/k`. Three Crisis subclasses would have to know `k`.
     - D4 expects `k` to be tuned in playtesting. If it changes to 0.25 and one subclass still caps at 100, a single meteor removes 25 points and breaks FR-STN-18.
     - The *actual* increase is reduced at 100 per facility, and only Station knows that.
     - I am not questioning the D4 formula, which is human-owned. I only mean that the limit derived from it should live where `k` lives. That supports D4's own aim, "調整只改一處".
   - **Concrete change**:
     - `Station.damageFacilities(damages) -> int` works out the actual increases. If their sum would lower integrity by more than `maxDropPerEvent` (20, from config), it reduces them to fit, then returns the damage actually applied.
     - Crises stop doing their own cap arithmetic. Severity accounting uses the returned value.
   - **Regression unit test**:
     ```gdscript
     func test_single_event_drop_capped_even_when_k_changes() -> void:
         var s := TestFactory.station_with_n_built(3, TestConfig.with_k(0.25))
         var before := s.computeIntegrity()
         s.damageFacilities(TestFactory.damage_all(s, 50))   # 150 points requested
         assert_float(before - s.computeIntegrity()).is_less_equal(20.0)
     ```

9. **`Crisis.apply()` has no inputs and no way to report "no target"**

   - **Element**: `Crisis.apply()` (abstract, no parameters); "用 CrisisManager 以 seed 建立的亂數產生器挑出目標"; "沒有目標時改抽其他危機".
   - **Principle**: DIP; coupling.
   - **Why it matters**:
     - Subclasses need different things: Station targets, the seeded RNG, the list of living colonists. With no parameters they must get them from globals (autoload) or keep their own references. The design says neither.
     - If a subclass makes its own `RandomNumberGenerator`, NFR-08 reproducibility breaks without anyone noticing.
     - `apply()` returns nothing, so Wave cannot tell that there was "no target" and cannot redraw the crisis. That fallback rule currently has nowhere to run.
   - **Concrete change**:
     - Change the signature to `apply(ctx: CrisisContext) -> bool`. `CrisisContext` holds `targets` (the issue 4 view), `rng` (CrisisManager's) and `colonists` (living only).
     - `apply()` returns false when there is no valid target.
     - `Wave.trigger()` asks CrisisManager to redraw with the same `rng`.
   - **Regression unit test**:
     ```gdscript
     func test_equipment_failure_without_target_reports_false_and_is_deterministic() -> void:
         var ctx := TestFactory.crisis_ctx(station_with_no_operating := true, seed := 7)
         assert_bool(EquipmentFailure.new(10).apply(ctx)).is_false()
         var a := TestFactory.run_wave(seed := 7); var b := TestFactory.run_wave(seed := 7)
         assert_array(a.damaged_ids).is_equal(b.damaged_ids)
     ```

10. **`Wave.trigger()` has to call back into GameClock and the UI**

    - **Element**: `Wave.trigger()`, together with "每個單一事件處理完畢立即執行 checkFailure()…並以 break 中止本波次後續事件", "Wave 於危機實際發生後送出 UI-11 提醒" and "GameClock 不直接操作 Wave".
    - **Principle**: Coupling; DIP.
    - **Why it matters**:
      - The loop over crises is inside `Wave.trigger()`, but `checkFailure()` and `endGame()` belong to GameClock.
      - Wave therefore needs references to GameClock and to the UI. That makes a cycle, GameClock → CrisisManager → Wave → GameClock, which the diagram does not show.
      - Wave cannot be unit-tested without a GameClock.
      - Someone may forget the `break`, and then damage keeps being applied after LOST.
    - **Concrete change**:
      - `Wave.trigger(ctx, should_stop: Callable)` emits `signal crisis_applied(crisis)` after each event and calls `should_stop` after each event.
      - GameClock passes `func(): return checkFailure()` through `CrisisManager.tick()`.
      - The UI connects to `crisis_applied` for UI-11.
      - Wave holds no references to GameClock or the UI.
    - **Regression unit test**:
      ```gdscript
      func test_wave_stops_after_event_that_ends_game() -> void:
          var w := Wave.new(1, 5.0, [SpyCrisis.new(), SpyCrisis.new(), SpyCrisis.new()])
          w.trigger(TestFactory.crisis_ctx(), func(): return true)
          assert_int(SpyCrisis.applied_count).is_equal(1)
      ```

11. **GameClock has too many jobs**

    - **Element**: `GameClock`, with `tick`, `commDownSeconds`, `checkFailure()`, `endGame()`, Settlement creation and `startNewGame()`.
    - **Principle**: SRP; cohesion; coupling.
    - **Why it matters**:
      - GameClock keeps time, applies the failure thresholds (25 %, 120 s, 0 alive), builds the Settlement (which needs `builtCount`, `autoCount`, `integrity` and `aliveColonists`), and resets the whole game.
      - `startNewGame()` has to rebuild Station, the colonists, TaskDispatcher and CrisisManager, so GameClock depends on every component.
      - The boundary rules ("剛好 25% 不觸發", "119 秒不觸發") can only be tested by driving a full clock.
    - **Concrete change**:
      - Extract a pure `FailureRules.evaluate(integrity, commDownSeconds, aliveColonists) -> int` (a FailReason, or -1). Its thresholds come from config. GameClock calls it.
      - Move `startNewGame()` and Settlement assembly to a small `GameSession` composition root.
      - GameClock keeps `day`, `secondsInDay`, `state` and the per-frame order.
    - **Regression unit test**:
      ```gdscript
      func test_failure_rule_boundaries() -> void:
          var r := FailureRules.new(TestConfig.default())
          assert_int(r.evaluate(25.0, 0.0, 3)).is_equal(-1)
          assert_int(r.evaluate(24.99, 0.0, 3)).is_equal(FailReason.STATION_DESTROYED)
          assert_int(r.evaluate(80.0, 119.9, 3)).is_equal(-1)
          assert_int(r.evaluate(80.0, 120.0, 3)).is_equal(FailReason.CONTACT_LOST)
      ```

12. **CrisisManager mixes scheduling, the coefficient policy, metric collection and file I/O**

    - **Element**: `CrisisManager.evaluateDevelopment()`, `onDayEnd()` ("經 IF-08 收集 DevelopmentMetrics") and `writeDebugLog()` (FileAccess).
    - **Principle**: SRP; DIP.
    - **Why it matters**:
      - The double clamp (±0.1 per day, then [0.7, 1.3]) is a key rule from FR-CRI-12/13. Testing it today means building a CrisisManager that reads Station and Colonist and writes a log file.
      - The project's testing standard forbids file I/O in unit tests.
      - CrisisManager also depends on Station and Colonist only to fill the metrics, which GameClock already reads.
    - **Concrete change**:
      - Extract `CoefficientPolicy.next(prev: float, metrics: DevelopmentMetrics) -> float` as a pure function.
      - Inject a `DebugLogSink`, with a file version for the game and a memory version for tests.
      - Change `onDayEnd(d)` to `onDayEnd(d, metrics)` so the caller passes the metrics. Remove `CrisisManager ..> Station` and `..> Colonist`.
    - **Regression unit test**:
      ```gdscript
      func test_coefficient_step_then_global_clamp() -> void:
          var p := CoefficientPolicy.new(StubRaw.returning(1.5))
          assert_float(p.next(1.0, TestFactory.metrics())).is_equal_approx(1.1, 0.0001)
          assert_float(p.next(1.25, TestFactory.metrics())).is_equal_approx(1.3, 0.0001)
      ```

13. **Colonist exposes every state field for writing, and the alive count is computed in several places**

    - **Element**: `Colonist` with public `+int hp`, `+bool isAlive`, `+bool isCollapsed` and `+int currentCrisisImpact`; `aliveColonists` computed by GameClock, CrisisManager and the Settlement builder.
    - **Principle**: Information hiding; cohesion.
    - **Why it matters**:
      - `currentCrisisImpact` must equal `max(0, L − tolerance)`, and `isAlive` must agree with `hp`. Any class can overwrite either one, for example the dispatcher setting `isCollapsed = false` while stress is still 50 or more.
      - Three separate loops count `isAlive`. If one of them adds a filter (for example "collapsed counts as dead"), FR-CORE-10 failure and FR-CRI-11 evaluation will disagree.
    - **Concrete change**:
      - Make the fields private and add getters (`getHp()`, `isAlive()`, `isCollapsed()`).
      - Only `updateVitals()` and `receiveCrisis()` change them.
      - Add `ColonistRoster.aliveCount()` as the single IF-08 source, used by GameClock, CrisisManager and Settlement.
    - **Regression unit test**:
      ```gdscript
      func test_alive_state_only_changes_through_vitals() -> void:
          var c := TestFactory.colonist_starving()
          c.updateVitals(TestConfig.seconds_to_starve())
          assert_bool(c.isAlive()).is_false()
          var roster := ColonistRoster.new([c, TestFactory.colonist()])
          assert_int(roster.aliveCount()).is_equal(1)
          assert_bool("isAlive" in c.get_property_list().map(func(p): return p.name)).is_false()
      ```

14. **Three classes change a Task's state, and none of them owns the legal transitions**

    - **Element**: `Colonist.startTask()` / `pauseCurrentTask()` / `resumeTask(task)`, `TaskDispatcher.interruptAndSaveProgress()` / `resumeTask(taskId)` / `cancelTask()`, `Task.pause()` / `resume()` / `complete()` / `cancel()`, and the public `+TaskStatus status` / `+float progress`.
    - **Principle**: Cohesion; information hiding.
    - **Why it matters**:
      - Three classes can move a Task between its 8 statuses, and the design does not say which transitions are legal.
      - Likely bugs: a COMPLETED task is resumed; a canceled BUILD later reports completion, so `completeBuild()` runs after `cancelBuild()` already released the reservation; Colonist and dispatcher disagree on whether the task is PAUSED.
      - Smaller point: `Task.targetId` is a string, but the diagram draws `Task --> Facility` and the Station API takes a Facility object. Station's API has no id → Facility lookup.
    - **Concrete change**:
      - Make `status` private in Task, with one transition table. `pause()`, `resume()`, `complete()` and `cancel()` return bool and refuse illegal moves.
      - Only TaskDispatcher calls them. Colonist reports progress and finish to the dispatcher and no longer has its own `resumeTask()`.
      - Decide whether Task holds a `Facility` reference or an id (with a matching `Station` lookup).
    - **Regression unit test**:
      ```gdscript
      func test_terminal_task_states_are_final() -> void:
          var t := TestFactory.task(TaskKind.BUILD)
          t.cancel()
          assert_bool(t.complete()).is_false()
          assert_bool(t.resume()).is_false()
          assert_int(t.getStatus()).is_equal(TaskStatus.CANCELED)
      ```

### What is already good

- There is a single `SupplyStock` that owns `0 ≤ reserved ≤ total`, with a two-phase reserve → consume/release flow (D1's core idea). Issues 1 and 4 only tighten its interface.
- D3 keeps data separate from logic: `FacilitySpec`, loaded from config, holds the static values and `Facility` holds only runtime state. This makes balancing easy.
- `dailyDecay()` works from the start-of-day snapshot `d₀`, so the result does not depend on processing order and is easy to test.
- Some values are derived instead of stored: `Task.isSelfCare()` from `kind`, and integrity from one formula in one method (D4). Both remove whole classes of inconsistency.
- `damageFacilities()` handles one event as a batch with one integrity recompute. GameClock never touches `Wave` directly, and all randomness comes from one seeded source.
