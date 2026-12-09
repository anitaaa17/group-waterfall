# Design review request — space-station colony survival game (Godot 4.7.2, GDScript)

You are a senior software design reviewer. You are a REVIEWER, not the author: do not redesign the game and do not write the implementation. Our team owns every design decision; we will accept or reject each of your suggestions ourselves.

Review the design below for these principles only:
- coupling
- cohesion
- information hiding
- SOLID (SRP, OCP, LSP, ISP, DIP)

## What to output

Give 10 to 14 numbered issues, most important first. For EACH issue give exactly these fields:

1. **Element** – the class, method or relationship (use the names in the design).
2. **Principle** – which of the principles above it violates.
3. **Why it matters** – the concrete consequence for this design (a change that becomes hard, a bug that becomes likely), not a generic definition.
4. **Concrete change** – what to change, small enough to do in one pull request. Name the classes/methods that change.
5. **Regression unit test** – one GdUnit4 unit test (name + a few lines of GDScript, or precise steps and assertion) that would fail if the problem came back after the change.

Rules:
- Base every issue on the design text and diagrams given here; quote the member or sentence you mean. If you are unsure whether something is a problem, say so instead of guessing.
- There is no code yet: this is a design-phase review (the team follows a waterfall process; implementation comes later). Review the classes, methods and relationships as specified.
- Chapter 3 lists design decisions the team already made, with their trade-offs. You may still raise an issue that touches them, but then say which decision (D1–D4) it touches and why you think the trade-off is wrong.
- Respect the context: a 2-person student project for a small single-player game. Prefer changes with a good cost/benefit ratio, but do report real problems even if they are costly to fix.
- After the list, add a short "What is already good" section (max 5 bullets) so we know what not to change.

## Context

A single-player 2D space-station colony survival game. The player survives 30 game days (60 s each). The player never controls colonists directly: they submit tasks (build, repair, operate) with priorities, and a dispatcher assigns them to colonists. Crises (meteor strike, comm interference, equipment failure, colonist deterioration) arrive in daily waves whose intensity grows with the day and is adjusted by a hidden coefficient. The run is lost when station integrity < 25 %, comms are down for 120 s, or all colonists die.

The design text below is written in Traditional Chinese. FR-*, NFR-*, IF-* and D-* are requirement / interface ids from the team's SRS.

## Module list and design (from the team's SDS)

### Chapter 2: Software architecture overview (component table)

本文件的頂層元件如下（SRS 的五個子系統合併為三個元件，對應範本的 Component 1～3）：

| 元件 | 主要類別 | 對應 SRS | 負責人 |
| Component 1：殖民者與間接控制 | Colonist、TaskDispatcher、Task、TaskKind、TaskStatus | FR-COL-01～28、FR-CTL-01～14 | member B |
| Component 2：太空站與設施 | Station、SupplyStock、Facility、ManualFacility、AutoFacility、FunctionFacility、FacilitySpec | FR-STN-01～24 | member A |
| Component 3：危機與核心流程 | CrisisManager、Wave、Crisis（四種）、DevelopmentMetrics、GameClock、GameState、FailReason、Settlement | FR-CRI-01～14、FR-CORE-01～15 | member A |
架構圖：[待補] 套件圖／分層圖／介面圖（architecture-overview.mmd）；玩家可執行的操作見使用案例圖 [待補]（usecase.mmd）。

執行環境：PC 單人遊戲，支援 Windows、Linux、macOS。引擎為 Godot 4.7.2 stable（standard 版，非 .NET 版），只使用 GDScript，Renderer 為 Forward+，不需要網路連線（SRS 2.3、VISION §10）。


### Chapter 3: Design decisions and rationale (decisions the team already made)


### 設計決策與理由（Design decisions and rationale）

本章列出 4 個關鍵設計決策（D1～D4）。每個決策註明所依據的 Ch.5 設計原則（[R6]）與取捨（trade-off）；D4 為「人類擁有」的決策，並說明不交給 AI agent 決定的原因。理由取自組內當時實際的考量，並註明對應的 repo 文件。

| # | 決策 | Ch.5 原則 | 理由 | 取捨（trade-off） | 出處與負責人 |
| D1 | Station 是太空站元件的唯一入口：物資的預留、釋放、扣除，以及危機造成的設施損壞，都只能呼叫 Station 的方法（reserveSupply()、releaseSupply()、consumeSupply()、damageFacilities() 等）；其他元件不直接存取 SupplyStock，也不直接呼叫 Facility.takeDamage()。 | 資訊隱藏（information hiding）、Law of Demeter | 建造與進食共用同一份物資，0 ≤ R ≤ F 的不變量只在 SupplyStock 一處維護，同一筆物資不會被重複占用（FR-STN-24）；設施受損後要重算完整度並建立不重複的維修工作（FR-STN-23），集中在 Station 才不會有呼叫端漏做。這也和 Component 1 的 seq-command 物資流程一致。 | Station 有 20 個公開方法（物資、建造、操作者、維修、危機查詢），內聚力下降，有變成 god class 的風險；之後每多一種對設施的操作，都要在 Station 加一個轉手的方法。 | docs/uml/class-station-crisis.md 設計說明「物資庫存只有一份」「危機經 Station 讓設施受損」；SDS 4.2；member A |
| D2 | 設施分類用繼承：抽象類別 Facility 下分 ManualFacility、AutoFacility、FunctionFacility；Station.requestBuild() 只在建立設施時依 spec.category 決定子類別一次。 | KISS；刻意不採用 composition over inheritance | D-STN-1 固定只有三類，行為差異明確；只有人工設施有操作者與可指派狀態（IF-03），用子類別表達最直接。類別以 spec.category 為準，子類別與設定檔不會不一致，新增同類設施只要改設定檔。損壞、維修與完整度只用 Facility 的共同方法，三個子類別可以互相替換（LSP）。 | 放棄組合的彈性：若日後出現兼具兩種行為的設施（例如需要派人看守的功能設施、可切換人工與自動的農田），就得新增子類別或重構成組合式元件。產出 produce() 與可指派 isAssignable() 只在部分子類別，呼叫端要先判斷設施類別。類別資訊同時存在子類別與 spec.category，靠「只在建立時判斷」保持一致。 | docs/uml/class-station-crisis.md 設計說明「設施的分類用繼承表示」；member A |
| D3 | 設施規格與設施分開：名稱、類別、建造成本、每日產出等靜態數值放在 FacilitySpec，由設定檔讀取；Facility 只保存位置、是否建成、損壞程度等執行期狀態。 | 單一職責（SRP）、開放封閉（OCP）、內聚力（cohesion） | NFR-07 要求數值集中在設定檔，不改程式碼就能調整；試玩調整平衡時只改設定檔，不動 Facility 的程式碼。 | 設定檔寫錯時編譯器抓不到，載入時要自行檢查 FR-STN-10（10 × 每日產出 > 建造成本）與 FR-STN-11（自動化農田成本高於人工農田）；讀數值要多經一層（facility.spec.buildCost）。 | docs/uml/class-station-crisis.md 設計說明「設施規格與設施分開」；NFR-07；member A |
| D4（人類擁有） | 太空站完整度用損壞加總，不用平均：完整度 = max(0, 100 − 0.2 × 所有設施損壞程度的總和)，封裝在 Station.computeIntegrity()，係數 0.2 放在設定檔。 | 資訊隱藏（公式只在一個方法裡，調整只改一處）、KISS | SRS 3.2 要求多蓋設施本身不能讓完整度上升；用平均時，玩家多蓋便宜設施就能稀釋損壞、避免失敗，用加總則只能靠維修救回，符合客戶要的「連鎖崩壞」（訪談 #1 A-Q7）。不交給 AI agent 決定的原因：這是遊戲手感與客戶需求的解讀，要靠客戶確認與試玩驗證；AI 審查只能從耦合、內聚等結構原則判斷，看不出遊戲是否好玩，因此 Part B 的建議若涉及這條，由組內與客戶決定。 | 完整度量的是「總共壞了多少」，不是「還剩幾成完好」，大太空站與小太空站壞到同樣程度就一樣會輸；單一事件造成的損壞總和不能超過 100 個百分點（FR-STN-18）。 | docs/uml/class-station-crisis.md 設計說明「完整度的公式」；AI_LOG #19（AI 提案，member A審查取捨後決定）；member A |

### Section 4.2: Component 2 — Station and facilities


##### 元件設計說明（Component design description）

相關圖表：class-station-crisis（太空站與危機類別圖，見附錄 C）。[待補圖：class-station-crisis.mmd 渲染圖]

1. 類別結構與需求實現：本元件負責單一 2D 太空站地圖（FR-STN-01）、設施建造與自動化產出（FR-STN-02～11）、唯一物資庫存與預留（FR-STN-21、22、24）、設施損壞與維修去重（FR-STN-14～17、23）、太空站完整度（FR-STN-12、13、18）及通訊中斷狀態（FR-STN-19、20）。各類別職責如下：

• Station（太空站聚合根）：以組合關係管理地圖上所有 Facility 實例（1 *-- *）與全系統唯一一份 SupplyStock（1 *-- 1，FR-STN-24），並保存太空站完整度 integrity（0%～100%，開局 100%，FR-STN-12）。開新局時負責初始化 10 單位物資、1 座運作中的人工農田與至少 1 座運作中的通訊設施（FR-STN-19、FR-STN-21）；執行期提供 requestBuild(spec, position) 受理建造請求、computeIntegrity() 重算完整度、getDamagedFacilities() 回傳受損設施清單、isCommDown() 判定是否所有通訊設施皆停止運作、onFacilityDamaged(facility) 建立不重複維修工作，以及 dailyDecay() 處理換日連鎖損壞。物資方面，Station 提供 reserveSupply(amount)（回傳是否成功）、releaseSupply(amount)、consumeSupply(amount) 與 getSupply()（回傳總量 F、已預留 R、可用 A），內部再轉給 SupplyStock；其他元件不直接呼叫 SupplyStock。此外，Station 提供 getAutoCount()（已建成的自動化生產設施數，IF-08）、assignOperator(facility, colonist) 與 releaseOperator(facility)（開始／結束操作人工設施，IF-03）、completeBuild(facility)（建造完成，IF-03）、cancelBuild(facility)（取消尚未完成的建造，IF-03）與 completeRepair(facility)（維修完成，內部呼叫 facility.repair()，IF-03）。危機相關：getBuiltFacilities()、getOperatingFacilities()、getCommFacilities()（列出候選設施，供設施類危機挑目標），以及 damageFacilities(damages)（一次處理一個危機事件造成的所有損壞：對每座設施 takeDamage()，有損壞增加時重算一次完整度，再對每座受損設施呼叫 onFacilityDamaged()）。

• SupplyStock（物資庫存）：封裝本遊戲唯一資源「物資（即食物，D-STN-4）」的總量 total（F）與已預留量 reserved（R）。提供 available()（回傳 total - reserved，即 A）、reserve(amount)、release(amount) 與 consume(amount)，集中維護不變量 0 ≤ reserved ≤ total，這些方法只由 Station 呼叫，供建造與殖民者進食共用（FR-STN-03、FR-STN-22、FR-STN-24）。

• FacilitySpec 與 FacilityCategory（設施規格與分類列舉）：FacilitySpec 保存靜態規格資料：名稱 name、分類 FacilityCategory（MANUAL_PRODUCTION、AUTO_PRODUCTION、FUNCTION，FR-STN-04）、建造成本 buildCost 與每日產出 outputPerDay。系統至少定義人工農田、自動化農田與通訊設施三組規格（FR-STN-08）；生產設施規格滿足持續運作 10 個遊戲天內累計產出大於建造成本（10 × outputPerDay > buildCost，FR-STN-10），且自動化農田建造成本高於人工農田（FR-STN-11）。所有規格初值皆由外部設定檔讀取（NFR-07）。設施的類別以 spec.category 為準：Station.requestBuild() 依 spec.category 建立對應的子類別（MANUAL_PRODUCTION → ManualFacility、AUTO_PRODUCTION → AutoFacility、FUNCTION → FunctionFacility），只在建立時判斷一次，因此子類別與 spec.category 一定一致。

• Facility（抽象類別）與三個具體子類別：Facility 定義所有設施共有的執行期狀態：地圖座標 position（Vector2i）、是否已建成 built（bool）與損壞程度 damage（int，0～100）；提供 isOperating()（built == true 且 damage < 100 時為運作中；損壞未達 100% 時運作與產出不受影響，達 100% 停止運作，FR-STN-15）、takeDamage(amount)、repair()（將 damage 歸零，FR-STN-16）與 neighbors()（回傳地圖上相鄰的已建成設施）。三個子類別依 D-STN-1、D-STN-2 區分行為：（1）ManualFacility（人工生產設施）：保存目前操作者 operator（0..1 Colonist），提供 isAssignable()（運作中且 operator 為空，FR-STN-05）與 produce()（運作中且有操作者時產出物資，無操作者或損壞達 100% 時產出為 0，FR-STN-06、09）；（2）AutoFacility（自動化生產設施）：無操作者欄位，只要 isOperating() 為真即由 produce() 持續產出物資（FR-STN-07、09）；（3）FunctionFacility（功能設施，如通訊設施）：不產出物資、不需派人操作，亦不計入自動化設施數量（D-STN-1、IF-08）。

2. 控制邏輯與資料處理：物資異動一律採「先預留、完成後扣除、取消則釋放」的兩階段控制：外部元件不得直接存取 SupplyStock，所有預留、釋放與扣除請求均須透過 Station（經 IF-03）執行，確保同一筆物資不會被建造與進食重複占用。設施損壞與維修採集中去重控制：無論損壞來自危機事件或換日連鎖損壞，皆由 Station 先重算 integrity，再由 onFacilityDamaged() 檢查該設施是否已有未完成的維修工作，僅在尚無有效維修工作時才向 TaskDispatcher 建立 1 筆維修任務，且維修不消耗物資（FR-STN-16、FR-STN-23）。

3. 與其他元件的互動與相依：（1）與 Component 1（殖民者與間接控制）：透過 IF-03 與 TaskDispatcher 雙向交換設施狀態、建造／維修工作及物資預留結算；ManualFacility 持有最多 1 名 Colonist 的操作者關聯；Component 1 的 Task 以 Facility 作為工作目標。Station 與 TaskDispatcher 互相依賴：Station 交出建造與維修工作，TaskDispatcher 回報結果並提出物資請求，兩邊都只經 IF-03 溝通；這個雙向依賴是已知的耦合點。（2）與 Component 3（危機與核心流程）：設施類危機向 Station 取得候選設施，用 CrisisManager 的種子亂數挑出目標後，呼叫 Station.damageFacilities() 施加損壞，不直接呼叫 Facility；GameClock 於換日時呼叫 Station.dailyDecay()，且 GameClock 與 CrisisManager 透過 IF-08 唯讀查詢完整度、通訊中斷狀態、物資存量與自動化設施數量（integrity、isCommDown()、getSupply()、getAutoCount()）。（3）與使用者介面：透過 IF-05 提供完整度、受損設施清單、物資（F／R／A）與通訊中斷狀態。

4. 使用的設計模式與擴充性：（1）多型繼承（Polymorphism）：以抽象類別 Facility 統一管理損壞、維修與相鄰關係，將人工操作、自動產出與純功能運作的差異封裝於三個子類別。（2）規格與實體分離（Type Object / Data-Driven）：將不隨執行期變動的數值抽離至 FacilitySpec 並外置於設定檔（NFR-07），日後新增同類別設施或調整平衡數值時無須修改類別程式碼。（3）外觀與資訊隱藏（Facade / Information Hiding）：以 Station 封裝 SupplyStock 與設施集合，維持單一資源管理邊界。

5. GUI 與多語言支援：本元件屬於領域模型層，不直接包含 GUI 控制元件或畫面繪製邏輯；畫面顯示由使用者介面層透過 IF-05 讀取本元件資料後呈現。SRS v1.0 未要求多語言支援，本元件不涉及多語言處理。


##### 工作流程與演算法（Workflows and algorithms）

1. 建造與物資預留、結算流程（Station.requestBuild、SupplyStock，對應 seq-command、FR-STN-02、03、22、24）：

• 步驟 1（前置檢查與預留）：玩家選定地圖有效位置與目標 FacilitySpec 後，TaskDispatcher 經 IF-03 呼叫 Station.getSupply() 取得可用物資 A（= F − R），檢查是否大於或等於 spec.buildCost。若 A < buildCost，拒絕下達建造指令（FR-STN-03）；若足夠，TaskDispatcher 呼叫 Station.reserveSupply(spec.buildCost)，由 Station 轉給 SupplyStock.reserve()，使 R 增加 buildCost、F 不變。檢查之後、預留之前，物資可能已被其他預留占用，所以 reserveSupply() 回傳 false 時不建立建造工作（seq-command 說明第 2 點）。殖民者自動進食預留 1 單位物資也使用同一個方法，確保 0 ≤ R ≤ F（FR-STN-24）。

• 步驟 2（建立待建設施與分派工作）：預留成功後，Station 於目標座標依 spec.category 建立對應子類別的 Facility 實例（初始 built = false、damage = 0，此時 isOperating() 為 false，尚不運作與產出），並經 IF-03 交由 TaskDispatcher 建立 BUILD 工作（套用 1 秒指令延遲後進入排程）。未建成設施會佔住該格，其他建造指令不能再選這一格；完整度、相鄰設施、自動化設施數等計算只看已建成設施（built == true）。

• 步驟 3（完成扣除或取消釋放）：殖民者將 BUILD 工作進度執行至 100% 後，TaskDispatcher 經 IF-03 呼叫 Station.completeBuild(facility)，由 Station 呼叫 SupplyStock.consume(spec.buildCost) 結算原建造預留，同步扣減 total 與 reserved，並設 facility.built = true 使設施開始運作（FR-STN-02、FR-STN-22）。若建造在完成前被取消，TaskDispatcher 經 IF-03 呼叫 Station.cancelBuild(facility)，由 Station 呼叫 SupplyStock.release(spec.buildCost) 釋放原建造預留，僅扣減 reserved、不扣減 total，並移除該未建成設施。每筆預留僅允許結算一次。

2. 連鎖損壞與維修去重演算法（Station.dailyDecay、onFacilityDamaged，對應 seq-crisis、FR-STN-16、17、23）：

• 步驟 1（每日惡化與相鄰波及）：每個遊戲天結束換日時，GameClock 先呼叫 Station.dailyDecay()。dailyDecay() 先記下每座已建成設施在當天開始時的損壞程度 d₀，之後的判斷都用 d₀，不用計算途中的值：（1）d₀ > 0 的設施，damage 增加 10 個百分點；（2）d₀ ≥ 50 的設施，使 neighbors() 中每座相鄰已建成設施的 damage 各增加 5 個百分點，同時與多座 d₀ ≥ 50 的設施相鄰時增量疊加。因為都看 d₀，當天才受損或才達到 50% 的設施，隔天才開始惡化或波及相鄰設施，結果也不受處理設施的先後順序影響。damage 上限為 100（增量 10、5 與門檻 50 皆讀取自設定檔，NFR-07）。範例：A 損壞 40%、相鄰的 B 為 0%，第 1 天結束後 A 50、B 0；第 2 天結束後 A 60、B 5；第 3 天結束後 A 70、B 20，符合 FR-STN-17 驗收條件「損壞 40% 時相鄰設施不受影響」。

• 步驟 2（重算完整度與唯一維修工作建立）：只要 dailyDecay()（或單次危機事件經 damageFacilities()）使任一設施的 damage 增加，Station 先執行 computeIntegrity() 更新完整度，再逐一對本次損壞程度增加的設施呼叫 onFacilityDamaged(facility)：僅在該設施目前尚無有效（未完成且未取消）的 REPAIR 工作時，才經 IF-03 向 TaskDispatcher 建立 1 項維修工作（FR-STN-16、FR-STN-23）。殖民者完成維修工作後，TaskDispatcher 經 IF-03 呼叫 Station.completeRepair(facility)，由 Station 呼叫 facility.repair() 將 damage 歸零（不消耗物資），再重算完整度，並更新受損清單與通訊中斷狀態。

3. 太空站完整度計算演算法（Station.computeIntegrity，對應 class-station-crisis、FR-STN-12、13、18）：

• 公式：integrity = max(0.0, 100.0 - k × Σ facility.damage)，其中加總範圍為所有已建成設施（built == true），比例係數初值 k = 0.2（存放於設定檔，NFR-07）。

• 設計性質與邊界：開局全部設施無損壞時 integrity = 100.0；任一設施損壞增加時完整度單調下降，下限為 0.0。採用「損壞總和扣分」而非「設施平均完整度」，可防止玩家透過大量建造未受損的低成本設施沖淡損壞比例，確保只能靠維修恢復完整度。在 k = 0.2 下，1 座設施全毀（damage = 100）扣減 20 個百分點；累計損壞總和達 376（約 4 座全毀）時 integrity = 24.8% < 25%，觸發 FR-CORE-08 失敗條件。為遵守 FR-STN-18「單一危機事件直接造成的完整度下降不超過 20 個百分點」，單一危機事件對所有受影響設施（含隕石波及的相鄰設施）造成的實際 damage 增量加總上限為 20 / k = 100 點。


##### 元件介面（Component interfaces）

對應介面：IF-03、IF-05、IF-08（太空站提供端）。所有介面皆為同一 Godot 單機程序內的 GDScript 記憶體內物件方法呼叫／狀態查詢，無跨程序或網路通訊協定。

| 介面編號 | 提供方 → 接收方 | 功能說明 | 輸入／輸出資料與格式 |
| IF-03 | Station ↔ TaskDispatcher（雙向） | 同步設施狀態、派發建造與維修工作，並統一處理建造與進食的物資預留、釋放與扣除（FR-STN-02、03、05、06、16、22～24）。 | Station 輸出：設施 ID（string／參照）、類別（FacilityCategory）、運作狀態 isOperating（bool：built && damage < 100）、可指派狀態 isAssignable（bool，僅 ManualFacility 具備：運作中且無 operator）、建造／維修工作請求、物資總量 F／已預留 R／可用 A（int）及 reserveSupply() 的結果（bool）。 / TaskDispatcher 輸入：建造完成 Station.completeBuild(facility)、建造取消 Station.cancelBuild(facility)、維修完成 Station.completeRepair(facility)、開始／結束操作人工設施 Station.assignOperator(facility, colonist)／releaseOperator(facility)（colonist 為 Colonist 參照），以及物資請求 Station.reserveSupply(amount)／releaseSupply(amount)／consumeSupply(amount)（amount: int）。 |
| IF-05 | Station → 使用者介面（單向） | 提供太空站完整度、受損設施明細、物資庫存與通訊狀態供主畫面常駐顯示與查詢（FR-STN-12、14、20、UI-03、UI-08、FR-CTL-14）。 | Station 輸出：完整度 integrity（float，0.0～100.0）、受損設施清單 List<Facility>（含設施 ID／名稱、座標 Vector2i、損壞程度 damage: int 1～100；damage == 0 即移出清單）、物資 F／R／A（int）、通訊中斷狀態 isCommDown（bool）。 |
| IF-08（太空站端） | Station → CrisisManager、GameClock（單向） | 提供太空站存活指標與發展指標，供核心流程每幀／事件後判定失敗，以及供危機系統於換日時評估發展狀況（FR-CORE-08、09、FR-CRI-11）。 | Station 輸出：物資存量 F（getSupply()，int）、完整度 integrity（float，0.0～100.0）、已建成自動化生產設施數 getAutoCount()（int，僅計 AUTO_PRODUCTION，不含功能設施）、通訊中斷狀態 isCommDown（bool）。（註：IF-08 的殖民者端資料見 4.1.3 與 4.3.3。） |
• 效能要求（Performance）：單場遊戲僅使用單一地圖。設計假設：設施數量預估在數十座以內（尚未實測）。SupplyStock 的預留／釋放／扣除為 O(1) 純量運算；computeIntegrity()、getDamagedFacilities()、isCommDown() 與 dailyDecay() 為 O(N) 記憶體內遍歷（N 為設施數），預期不會在 1 秒指令延遲或殖民者移動期間阻塞 UI 查詢（FR-CTL-14）。是否滿足平均 ≥ 60 FPS、最低 ≥ 30 FPS 的畫面更新率（NFR-01），待期末實作後實測驗證。

• 錯誤處理（Error Handling）：（1）物資不足或非法數量：當請求預留量 amount <= 0 或 amount > available() 時，Station.reserveSupply()（內部呼叫 SupplyStock.reserve()）不更動庫存並回傳 false，由呼叫端拒絕建造指令或取消未開始的進食任務，嚴格維持 0 ≤ R ≤ F。（2）重複結算防護：每筆預留只能結算一次，由 TaskDispatcher 依 Task.reservedSupply 檢查（見 4.1）；SupplyStock 的 release() 與 consume() 只檢查 reserved ≥ amount，不足時不更動庫存，避免出現負值。（3）無效指派與重複維修防護：Station.assignOperator() 收到非 ManualFacility、未建成、損壞達 100% 或已有 operator 的設施時一律拒絕（isAssignable() == false）；對已有有效維修工作的受損設施再次觸發 onFacilityDamaged() 時直接略過，不重複建立維修任務（FR-STN-23）。（4）無效建造位置：requestBuild() 收到超出地圖、或該格已有設施（含未建成設施）的位置時，拒絕建造指令，也不預留物資。

• 使用的 COTS／SOUP：Godot Engine 4.7.2 stable（standard 版，提供 GDScript 執行期與 Vector2i 座標型別，詳見第 5 章 SOUP 識別）。


### Section 4.3: Component 3 — Crises and core flow


##### 元件設計說明（Component design description）

相關圖表：class-station-crisis（太空站與危機類別圖）、seq-crisis（危機觸發循序圖，見附錄 C）。[待補圖：class-station-crisis.mmd 與 seq-crisis.mmd 渲染圖]

1. 類別結構與需求實現：本元件整合「核心流程（FR-CORE-01～15）」與「危機與動態調壓（FR-CRI-01～14）」兩個子系統，負責遊戲天推進、無預警危機波次排程與觸發、動態調壓、三項失敗條件即時判定與單場結算計分。各類別職責如下：

• GameClock、GameState、FailReason（遊戲時鐘與勝敗狀態）：GameClock 保存目前遊戲天 day（第 1 天開始，上限第 30 天，FR-CORE-01）、當日累積真實秒數 secondsInDay（1 遊戲天 = 60 秒真實時間，FR-CORE-02）、遊戲狀態 state（GameState 列舉：PLAYING、WON、LOST）、失敗原因 failReason（FailReason 列舉：僅 STATION_DESTROYED、CONTACT_LOST、ALL_COLONISTS_DEAD 三種值，不含發展落後，FR-CORE-07、OOS-09）及通訊中斷連續秒數 commDownSeconds。提供 tick(delta) 推進時間、checkFailure() 即時檢查失敗、endGame(state, reason) 結束遊戲並建立結算，以及 startNewGame() 從結算畫面重置回第 1 天開局狀態（FR-CORE-15）。

• Settlement（單場結算與計分）：於遊戲結束（不論勝敗）時建立（FR-CORE-11），記錄結束所在天數 dayReached、完整撐過天數 daysSurvived（勝利為 30，失敗為 dayReached - 1）、太空站規模 builtCount（已建成設施總數，含自動化與功能設施，D-CORE-3）、自動化設施數 autoCount、太空站完整度 integrity 與存活殖民者人數 aliveColonists（FR-CORE-12、13），並由 computeScore() 計算單場總分（FR-CORE-14）。

• CrisisManager 與 DevelopmentMetrics（危機管理與動態調壓）：CrisisManager 保存亂數種子 seed（NFR-08）與動態調整係數 coefficient（第 1 天固定為 1.0，範圍 0.7～1.3，相鄰兩天差距 ≤ 0.1，FR-CRI-10、12、13）。提供 baseIntensity(day) 計算隨天數單調遞增的基準強度（第 30 天為第 1 天 5 倍，FR-CRI-04）、scheduleWave(day) 於每日開始時依 seed 排程當日波次（FR-CRI-01、02）、evaluateDevelopment(metrics) 於每日結束依 DevelopmentMetrics（封裝 supply、integrity、autoCount、aliveColonists 四項指標，FR-CRI-11；殖民者狀態以存活人數 aliveColonists 代表）計算隔日係數，以及 writeDebugLog(day) 將每日基準強度、調整係數與評估指標寫入除錯紀錄檔且不在玩家畫面顯示（FR-CRI-14、NFR-09）。流程方法由 GameClock 呼叫：onNewDay(d)（每天開始時排程當日危機）、tick(seconds)（每幀檢查，到達觸發秒數時呼叫 wave.trigger()）、onDayEnd(d)（每天結束時收集發展指標、更新係數、寫除錯紀錄）；Wave 由 CrisisManager 擁有，其他類別不直接操作 Wave。

• Wave、Crisis（抽象類別）與四種危機子類別：Wave（1 *-- 1..* Crisis）保存當日 day 與隨機觸發秒數 triggerSecond，觸發前不發出任何預告（FR-CRI-03），到達觸發秒數時由 trigger() 依序執行事件。Crisis 定義嚴重度 severity 與抽象方法 apply()，並衍生四個子類別涵蓋外部、內部、人三類危機（FR-CRI-05）：（1）MeteorStrike（隕石撞擊）：隨機選 1 座已建成設施（含功能設施），使該設施與相鄰設施受損（FR-CRI-06）；（2）CommInterference（通訊干擾）：選 1 座通訊設施（FunctionFacility）使其受損（FR-CRI-07）；（3）EquipmentFailure（設備故障）：隨機選 1 座運作中設施使其受損（FR-CRI-08）；（4）ColonistDeterioration（殖民者狀態惡化）：具整數等級 level（1～3，severity = level）與 durationSeconds = 30.0，隨機選 1 名存活殖民者經 IF-07 施加影響；若前一次 30 秒尚未結束，採取較高等級覆蓋並重新計時 30 秒，不疊加效果（FR-CRI-09、class-station-crisis 設計說明）。設施類危機均遵守單一事件對所有設施損壞總增量 ≤ 100（即直接完整度下降 ≤ 20 個百分點，FR-STN-18）。三種設施類危機都不直接呼叫 Facility：先向 Station 取得候選設施（隕石撞擊用 getBuiltFacilities()、通訊干擾用 getCommFacilities()、設備故障用 getOperatingFacilities()），用 CrisisManager 以 seed 建立的亂數產生器挑出目標（NFR-08），再呼叫 Station.damageFacilities() 施加損壞；隕石撞擊的相鄰設施由目標設施的 neighbors() 取得。

2. 控制邏輯與資料處理：由 GameClock 作為時間與流程主控器，嚴格執行「失敗即當場中止」邏輯（FR-CORE-06）：在單一危機事件生效後、每一幀 tick 結束前，以及換日連鎖損壞後，皆立即檢查三項失敗條件；一旦觸發，立即切換至 LOST、封存當日除錯紀錄並中止後續波次事件與隔日評估。所有隨機決策（事件組合、觸發秒數、隨機目標）均由 seed 驅動的獨立亂數產生器產生，確保測試可重現（NFR-08）；剩餘時間倒數與調整係數嚴格限制在內部狀態與除錯檔，不流向 UI（FR-CORE-04、FR-CRI-14）。

3. 與其他元件的互動與相依：（1）與 Component 2（太空站與設施）：GameClock 換日時呼叫 Station.dailyDecay()；設施類 Crisis 經 Station 取得候選設施，並呼叫 Station.damageFacilities() 造成損壞；GameClock 與 CrisisManager 經 IF-08 讀取 Station 完整度、通訊中斷、物資與自動化設施數（integrity、isCommDown()、getSupply()、getAutoCount()）。（2）與 Component 1（殖民者與間接控制）：ColonistDeterioration 經 IF-07 呼叫 Colonist.receiveCrisis()；GameClock 與 CrisisManager 經 IF-08 讀取殖民者存活人數（由各 Colonist 的 isAlive 計算）。（3）與使用者介面：GameClock 與 Settlement 經 IF-06 提供天數與勝敗結算資訊；Wave 於危機實際發生後送出 UI-11 提醒。

4. 使用的設計模式與擴充性：（1）命令／策略多型（Command / Strategy）：以抽象類別 Crisis 的 apply() 封裝不同危機的作用目標與損壞規則，Wave.trigger() 無須依危機型別寫死條件分支（循序圖為清楚展示各子類別互動而展開 alt 分支），日後若經需求變更程序新增危機種類，只需新增 Crisis 子類別。（2）值物件與參數外部化：以 DevelopmentMetrics 與 Settlement 封裝跨系統快照資料，並將一天秒數、失敗門檻、強度倍率、係數上下限與計分權重外置於設定檔（NFR-07）。

5. GUI 與多語言支援：本元件只負責時鐘、危機排程與勝敗計分運算，不包含 GUI 控制元件；天數常駐顯示、危機發生提醒與結算畫面均由使用者介面層透過 IF-06 與事件通知繪製。SRS v1.0 未要求多語言支援，本元件不涉及多語言處理。


##### 工作流程與演算法（Workflows and algorithms）

相關圖表：seq-crisis（危機觸發循序圖）。

1. 每日開始、每幀循環與換日的處理順序（GameClock、CrisisManager，對應 seq-crisis）：

• 每日開始（onNewDay(d)）：第 d 天開始時（開局 d = 1、coefficient = 1.0），GameClock 呼叫 CrisisManager.onNewDay(d)，CrisisManager 計算當日目標波次強度 intensity = baseIntensity(d) × coefficient，並由 scheduleWave(d) 依 seed 決定當日 Wave 的隨機觸發秒數 triggerSecond（0 < triggerSecond < 60）與 1 個以上 Crisis 事件。排程後到觸發前不通知 UI（FR-CRI-01～03）。各事件嚴重度的換算留到實作時決定，理由是數值要靠試玩調整（NFR-10），與類別圖設計說明一致；但必須遵守以下限制：（1）一波的強度等於該波各事件嚴重度的總和（SRS 3.3 名詞定義）；（2）設施類事件的嚴重度就是它造成的損壞總量，單一事件不超過 100（FR-STN-18）；（3）殖民者狀態惡化事件的嚴重度就是等級 L（FR-CRI-09）。

• 每幀處理（GameClock.tick(delta)，僅在 state == PLAYING 時執行）：（a）累加 secondsInDay += delta；讀取 Station.isCommDown()（IF-08），若通訊中斷則累加 commDownSeconds += delta，若任一通訊設施運作中則將 commDownSeconds 歸零（FR-CORE-09）。（b）GameClock 呼叫 CrisisManager.tick(secondsInDay)；由 CrisisManager 判斷當日 Wave 尚未觸發且 secondsInDay >= triggerSecond 時，呼叫 wave.trigger() 逐一執行波次內每個 Crisis 事件（GameClock 不直接操作 Wave，與 seq-crisis 一致）：設施類危機以種子亂數從 Station 提供的候選設施中挑出目標，呼叫 Station.damageFacilities()（隕石撞擊含相鄰設施）；Station 對每座設施 takeDamage()，若有設施損壞增加，先重算一次完整度，再為無有效維修工作的受損設施建立維修任務（IF-03）；殖民者狀態惡化經 IF-07 呼叫存活目標 Colonist.receiveCrisis(L, 30)；事件生效後向 UI 發送危機提醒（UI-11，不含調整係數）；每個單一事件處理完畢立即執行 checkFailure()，若觸發失敗則當場 endGame(LOST, reason)、writeDebugLog(d) 並以 break 中止本波次後續事件。（c）每幀末尾再次執行 checkFailure()（捕捉非危機瞬間造成的通訊滿 120 秒或殖民者飢餓死亡），若失敗立即結束並封存當日除錯紀錄（FR-CORE-06、NFR-09）。

• 換日處理順序（當 secondsInDay >= 60.0 第 d 天結束時）：依 seq-crisis 設計說明（PR #7）的順序執行：（a）先呼叫 Station.dailyDecay() 套用每日 +10 與相鄰 +5 連鎖損壞，若有損壞增加則重算完整度並建立不重複維修工作；（b）立即執行 checkFailure()：若連鎖損壞導致失敗，當場 endGame(LOST, reason) 並 writeDebugLog(d)，不再計算隔日調整係數或推進下一天；（c）若未失敗，呼叫 CrisisManager.onDayEnd(d) 經 IF-08 收集 DevelopmentMetrics、執行 evaluateDevelopment() 更新係數並呼叫 writeDebugLog(d)；（d）若 d == 30，呼叫 endGame(WON) 判定勝利並結束遊戲（不排程第 31 天，FR-CORE-05）；若 d < 30，將 day 推進至 d + 1、secondsInDay 減去 60.0，並執行 onNewDay(d + 1)。

2. 基準強度、發展狀況評估與係數調整演算法（baseIntensity、evaluateDevelopment，對應 FR-CRI-04、10～14）：

• 基準強度公式：設第 1 天基準強度為 I_1（設定檔初值），第 d 天（1 ≤ d ≤ 30）採單調遞增線性公式 baseIntensity(d) = I_1 × (1.0 + 4.0 × (d - 1) / 29.0)，保證後一天不低於前一天且第 30 天基準強度恰為第 1 天的 5 倍（FR-CRI-04）。

• 動態調壓係數更新：第 1 天係數固定為 prevCoeff = 1.0。每日結束時讀取 DevelopmentMetrics 的四項正向指標（物資存量 supply、完整度 integrity、自動化設施數 autoCount、存活殖民者人數 aliveColonists，FR-CRI-11；殖民者狀態以存活人數代表），再算出原始目標係數 rawTarget。具體公式留到實作時決定，SDS 只規定必須滿足的限制：（1）任一指標較佳時，算出的 rawTarget 不低於該指標較差時（FR-CRI-10、11），以 FR-CRI-11 的驗收測試確認；（2）公式用到的權重與基準值放在設定檔（NFR-07）；（3）依下述順序限制範圍。接著先套用單日變化上限 stepped = clamp(rawTarget, prevCoeff - 0.1, prevCoeff + 0.1)（FR-CRI-13），再套用全局保底與上限 coefficient = clamp(stepped, 0.7, 1.3)（FR-CRI-12）。新係數僅用於隔日強度與除錯檔紀錄，不向玩家顯示（FR-CRI-14）。

3. 勝敗判定與結算計分演算法（checkFailure、Settlement.computeScore，對應 FR-CORE-05～14）：

• 三項失敗條件判定（checkFailure）：僅檢查下列 3 條規則（FR-CORE-07）：（1）Station.integrity < 25.0（嚴格小於 25%，剛好 25% 不觸發）→ STATION_DESTROYED（FR-CORE-08）；（2）commDownSeconds >= 120.0（連續滿 120 秒／2 遊戲天觸發，119 秒不觸發）→ CONTACT_LOST（FR-CORE-09）；（3）aliveColonists == 0（所有殖民者皆死亡時觸發；個別殖民者心理崩潰不觸發）→ ALL_COLONISTS_DEAD（FR-CORE-10）。第 30 天結束且未觸發任一失敗條件時判定 WON（FR-CORE-05）。

• 結算指標與總分公式（Settlement.computeScore）：撐過的天數 daysSurvived 於勝利（WON）時為 30，於第 d 天失敗（LOST）時為 d - 1（例如第 12 天失敗以 11 計）。總分公式為：score = daysSurvived × 10 + builtCount × 2 + autoCount × 5 + round(integrity) + aliveColonists × 10（各項權重由設定檔讀取，NFR-07）。其中自動化生產設施同時計入已建成設施總數 builtCount（× 2）與自動化設施數 autoCount（× 5），每座共得 7 分；功能設施（通訊設施）僅計入 builtCount，不計入 autoCount（D-STN-1、FR-CORE-14）。


##### 元件介面（Component interfaces）

對應介面：IF-06、IF-07、IF-08（危機與核心流程接收端）。所有跨元件介面皆為同一 Godot 單機程序內的 GDScript 物件呼叫；除 NFR-09 的 writeDebugLog() 寫入本機除錯檔外，無外部檔案或網路傳輸。

| 介面編號 | 提供方 → 接收方 | 功能說明 | 輸入／輸出資料與格式 |
| IF-06 | GameClock、Settlement ↔ 使用者介面（以輸出為主，含重開新局請求） | 提供主畫面常駐天數與結束時的勝敗結算畫面資料，並隱藏剩餘倒數與動態調壓資訊（FR-CORE-03、04、11～15、FR-CRI-14、UI-01、UI-07）。 | 核心流程輸出：目前遊戲天 day（int，1～30）、遊戲狀態 state（GameState）、失敗原因 failReason（FailReason，僅失敗時有效）、結算物件 Settlement（含 dayReached: int、builtCount: int、autoCount: int、integrity: float 0～100、aliveColonists: int、score: int）。明確不輸出：當日剩餘秒數、調整係數 coefficient、未觸發之 triggerSecond。（註：危機發生後另由 Wave 送出當前危機提醒 UI-11，亦不含係數。） / UI 輸入：結算畫面呼叫 startNewGame()（無參數）重新開始新局。 |
| IF-07 | ColonistDeterioration → Colonist（單向） | 於「殖民者狀態惡化」危機發生時，對隨機選出的 1 名存活殖民者施加指定等級與持續時間的狀態惡化效果（FR-CRI-09、FR-COL-18～20）。 | 危機輸出：目標殖民者呼叫 Colonist.receiveCrisis(level, durationSeconds)，傳入事件等級 level（int，1～3 整數）與持續時間 durationSeconds（float，固定 30.0 秒）。Colonist 依 D = max(0, level − tolerance) 套用效果，重疊時取較高等級覆蓋並重計 30 秒。 |
| IF-08（接收端） | Station、Colonist → GameClock、CrisisManager（單向） | 供核心流程即時檢查三項失敗條件，並供危機系統於換日時收集發展指標計算隔日調整係數（FR-CORE-06、08～10、FR-CRI-10、11）。 | 接收自 Station：物資存量 F（getSupply()，int）、完整度 integrity（float，0.0～100.0）、自動化設施數（getAutoCount()，int）、通訊中斷狀態 isCommDown()（bool）。 / 接收自 Colonist：各殖民者的 isAlive（bool），用來計算存活殖民者人數 aliveColonists（int）；失敗判定與發展評估都只用存活人數。 |
• 效能要求（Performance）：GameClock.tick(delta) 與 IF-08 失敗檢查於每一幀執行，只讀取記憶體內的數值與小型集合，時間複雜度為 O(N)。設計假設：設施數十座、殖民者數名（尚未實測）。是否滿足平均 ≥ 60 FPS、最低 ≥ 30 FPS（NFR-01），以及 startNewGame() 是否在 10 秒內完成（NFR-02），待期末實作後實測驗證。writeDebugLog() 僅在每日換日或遊戲結束時執行一次檔案寫入，不在每幀迴圈內進行磁碟 I/O。

• 錯誤處理（Error Handling）：（1）沒有目標時改抽其他危機：若設施類危機觸發時場上沒有符合條件的設施（例如沒有運作中的設施可供設備故障選取），改抽另一種有目標的危機，不略過事件。地圖上一定有已建成設施與通訊設施（FR-STN-19、FR-STN-21），所以隕石撞擊與通訊干擾一定有目標，能保證每天至少 1 個事件（FR-CRI-01）。ColonistDeterioration 只從 isAlive == true 的殖民者中選取目標；沒有存活殖民者時遊戲已判定失敗（FR-CORE-10），不會再觸發危機。（2）遊戲結束重入防護：endGame() 一旦將 state 切換為 WON 或 LOST，立即中止當下波次剩餘事件與換日後續步驟，後續幀 tick() 直接返回，防止失敗後繼續扣血、評估係數或重複結算。（3）係數與數值範圍限制：調整係數強制通過單日 ±0.1 與全局 [0.7, 1.3] 雙重 clamp；若本機除錯紀錄檔寫入失敗，僅記錄引擎警告而不中斷遊戲執行。

• 使用的 COTS／SOUP：Godot Engine 4.7.2 stable（standard 版，提供每幀 delta 主迴圈、固定種子 RandomNumberGenerator 與本機檔案寫入 FileAccess，詳見第 5 章 SOUP 識別）。


## Class diagram: Component 1 — colonists and indirect control (docs/uml/class-colonist-control.md)

(SDS section 4.1 for this component is still being written; this diagram and its notes are the current design.)

### 殖民者與間接控制類別圖（Colonist & Indirect Control Class Diagram）

- **負責人**：member B
- **需求依據**：[`SRS v1.0`](../req/SRS.md)（Git tag：`srs-v1.0`）
- **對應需求**：`FR-COL-01～28`、`FR-CTL-01～14`、`FR-STN-05～07`、`FR-STN-22～24`、`FR-CRI-09`、`IF-01～03`、`IF-07～08`
- **圖表範圍**：本圖詳細定義 `Colonist`、`TaskDispatcher`、`Task` 及其列舉型別；其他組員負責的類別只顯示名稱與關聯。

#### 類別圖

```mermaid
classDiagram
    direction LR

    class Colonist {
        +string id
        +int hp
        +int satiety
        +int stress
        +int buildSkill
        +int repairSkill
        +int productionSkill
        +int tolerance
        +bool isAlive
        +bool isCollapsed
        +int currentCrisisImpact
        +updateVitals(elapsedSeconds) void
        +receiveCrisis(level, durationSeconds) void
        +endCrisisEffect() void
        +calculateEfficiency(taskKind) float
        +canAcceptNormalWork() bool
        +startTask(task) void
        +pauseCurrentTask() void
        +resumeTask(task) void
    }

    class TaskDispatcher {
        +float instructionDelaySeconds
        +submitPlayerTask(kind, targetId, priority, colonistId) Task
        +activateAfterDelay(taskId) void
        +checkSelfCare(colonistId) void
        +dispatch() void
        +interruptAndSaveProgress(taskId) void
        +resumeTask(taskId) void
        +cancelTask(taskId) void
        +settleReservation(taskId, outcome) void
    }

    class Task {
        +string id
        +TaskKind kind
        +TaskStatus status
        +int priority
        +isSelfCare() bool
        +string targetId
        +string assignedColonistId
        +int creationOrder
        +float progress
        +string waitingReason
        +int reservedSupply
        +pause() void
        +resume() void
        +markWaiting(reason) void
        +complete() void
        +cancel() void
    }

    class TaskKind {
        <<enumeration>>
        BUILD
        REPAIR
        OPERATE
        EAT
        REST
    }

    class TaskStatus {
        <<enumeration>>
        PENDING_DELAY
        QUEUED
        WAITING
        MOVING
        RUNNING
        PAUSED
        COMPLETED
        CANCELED
    }

    class Station
    class Facility
    class CrisisManager
    class GameClock

    TaskDispatcher "1" o-- "0..*" Task : manages
    TaskDispatcher "1" --> "0..*" Colonist : assigns IF-01 IF-02
    Colonist "0..1" --> "0..1" Task : current task
    Task "0..*" --> "0..1" Facility : target facility
    Task --> TaskKind : kind
    Task --> TaskStatus : status

    TaskDispatcher ..> Station : IF-03 facility and supply
    CrisisManager ..> Colonist : IF-07 crisis effect
    GameClock ..> Colonist : reads survival status IF-08
```

#### 設計說明

以下為**設計階段的類別與資料結構決定**；生命值、飽食度、壓力、危機、排程優先度及資源消耗的**實際規則與數值均以 SRS v1.0 為準**，不在此新增功能需求。

1. **用一個 `Task` 類別表示所有任務。** 一般工作使用 `BUILD`（建造）、`REPAIR`（維修）、`OPERATE`（操作設施）；特殊自我照顧使用 `EAT`（進食）、`REST`（休息）。特殊任務身分不另存布林欄位；改由 `Task.isSelfCare()` 依 `kind` 是否為 `EAT`／`REST` 即時計算，避免出現 `kind=EAT` 但標記為一般工作的矛盾。特殊任務雖顯示優先度 5，仍高於任何一般工作（含一般優先度 5），特殊任務之間按建立順序處理。`creationOrder` 用來穩定排序同級任務（`FR-CTL-02～06`、`FR-COL-14`）。
2. **`TaskStatus` 是內部管理狀態，不是新的遊戲功能。** `PENDING_DELAY` 表示玩家指令尚未經過預設 1 秒延遲；`QUEUED`、`WAITING`、`MOVING`、`RUNNING`、`PAUSED`、`COMPLETED`、`CANCELED` 用來區分待分派、等待原因、移動、執行、中斷、完成與取消。`instructionDelaySeconds` 應讀取設定值，初值依 SRS 為 1 秒；特殊自我照顧任務不套用玩家指令延遲（`FR-CTL-04`、`FR-CTL-12`、`FR-CTL-14`、`NFR-07`）。
3. **`Task.progress` 採 0.0～1.0 的完成比例。** 因 SRS 僅要求被中斷的工作保留原進度、未指定進度資料型別，此處用比例避免將各種工作的進度綁定成同一個秒數。`TaskDispatcher` 中斷任務時不清除 `progress`；恢復時沿用該值。相同優先度的一般任務不能主動搶占；特殊自我照顧任務也不互相主動搶占（`FR-CTL-05～07`、`FR-CTL-13`）。
4. **殖民者狀態及效率由 `Colonist` 負責。** `updateVitals(elapsedSeconds)` 累積經過時間，套用 SRS 已規定的飽食度、壓力、飢餓傷害、休息與恢復週期；`calculateEfficiency(taskKind)` 依三項固定專長、飽食度、壓力及危機影響計算效率。`isCollapsed` 與 `isAlive` 分開保存：心理崩潰禁止一般工作但仍會休息；死亡後不能再執行任務（`FR-COL-01～09`、`FR-COL-11～12`、`FR-COL-15～25`）。
5. **自我照顧任務由分派器統一建立與去重。** `checkSelfCare()` 根據殖民者當下狀態及可用物資，確認是否需要進食或休息，並避免同一人存在多個同類型有效自動任務。無法預留物資的未開始進食任務應取消，而不是放入 `WAITING`；正在進食、已預留物資者不因可用量降為 0 而被取消。壓力達 50 時立即標記 `isCollapsed=true` 並停止一般工作；若此刻已在進食，依 `FR-CTL-06` 先完成既有進食，再轉入崩潰休息，期間不得恢復一般工作；休息任務仍依壓力降至 20 的門檻完成（`FR-COL-13～14`、`FR-COL-22～28`）。
6. **資源的唯一管理來源仍在 `Station`，本圖不重複定義 `SupplyStock`。** `TaskDispatcher` 透過 `IF-03` 向太空站請求預留、完成扣除及取消釋放；`Task.reservedSupply` 只記錄該任務持有的預留數量，不代表第二份庫存。進食固定預留 1 單位物資，建造依建造成本預留；同一筆預留只允許結算一次，並維持 `0 ≤ R ≤ F`（`FR-COL-10`、`FR-COL-26～27`、`FR-STN-22～24`）。
7. **目前任務的關聯基數為可選。** `Colonist "0..1" --> "0..1" Task` 表示殖民者同一時間最多執行一項目前任務，而一項任務也最多由一名殖民者當前執行；待命殖民者和仍在佇列、尚未指派的任務都允許沒有這項關聯。分派器仍可管理多項待處理任務；被暫停的任務由 `Task` 的狀態及已指派識別保存，而不是另一項「目前執行」關聯（`FR-CTL-03`、`FR-CTL-07`、`FR-CTL-11～13`）。
8. **跨組類別只保留關聯。** `Facility` 是 `Task` 的可選設施目標（進食、休息任務可沒有設施目標）；`Station` 經 `IF-03` 提供設施可用性與資源結果；`CrisisManager` 經 `IF-07` 向 `Colonist` 傳遞危機等級與持續時間；`GameClock` 經 `IF-08` 取得殖民者存活狀態以判斷全員死亡。這些類別的內部屬性與方法交由member A負責的類別圖定義。

**跨組設計對齊（PR #7，member B已於 PR #7 approve 確認）**：SRS v1.0 未規定同一殖民者連續遭遇「殖民者狀態惡化」事件的重疊處理。依member A在 `class-station-crisis.md` 提出的設計決定：**不疊加效果**；前一次 30 秒危機尚未結束又收到新事件時，採兩次事件中較高的等級 `L=max(舊等級, 新等級)`，並從新事件開始重新計時 30 秒。`Colonist.receiveCrisis(level, durationSeconds)` 依此更新單一有效危機，`currentCrisisImpact` 記錄依目前等級與耐受性計算的 `D=max(0,L−tolerance)`；不重複套用已被取代的危機效果。這是設計階段對齊方案，不是新增 SRS 需求；由member B在 Gate 2 親自確認。

## Class diagram: Components 2 and 3 — station, facilities, crises, core flow (docs/uml/class-station-crisis.md)

### 太空站與危機類別圖

- **負責人**：member A（A）
- **依據**：SRS v1.0 §3.1 `FR-CORE-01`～`15`、§3.2 `FR-STN-01`～`24`、D-STN-1～4、§3.3 `FR-CRI-01`～`14`、§4.2 `IF-03`、`IF-05`～`IF-08`、`NFR-08`、`NFR-09`
- `Colonist`、`TaskDispatcher`、`Task` 由member B負責（`class-colonist-control.md`），本圖只畫名稱與關聯。

```mermaid
classDiagram
    direction TB

    class GameClock {
        -int day
        -float secondsInDay
        -GameState state
        -FailReason failReason
        -float commDownSeconds
        +tick(delta)
        +checkFailure()
        +endGame(state, reason)
        +startNewGame()
    }
    class GameState {
        <<enumeration>>
        PLAYING
        WON
        LOST
    }
    class FailReason {
        <<enumeration>>
        STATION_DESTROYED
        CONTACT_LOST
        ALL_COLONISTS_DEAD
    }
    class Settlement {
        -int dayReached
        -int daysSurvived
        -int builtCount
        -int autoCount
        -float integrity
        -int aliveColonists
        +computeScore() int
    }

    class Station {
        -float integrity
        +computeIntegrity() float
        +getDamagedFacilities() List~Facility~
        +isCommDown() bool
        +requestBuild(spec, position)
        +completeBuild(facility)
        +cancelBuild(facility)
        +completeRepair(facility)
        +assignOperator(facility, colonist)
        +releaseOperator(facility)
        +reserveSupply(amount) bool
        +releaseSupply(amount)
        +consumeSupply(amount)
        +getSupply()
        +getAutoCount() int
        +getBuiltFacilities() List~Facility~
        +getOperatingFacilities() List~Facility~
        +getCommFacilities() List~Facility~
        +damageFacilities(damages)
        +onFacilityDamaged(facility)
        +dailyDecay()
    }
    class SupplyStock {
        -int total
        -int reserved
        +available() int
        +reserve(amount) bool
        +release(amount)
        +consume(amount)
    }
    class FacilitySpec {
        -string name
        -FacilityCategory category
        -int buildCost
        -int outputPerDay
    }
    class FacilityCategory {
        <<enumeration>>
        MANUAL_PRODUCTION
        AUTO_PRODUCTION
        FUNCTION
    }
    class Facility {
        <<abstract>>
        -Vector2i position
        -bool built
        -int damage
        +isOperating() bool
        +takeDamage(amount)
        +repair()
        +neighbors() List~Facility~
    }
    class ManualFacility {
        -Colonist operator
        +isAssignable() bool
        +produce() int
    }
    class AutoFacility {
        +produce() int
    }
    class FunctionFacility

    class CrisisManager {
        -int seed
        -float coefficient
        +baseIntensity(day) float
        +onNewDay(day)
        +tick(secondsInDay)
        +onDayEnd(day)
        +scheduleWave(day) Wave
        +evaluateDevelopment(metrics)
        +writeDebugLog(day)
    }
    class DevelopmentMetrics {
        -int supply
        -float integrity
        -int autoCount
        -int aliveColonists
    }
    class Wave {
        -int day
        -float triggerSecond
        +trigger()
    }
    class Crisis {
        <<abstract>>
        -int severity
        +apply()
    }
    class MeteorStrike
    class CommInterference
    class EquipmentFailure
    class ColonistDeterioration {
        -int level
        -float durationSeconds
    }

    class Colonist
    class TaskDispatcher
    class Task

    GameClock --> GameState
    GameClock --> FailReason
    GameClock ..> Settlement : 遊戲結束時建立
    GameClock --> Station : 換日時 dailyDecay()；讀取完整度、通訊中斷（IF-08）
    GameClock --> CrisisManager : onNewDay()、tick()、onDayEnd()
    GameClock ..> Colonist : 讀取存活人數（IF-08）

    Station "1" *-- "1" SupplyStock
    Station "1" *-- "*" Facility
    Facility --> FacilitySpec
    FacilitySpec --> FacilityCategory
    Facility <|-- ManualFacility
    Facility <|-- AutoFacility
    Facility <|-- FunctionFacility
    ManualFacility "0..1" --> "0..1" Colonist : 操作者
    Station ..> TaskDispatcher : 建造、維修工作（IF-03）
    TaskDispatcher ..> Station : 物資請求、建造／維修完成、取消建造、指派操作者（IF-03）
    TaskDispatcher ..> Task

    CrisisManager "1" *-- "*" Wave
    CrisisManager ..> DevelopmentMetrics : 每天結束時評估（IF-08）
    CrisisManager ..> Station : 讀取物資、完整度、自動化設施數（IF-08）
    CrisisManager ..> Colonist : 讀取存活人數（IF-08）
    Wave "1" *-- "1..*" Crisis
    Crisis <|-- MeteorStrike
    Crisis <|-- CommInterference
    Crisis <|-- EquipmentFailure
    Crisis <|-- ColonistDeterioration
    MeteorStrike ..> Station : 1 個已建成設施和相鄰設施受損
    CommInterference ..> Station : 1 座通訊設施受損
    EquipmentFailure ..> Station : 1 個運作中的設施受損
    ColonistDeterioration ..> Colonist : 等級 L、30 秒（IF-07）
```

#### 設計說明

只寫 SRS 沒有規定、畫圖時才決定的事：

- **設施的分類用繼承表示**：`ManualFacility`、`AutoFacility`、`FunctionFacility` 對應 D-STN-1 的人工生產、自動化生產、功能設施。只有 `ManualFacility` 有 `operator` 和 `isAssignable()`，對應 `IF-03` 的「可指派狀態只有人工生產設施有」。人工農田和自動化農田是同一種產出、不同類別的兩個 `FacilitySpec`。**類別以 `spec.category` 為準**（HW5 SDS 決定）：`Station.requestBuild()` 依 `spec.category` 建立對應的子類別，只在建立時判斷一次，所以兩者一定一致；設定檔因此可以新增設施並指定類別（`NFR-07`）。
- **設施規格與設施分開**：`FacilitySpec` 記名稱、類別、建造成本、每天產出，對應 `NFR-07` 數值要集中在設定檔、不改程式碼就能調整。
- **物資庫存只有一份**：`SupplyStock` 屬於 `Station`。建造和進食的預留、釋放、扣除，都由 `TaskDispatcher` 透過 `IF-03` 呼叫 `Station` 的 `reserveSupply()`、`releaseSupply()`、`consumeSupply()`，再由 `Station` 轉給 `SupplyStock` 的 `reserve()`、`release()`、`consume()`；其他類別不直接呼叫 `SupplyStock`（資訊隱藏）。`Station` 是物資的唯一管理邊界，和member B的 `seq-command.md` 一致（`FR-STN-22`、`FR-STN-24`、`FR-COL-26`、`FR-COL-27`）。`getSupply()` 回傳總量 F、已預留 R、可用 A；`available()` 回傳 `total - reserved`。每筆預留只結算一次，由 `TaskDispatcher` 依 `Task.reservedSupply` 檢查。
- **建造的生命週期**（HW5 SDS 決定）：預留成功後，`Station` 立即在該格建立 `built = false` 的設施，佔住該格；建造完成時 `TaskDispatcher` 呼叫 `completeBuild()`，由 `Station` 結算建造預留並設 `built = true`；取消時呼叫 `cancelBuild()`，由 `Station` 釋放預留並移除該設施。完整度、`neighbors()`、自動化設施數都只看已建成設施。位置超出地圖或該格已有設施時，`requestBuild()` 拒絕，不預留物資。
- **`Station` 與 `TaskDispatcher` 互相依賴**：`Station` 交出建造與維修工作，`TaskDispatcher` 回報結果、提出物資請求、指派操作者（`assignOperator()`／`releaseOperator()`），兩邊只經 `IF-03` 溝通。這是已知的耦合點。
- **同一名殖民者的危機效果不疊加**（SRS 沒有規定，PR #7 決定）：殖民者在前一次「殖民者狀態惡化」的 30 秒還沒結束時又被選中，以新事件**覆蓋**舊事件：等級取兩次中較高者，持續時間從新事件開始重新計時 30 秒。理由是疊加會讓 D 在短時間內翻倍，可能一次致命，違背客戶「不會因為單一事件而直接失敗」（訪談 #1 A-Q7）。`Colonist.receiveCrisis()` 依此處理。
- **完整度的公式**（`Station.computeIntegrity()`，`FR-STN-12`、`13` 規定在設計階段決定）：

  > 完整度 = max(0, 100 − 0.2 × 所有設施損壞程度的總和)

  - **為什麼用加總，不用平均**：SRS 3.2 要求「多蓋設施本身不能讓完整度上升」。用平均時，多蓋幾座沒受損的便宜設施就會把平均拉低，玩家可以靠灌設施數避免輸；用加總，損壞的嚴重程度不受設施數量影響，只能靠維修來救，符合客戶要的「連鎖崩壞」（訪談 #1 A-Q7）。取捨是：完整度量的是「總共壞了多少」，不是「還剩幾成是好的」，大太空站和小太空站都是壞到相同程度就輸。
  - **數值檢查**：1 座設施全毀扣 20 個百分點；約 4 座全毀（損壞總和 ≥ 376）時完整度低於 25%，觸發失敗（`FR-CORE-08`），和 SRS 3.1 說明「至少要 4 次事件」一致。係數 0.2 放在設定檔，依試玩調整（`NFR-07`）。
  - **對危機的限制**：`FR-STN-18` 規定單一事件直接造成的完整度下降不超過 20 個百分點，換算後，**一次事件對所有設施（含隕石波及的相鄰設施）造成的損壞加總，不能超過 100 個百分點**。實作 `Crisis.severity` 的換算時要遵守。
- **連鎖損壞由 `Station.dailyDecay()` 處理**：每天換日時，對每個受損設施 +10 個百分點；損壞達 50% 以上的設施，再讓 `neighbors()` 各 +5 個百分點（`FR-STN-17`）。**判斷都用當天開始時的損壞程度 d₀**（HW5 SDS 決定），不用計算途中的值，所以結果不受處理順序影響，也符合 `FR-STN-17` 的驗收條件「損壞 40% 時相鄰設施不受影響」。同時鄰接多座 d₀ ≥ 50 的設施時 +5 疊加；`damage` 上限 100。
- **維修工作不重複**：`Station.onFacilityDamaged()` 只在該設施還沒有有效的維修工作時，才向 `TaskDispatcher` 建立一項（`FR-STN-23`）。維修完成時 `TaskDispatcher` 呼叫 `Station.completeRepair()`，由 `Station` 呼叫 `facility.repair()` 並重算完整度。
- **危機經 `Station` 讓設施受損**（HW5 SDS 決定）：設施類危機先向 `Station` 取得候選設施（隕石撞擊用 `getBuiltFacilities()`、通訊干擾用 `getCommFacilities()`、設備故障用 `getOperatingFacilities()`），用 `CrisisManager` 以 `seed` 建立的亂數挑目標（`NFR-08`），再呼叫 `Station.damageFacilities()`；隕石撞擊的相鄰設施由目標的 `neighbors()` 取得。`damageFacilities()` 一次處理一個事件的所有損壞，只重算一次完整度，再為受損設施呼叫 `onFacilityDamaged()`。危機不直接呼叫 `Facility.takeDamage()`。
- **沒有目標時改抽其他危機**（HW5 SDS 決定）：設施類危機找不到符合條件的設施時（例如沒有運作中的設施），改抽另一種有目標的危機。地圖上一定有已建成設施與通訊設施（`FR-STN-19`、`21`），所以每天至少 1 個事件（`FR-CRI-01`）一定做得到。沒有存活殖民者時遊戲已經失敗（`FR-CORE-10`），不會再觸發危機。
- **`Wave` 由 `CrisisManager` 擁有**：`GameClock` 只呼叫 `CrisisManager` 的 `onNewDay()`（排程當日波次）、`tick()`（到觸發秒數時呼叫 `wave.trigger()`）、`onDayEnd()`（收集發展指標、更新係數、寫除錯紀錄），不直接操作 `Wave`，和 `seq-crisis.md` 一致。
- **失敗判定集中在 `GameClock.checkFailure()`**：每次 `tick()` 都檢查完整度 < 25%、通訊中斷累計 120 秒、殖民者全滅三個條件（`FR-CORE-08`～`10`）。`commDownSeconds` 在任一座通訊設施修好時歸零。
- **危機的亂數由 `CrisisManager.seed` 決定**，同一個種子、同樣的操作會得到同樣的危機序列（`NFR-08`）；`writeDebugLog()` 只寫到紀錄檔，不顯示在畫面上（`NFR-09`、`FR-CRI-14`）。
- **`Crisis.severity`**：嚴重度的換算留到實作，數值要靠試玩調整（`NFR-10`），但要遵守：一波的強度等於各事件嚴重度的總和（SRS 3.3）；設施類事件的嚴重度就是它造成的損壞總量，不超過 100（`FR-STN-18`）；`ColonistDeterioration` 的嚴重度就是 `level`（`FR-CRI-09`）。
- **殖民者狀態只用存活人數代表**（HW5 SDS 決定）：`DevelopmentMetrics` 只有 `aliveColonists`，由各 `Colonist` 的 `isAlive` 計算；`FR-CRI-11`「至少考慮殖民者狀態」以存活人數滿足。代價是這項指標只在有人死亡時才變。
