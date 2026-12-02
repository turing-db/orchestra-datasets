# energy_grid: Severn Vale Power Networks

**Use it for:** supply paths and back-feeding, outage blast radius, root cause of a loss of supply, Guaranteed Standards and IIS exposure, beneficial ownership and conflicts of interest, connection queues blocked by reinforcement, OT cyber exposure, asset health and missed inspections.

## What the graph is

Severn Vale Power Networks is a fictional electricity distribution network operator (DNO). Its licence area covers Gloucestershire, Herefordshire and Worcestershire. The graph holds the whole chain an agent in a DNO would work across:

- the network, from the four grid supply points down to customers' meters
- the generation and storage connected to it, and who ultimately owns it
- two years of operations: faults, outages, restoration, crews, work orders, inspections and vegetation surveys
- monthly load metrics and quarterly health indices
- the commercial side: connection applications, reinforcement projects, flexibility contracts, PPAs and energy suppliers
- the regulation it answers to, through the shared enterprise layer

The data runs from December 2024 to November 2026. "Today" in the graph is 2 December 2026.

### Real, derived and synthetic

| Part | Status |
|---|---|
| Towns, counties, approximate latitude and longitude | Real |
| Voltage levels and the shape of a GB distribution network (GSP 400/132 kV, BSP 132/33 kV, primary 33/11 kV, secondary 11 kV/400 V) | Real |
| GSP sites (Walham, Feckenham, Bishops Wood, Iron Acton) | Real National Grid sites. Their 132 kV arrangements here are synthetic. |
| Regulations, codes and their requirement names (RIIO-ED2 licence, IIS, the Electricity (Standards of Performance) Regulations 2015, ESQCR 2002, Distribution Code, Grid Code, NIS Regulations 2018, Electricity at Work Regulations 1989, CDM 2015, F-gas rules) | Real names. The requirement text is paraphrased. |
| ENA flexibility products (Sustain, Secure, Dynamic, Restore), the Ofgem regulatory year (April to March), CNAIM health index bands | Real conventions |
| Storm Darragh (6-7 Dec 2024) | Real storm. Its effect on this network is synthetic. |
| The operator, every company, person, asset, reading, outage, contract and payment | Synthetic |
| Guaranteed Standards amounts (GBP 95 domestic, GBP 150 non-domestic, GBP 45 per further 12 hours) and IIS penalty values | Illustrative. Check current rates before quoting them. |

**Scale.** Substations, circuits, feeders, switchgear and relays are modelled one for one for a region of this size. Service points, meters and customers are a sample of about 1 in 70 real connections. Each secondary substation carries `customers_served`, the full count. Outage `customers_interrupted` and `customer_minutes_lost` use the full counts. Counts of `Customer` nodes behind an outage are sampled counts.

## Size

100,370 nodes and 283,840 edges, 64 node types and 106 edge types.

## Schema

The supply chain points **upstream**. Every hop is `FED_FROM`, so a customer reaches the grid by walking outwards, and a blast radius walks the arrows backwards.

```
Customer -SUPPLIED_VIA-> ServicePoint -FED_FROM-> LVFeeder -FED_FROM-> SecondarySubstation -FED_FROM-> HVFeeder
   -FED_FROM-> PrimarySubstation -FED_FROM-> Circuit33kV -FED_FROM-> BulkSupplyPoint -FED_FROM-> Circuit132kV
   -FED_FROM-> GridSupplyPoint -FED_FROM-> TransmissionInterface

Circuit|HVFeeder -HAS_SEGMENT-> Segment (CableSegment | OverheadLineSegment) -NEXT_SEGMENT-> Segment
SecondarySubstation -TEED_FROM-> Segment          NormallyOpenPoint -CONNECTS-> HVFeeder|Circuit33kV  (x2: the back-feed)
Transformer|Switchgear -LOCATED_AT-> Substation   Switchgear -SWITCHES-> HVFeeder|Circuit
ProtectionRelay -TRIPS-> CircuitBreaker   -INSTALLED_AT-> Substation   -RUNS_FIRMWARE-> FirmwareVersion <-AFFECTS- CyberAdvisory
RTU -MONITORS-> Substation   RTU -COMMS_VIA-> CommsLink -TERMINATES_AT-> ControlCentre   ProtectionRelay|SensorChannel -READ_VIA-> RTU
SensorChannel|HealthIndexScore|AssetMetric|WorkOrder -FOR_ASSET-> asset        HealthIndexScore -NEXT_SCORE-> HealthIndexScore

Meter|LowCarbonTech -INSTALLED_AT-> ServicePoint     Meter -SUPPLIED_BY-> Company:Supplier
Customer -HAS_PSR-> PSRRegistration -NEEDS-> PSRNeed           PSRRegistration -REGISTERED_BY-> Company:Supplier

GenerationSite -CONNECTED_TO-> HVFeeder|PrimarySubstation|Circuit33kV|BulkSupplyPoint
Company -OWNS {share}-> Company ... -OWNS {share}-> GenerationSite      (SPV <- holdco <- fund <- ... <- UltimateOwner)
Enterprise -LEGAL_ENTITY-> Company:Licensee <-OWNS- ... (the licensee's own group)
FlexContract -PROVIDER-> Company   -BUYER-> Company:Licensee   -FOR_ZONE-> PrimarySubstation   -USES_ASSET-> GenerationSite
PPA -FOR_ASSET-> GenerationSite   -SELLER-> Company:SPV   -BUYER-> Company
ConnectionApplication -CONNECTS_AT-> Substation   -APPLICANT-> Company   -DEPENDS_ON-> ReinforcementProject   -QUEUED_BEHIND-> ConnectionApplication
ReinforcementProject -REINFORCES-> Transformer|Substation   -HAS_WORK_ORDER-> WorkOrder -DEPENDS_ON-> WorkOrder

Fault -ON_ASSET-> Segment|LVFeeder|SecondarySubstation   Fault -CAUSED-> Outage -INTERRUPTED-> HVFeeder|LVFeeder|...
RestorationStep -FOR_OUTAGE-> Outage   -RESTORED-> SecondarySubstation|LVFeeder   -OPERATED-> NormallyOpenPoint   -BY_CREW-> Crew
Fault -ATTRIBUTED_TO-> VegetationSurvey -ON_SEGMENT-> OverheadLineSegment      Outage -DURING-> WeatherEvent
WorkOrder -RAISED_FROM-> Fault|Inspection|CyberAdvisory|SensorChannel   -ASSIGNED_CREW-> Crew -BASED_AT-> Depot   -USES_PART-> SparePart
Inspection -INSPECTED-> asset   -INSPECTED_BY-> Employee   -EVIDENCES-> Control
GSPayment -OWED_TO-> Customer   -FOR_OUTAGE-> Outage   -UNDER-> Requirement
Outage|IISImpact -COUNTS_TOWARDS-> IISPeriod -UNDER-> Regulation       AuditFinding -CONCERNS-> asset|record
```

## Node types

Every node has `sid` (its key, for example `pss:bromyard`), `name` and `code`. Several nodes carry two labels (`Substation` + `PrimarySubstation`, `Switchgear` + `RingMainUnit`, `Company` + `SPV`), so you can query at either level. Health indices follow CNAIM: `health_index` from 0.5 to 10, **higher is worse**, banded HI1 (good) to HI5 (end of life).

| Label | Count | Key properties (type) | Example |
|---|---|---|---|
| `TransmissionInterface` | 1 | `voltage` (str) | National Grid transmission system |
| `Substation`:`GridSupplyPoint` | 4 | `lat`, `lon` (float), `voltage` (str) | Walham GSP |
| `Substation`:`BulkSupplyPoint` | 12 | `county`, `customers_served` (int) | Gloucester BSP, 95,740 customers |
| `Substation`:`PrimarySubstation` | 73 | `town`, `firm_capacity_mw`, `peak_utilisation_pct`, `headroom_mw` (float), `customers_served` (int) | Bromyard primary |
| `Substation`:`SecondarySubstation` | 4,660 | `kind` (ground_mounted, pole_mounted), `rating_kva` (float), `customers_served` (int), `health_index`, `hi_band` | Station Road, Gloucester, 25 kVA, 7 customers |
| `Circuit`:`Circuit132kV` / `Circuit33kV` | 24 / 129 | `rating_mva` (float), `voltage` (str) | Leominster - Bromyard 33 kV circuit 1 |
| `HVFeeder` | 417 | `rating_mva`, `customers_served` (int), `urban` (bool) | Bromyard 11 kV Hop Kiln |
| `LVFeeder` | 9,626 | `length_km` (float) | Station Road, Gloucester LV way 1 |
| `Segment`:`CableSegment` / `OverheadLineSegment` | 1,709 / 1,182 | `voltage`, `length_km`, `year_installed` (int), `construction`, `health_index`, `hi_band`, `seq`, `lat`, `lon` | PILC 0.15 in2, 1971, HI5 |
| `Transformer` (+ `SuperGridTransformer` 8, `GridTransformer` 29, `PrimaryTransformer` 129) | 166 | `rating_mva`, `year_installed`, `manufacturer`, `health_index`, `hi_band`, `oil_volume_l` | Pershore T2, 1968, HI5 |
| `Switchgear` (+ `CircuitBreaker` 796, `RingMainUnit` 3,370, `Recloser` 98, `NormallyOpenPoint` 321) | 4,585 | `insulation` (oil, SF6, vacuum), `sf6_kg` (float), `state` (closed, open), `remote_controlled` (bool, NOPs) | NOP0296, open, remote |
| `ProtectionRelay` | 796 | `vendor`, `model`, `functions` (list), `remote_access` (bool) | Varnex VPR-700 |
| `FirmwareVersion` | 10 | `vendor`, `model`, `version`, `released` | Varnex VPR-700 firmware 3.4.1 |
| `RTU`, `CommsLink`, `ControlCentre` | 495, 495, 2 | `protocol`; `kind` (fibre, microwave, UHF radio, 4G cellular), `latency_ms`, `redundant` | Walham GSP fibre link, 7.7 ms |
| `SensorChannel` | 569 | `measure`, `unit`, `last_value`, `threshold` (float), `alarm` (bool), `alarm_since` | partial discharge 4,100 pC, alarm |
| `AssetMetric` | 7,044 | `month` (YYYY-MM), `load_mw`, `utilisation_pct`, `losses_mwh`, `min_load_mw` (float), `reverse_power` (bool) | Gloucester BSP 2024-12, 72.5% |
| `HealthIndexScore` | 3,584 | `quarter` (2025-Q1), `health_index`, `hi_band`, `pof` (float) | Pershore T2 2026-Q4, 8.4, HI5 |
| `Inspection` | 5,228 | `kind`, `scheduled`, `status` (completed, deferred, skipped), `skip_reason`, `defects_found` (int) | skipped, inspector vacancy |
| `ServicePoint` | 11,355 | `mpan`, `lat`, `lon`, `phases`, `profile_class` (int) | MPAN 2200000000001 |
| `Meter` | 11,355 | `kind` (SMETS2 smart, traditional, half-hourly CT...), `installed` | SMETS2 smart |
| `Customer` | 11,355 | `kind` (domestic, commercial, industrial), `annual_kwh` (int), `since` | Amara Usman household |
| `PSRRegistration` | 1,621 | `registered_on`, `last_verified`, `source`, `password_set` (bool) | PSR0000009 |
| `PSRNeed` | 12 | `critical` (bool) | Medically dependent on electricity (equipment) |
| `LowCarbonTech` (+ `RooftopSolar` 1,365, `EVCharger` 1,602, `HeatPump` 927) | 3,894 | `kind`, `rating_kw` (float), `installed`, `notified` (bool) | HeatPump, 11.7 kW, not notified |
| `GenerationSite` (+ `SolarFarm` 24, `BatteryStorage` 11, `AnaerobicDigestion` 7, `GasPeaker` 5, `WindFarm` 4, `Hydro` 4) | 55 | `kind`, `rating_mw`, `export_mw` (float), `duration_h` (batteries), `fuel`, `commissioned`, `lat`, `lon` | Hallow Battery Storage, 49.9 MW |
| `Company` (+ `SPV` 56, `HoldingCompany` 16, `Fund` 6, `ParentCompany` 1, `UltimateOwner` 6, `Licensee` 1, `Supplier` 12, `FlexProvider` 6, `Developer` 11, `Offtaker` 3, `Contractor` 1) | 118 | `kind`, `jurisdiction`, `company_number` | Corvid Infrastructure Partners Ltd |
| `PPA` | 39 | `structure`, `price_gbp_mwh` (float), `start`, `term_years` (int) | indexed, GBP 54/MWh |
| `FlexContract` | 42 | `product` (Sustain, Secure, Dynamic, Restore), `capacity` (MW, float), `availability_gbp`, `price_gbp_mwh`, `term_months`, `conflict_check` | FLX-2025-014 |
| `ConnectionApplication` | 306 | `technology`, `requested_mw` (float), `direction` (import, export), `status`, `applied_on`, `queue_position` (int), `gsp` | CA-2025-0187, 30 MW |
| `ReinforcementProject` | 24 | `budget_gbp`, `planned_completion`, `forecast_completion`, `delay_days` (int), `status` | Ledbury primary transformer replacement |
| `Fault` | 1,224 | `cause`, `occurred_at`, `protection_operated` | cable joint failure |
| `Outage` (+ `UnplannedOutage` 1,224, `PlannedOutage` 381) | 1,605 | `started_at`, `restored_at`, `duration_min`, `customers_interrupted`, `customer_minutes_lost` (int), `voltage`, `cause`, `notice_days` | INC-2026-00114 |
| `RestorationStep` | 2,362 | `seq`, `at`, `minutes_after_start`, `customers_restored` (int), `action` | Back-feed ... by closing NOP0299 |
| `WorkOrder` | 2,295 | `kind`, `raised`, `due`, `status` (completed, open, scheduled, awaiting parts, awaiting outage, overdue), `overdue` (bool), `priority`, `blocked_reason` | WO-2025-02238 |
| `Crew`, `Depot`, `Vehicle` (+ `MobileGenerator` 16) | 39, 8, 84 | `kind`; `lat`, `lon`; `registration`, `rating_kva` | Hereford substation fitting crew 3 |
| `SparePart` | 34 | `stock` (int), `lead_time_weeks` (int), `critical` (bool), `unit_price` | 33/11 kV 12/24 MVA transformer, stock 0, 78 weeks |
| `VegetationSurvey` | 770 | `clearance_m`, `required_clearance_m` (float), `status` (compliant, cut_due, overdue), `species`, `ash_dieback` (bool), `next_cut_due` | overdue, `next_cut_due` passed |
| `GSPayment` | 397 | `standard` (GS2, GS2 severe weather, GS2A), `amount` (float), `hours_off`, `status`, `paid_on`, `paid_late` (bool) | GS2, GBP 95, 13.9 hours off |
| `IISPeriod` | 3 | `ci_target`, `ci_actual`, `cml_target`, `cml_actual` (float), `customers_base` | RY2025/26 |
| `IISImpact` | 65 | `ci_actual`, `cml_actual`, `penalty_gbp` (float), `exceptional_event_claimed` (bool) | Bromyard, GBP 305,795 |
| `CyberAdvisory` | 2 | `severity`, `cvss_score` (float), `published`, `summary`, `status` | SVA-2026-031, critical, 9.1 |
| `WeatherEvent` | 2 | `kind`, `severe_weather_category` (int), `exceptional_event_claimed` (bool) | Storm Darragh |

Plus the enterprise layer (see below): 947 `Employee`, 57 `Role`, 13 `Department`, 12 `BusinessProcess` with 68 `ProcessStep`, 21 `SOP`, 13 `System`, 18 `Dataset`, 10 `Regulation`, 43 `Requirement`, 45 `Control`, 25 `Risk`, 8 `KPI`, 5 `Audit` with 10 `AuditFinding`, and 9,138 `WorkItem`.

## Edge types

| Type | From | To | Count | Properties |
|---|---|---|---|---|
| `FED_FROM` | ServicePoint, LVFeeder, SecondarySubstation, HVFeeder, PrimarySubstation, Circuit, BulkSupplyPoint, GridSupplyPoint | the next element upstream | 26,368 | |
| `SUPPLIED_VIA` | Customer | ServicePoint | 11,355 | |
| `INSTALLED_AT` | Meter, LowCarbonTech, ProtectionRelay | ServicePoint, Substation | 16,045 | |
| `SUPPLIED_BY` | Meter | Company:Supplier | 11,355 | |
| `HAS_SEGMENT`, `NEXT_SEGMENT` | Circuit, HVFeeder / Segment | Segment | 2,891 / 2,321 | |
| `TEED_FROM` | SecondarySubstation | Segment | 4,660 | |
| `LOCATED_AT` | Switchgear, Transformer | Substation (reclosers: Segment) | 4,751 | |
| `SWITCHES` | Switchgear | HVFeeder, Circuit, Substation (bus section) | 4,264 | |
| `CONNECTS` | NormallyOpenPoint | HVFeeder, Circuit33kV (always two) | 642 | |
| `TRIPS`, `RUNS_FIRMWARE` | ProtectionRelay | CircuitBreaker / FirmwareVersion | 796 / 796 | |
| `SUPERSEDED_BY` | FirmwareVersion | FirmwareVersion | 4 | |
| `AFFECTS`, `ISSUED_UNDER`, `ENGAGES` | CyberAdvisory | FirmwareVersion / Regulation / Requirement | 2 / 2 / 1 | |
| `MONITORS`, `COMMS_VIA`, `TERMINATES_AT` | RTU / RTU / CommsLink | Substation / CommsLink / ControlCentre | 495 / 495 / 647 | |
| `READ_VIA` | SensorChannel, ProtectionRelay | RTU | 1,295 | |
| `FOR_ASSET` | AssetMetric, HealthIndexScore, SensorChannel, WorkOrder | the asset | 13,531 | |
| `NEXT_SCORE` | HealthIndexScore | the next quarter's score | 2,290 | |
| `INSPECTED`, `INSPECTED_BY`, `EVIDENCES` | Inspection | asset / Employee / Control | 5,228 / 4,749 / 5,228 | |
| `HAS_PSR`, `NEEDS`, `REGISTERED_BY` | Customer / PSRRegistration | PSRRegistration / PSRNeed / Supplier | 1,621 / 2,396 / 1,621 | |
| `CONNECTED_TO` | GenerationSite | HVFeeder, PrimarySubstation, Circuit33kV, BulkSupplyPoint | 55 | `connection_voltage` |
| `OWNS` | Company | Company, GenerationSite | 163 | `share` (0 to 1) |
| `LEGAL_ENTITY` | Enterprise | Company:Licensee | 1 | |
| `PROVIDER`, `BUYER`, `FOR_ZONE`, `USES_ASSET` | FlexContract | Company / Licensee / PrimarySubstation / GenerationSite | 42 / 42 / 42 / 1 | |
| `SELLER`, `BUYER`, `FOR_ASSET` | PPA | SPV / Supplier or Offtaker / GenerationSite | 39 each | |
| `AGGREGATES` | Company:FlexProvider | LowCarbonTech | 900 | |
| `CONNECTS_AT`, `APPLICANT` | ConnectionApplication | Substation / Company | 306 / 306 | |
| `DEPENDS_ON` | ConnectionApplication, WorkOrder | ReinforcementProject, WorkOrder | 27 | |
| `QUEUED_BEHIND` | ConnectionApplication | the application ahead in the same GSP queue | 201 | |
| `REINFORCES`, `HAS_WORK_ORDER`, `MANAGED_BY` | ReinforcementProject | Transformer, Substation / WorkOrder / Employee | 48 / 51 / 24 | |
| `ON_ASSET`, `CAUSED` | Fault | Segment, LVFeeder, SecondarySubstation / Outage | 1,224 / 1,224 | |
| `INTERRUPTED` | Outage | HVFeeder, LVFeeder, Circuit, PrimarySubstation, GenerationSite | 1,613 | |
| `FOR_OUTAGE` | RestorationStep, GSPayment, IISImpact | Outage | 2,752 | |
| `RESTORED` | RestorationStep | SecondarySubstation, LVFeeder | 7,984 | |
| `OPERATED`, `BY_CREW`, `USED_VEHICLE` | RestorationStep | NormallyOpenPoint / Crew / Vehicle | 448 / 1,125 / 2 | |
| `ATTRIBUTED_TO`, `PRECEDED_BY_ALARM` | Fault | VegetationSurvey / SensorChannel | 64 / 1 | |
| `DURING`, `COINCIDED_WITH`, `FOR_WORK_ORDER` | Outage | WeatherEvent / Outage / WorkOrder | 123 / 1 / 381 | |
| `ON_SEGMENT`, `SURVEYED_BY` | VegetationSurvey | Segment / Employee | 770 / 770 | |
| `RAISED_FROM`, `ASSIGNED_CREW`, `USES_PART` | WorkOrder | Fault, Inspection, CyberAdvisory, SensorChannel / Crew / SparePart | 1,861 / 2,294 / 1,748 | `quantity` on `USES_PART` |
| `BASED_AT`, `IN_CREW`, `ASSIGNED_TO_CREW`, `STOCKED_AT` | Crew, Vehicle / Employee / Vehicle / SparePart | Depot / Crew / Crew / Depot | 58 / 210 / 68 / 156 | `crew_role`, `quantity` |
| `OWED_TO`, `UNDER` | GSPayment / GSPayment, IISImpact, IISPeriod | Customer / Requirement, Regulation | 397 / 465 | |
| `COUNTS_TOWARDS` | Outage, IISImpact | IISPeriod | 1,574 | `weight` (1.0, or 0.5 for planned) |
| `CONCERNS` | AuditFinding | asset, Inspection, FlexContract, CyberAdvisory, Outage | 19 | |
| `REALISED` | Outage, Fault, FlexContract, ConnectionApplication | Risk | 4 | |
| `RECORDED_IN` | every operational record | Dataset | 89,869 | |

The enterprise layer edges (`HAS_ROLE`, `INSTANCE_OF`, `ABOUT`, `ASSIGNED_TO`, `SATISFIED_BY`, ...) are described in [the enterprise layer](../../docs/enterprise-layer.md).

## Stories in the data

### 1. The Bromyard cascade (14 January 2026)

- **The weak point.** Bromyard primary is fed from Leominster BSP by two 33 kV circuits. Section 2 of circuit 1 is a 1971 PILC cable with 14 joints. Its health index went from HI4 to HI5. Its partial discharge channel has been in alarm at 4,100 pC (threshold 2,500) since 2 December 2025. A PD investigation work order was raised on 9 December and is still `scheduled`. The section has two earlier joint repairs (2023, 2024).
- **The trigger.** On 13 January circuit 2 was released for planned reconductoring (`INC-2026-PLN-0113`). Its N-1 check is recorded as "passed (alarm on circuit 1 not considered)".
- **The failure.** At 06:42 on 14 January a joint on circuit 1 failed (`FLT-2026-00114`). The fault reached the primary, all 6 of its 11 kV feeders, every secondary below them, 3,528 customers and the Bredenbury Solar Farm (8.5 MW).
- **Restoration.**
  - Four feeders were back-fed through remote-controlled normally-open points from Tenbury Wells, Leominster, Martley and Ledbury, within 44 to 67 minutes.
  - Two feeders (Kingsway, Severn Way) are radial. Half their customers went on mobile generators at 6 h 12 min. The rest waited 19 h 23 min for the joint to be replaced.
  - Two of the back-feeding primaries (Martley, Ledbury) have negative headroom, so the back-feed itself ran them over firm capacity.
- **Consequences.**
  - 29 sampled customers are owed the GS2 base payment (GBP 95 domestic, GBP 150 non-domestic), GBP 2,975 in total. 7 of them are on the PSR, including medically dependent households.
  - An `IISImpact` of 728,083 customer minutes lost and an illustrative GBP 305,795 penalty, which cannot be claimed as exceptional.
  - An audit finding (`f_gs_late`) says 11% of the payments were late.
- **Risks realised:** `r_n1_loss` and `r_cable_failure`.

### 2. The Hallow battery conflict of interest

- **The contract.** Hallow Battery Storage (49.9 MW) sells a Dynamic flexibility contract (`FLX-2025-014`, GBP 2.15m) to the licensee in the Worcester North constraint zone. Its recorded conflict check is "passed (direct provider only)".
- **The ownership chain.** Walk the `OWNS` chain upwards: Hallow Storage Ltd, Teme Storage Midco, Teme Storage Holdco, Kestrel Energy Storage Fund II LP (60% from Corvid Fund III), Corvid Infrastructure Fund III LP, Corvid Fund Nominees, and finally Corvid Infrastructure Partners Ltd. That is 6 ownership hops to the SPV and 7 to the battery, for an effective stake of 21%.
- **The other side of the contract.** Corvid Infrastructure Partners also holds 72% of the licensee itself, through Corvid Utilities Holdings, Severn Vale Group and Severn Vale Networks Holdings.
- **Why it is hard to see.** Corvid is not the largest owner of the battery: Aldermoor holds 40% effective. Marlowe Pension Scheme is a minority owner on both sides (28% of the licensee's group, and an LP in 4 of the 6 funds). Only an effective-share roll-up on both sides separates control from a passive stake.
- **The paper trail.** The DSO audit finding `f_flex_coi` says checks stopped at two ownership levels. The `flex_conflict_check` control is rated `not_effective`.

### 3. Much Marcle stuck behind Ledbury

- **The application.** Much Marcle solar and storage (30 MW, `CA-2025-0187`) accepted its offer in May 2025 for a June 2026 connection. It depends on the Ledbury primary transformer replacement (`RP-0001`), now 290 days late.
- **The blocker.** The project's install work order is `overdue` since 6 March 2026. The new 33/11 kV 12/24 MVA transformer failed factory acceptance test. There are none in stock (lead time 78 weeks).
- **Knock-on.** The protection upgrade work order depends on the install and is `awaiting parts`. It needs Varnex VPR-700 relays, the model in story 4.
- **The queue.** Five more Ledbury applications (57 MW in total with Much Marcle) depend on the same project and sit behind it in the Feckenham GSP queue. Ledbury primary is already over firm capacity at peak.

### 4. Varnex relay firmware under NIS

- **The advisory.** `SVA-2026-031` (critical, CVSS 9.1, published 15 September 2026) affects Varnex VPR-700 firmware 3.4.1.
- **The exposure.** 70 relays run that firmware at 9 substations: Worcester and Hereford BSPs, and the Worcester North, Hereford South, Droitwich, Evesham, Malvern, Ledbury and Pershore primaries. The two BSPs alone supply about 180,000 customers, and some relays have remote access enabled.
- **Progress.** Only the two BSPs are patched. The other work orders are `scheduled`, `open` or `awaiting outage`.
- **The paper trail.** The OT audit finding `f_patch_sla` (7 of 9 unpatched after 58 days) sits against the `firmware_patch_sla` control, which satisfies NIS Regulation 10. The 90-day limit falls on 14 December 2026.

### 5. Pershore T2: worse condition, no inspections

- **The decline.** Pershore T2 (1968) went from health index 2.6 (HI1) in 2025-Q1 to 8.4 (HI5) in 2026-Q4. Its acetylene DGA channel is in alarm.
- **The missed inspections.** Every quarterly inspection of Pershore primary in 2026 is `skipped`: storm response, access, inspector vacancy, not rebooked. Both 2026 oil samples were skipped too (laboratory contract lapsed).
- **The audit.** Finding `f_insp_skipped` (high, open) `CONCERNS` the transformer, the site and each skipped inspection, against the `sub_inspection` control (ESQCR regulation 3 and 5).
- **The overlap.** Pershore is also on the firmware advisory list and among the most loaded primaries.

### Background patterns worth finding

- **Storm Darragh.** 95 outages in Herefordshire and west Gloucestershire, and 74 million customer minutes lost. It is claimed as an exceptional event, so it is kept out of the IIS totals. It produced all 283 GS2 severe weather payments.
- **IIS performance.** RY2025/26 ended over target: CI 60.6 against 48, CML 42.8 against 28.8. RY2024/25 only covers December to March in this data.
- **Vegetation.** 64 faults are attributed to a span's vegetation survey, and 37 of those surveys were `overdue` (ESQCR clearances). Herefordshire and Forest of Dean feeders dominate the worst-served list.
- **Single points of failure.** 17 of the 73 primaries hang off a single 33 kV circuit.
- **Unnotified LCTs.** About 15% of rooftop solar, EV chargers and heat pumps are `notified: false`.
- **GS2A.** 72 sampled customers had four or more 3-hour interruptions in a year and are owed a GS2A payment.

## Questions it answers

All of these are in [`queries.cypher`](queries.cypher). Hop counts are along the pattern.

1. Which grid supply point carries the most customers? (4 hops)
2. Which primaries run over firm capacity, and how much flexibility is contracted there?
3. Which 11 kV feeders lost the most customer minutes in two years?
4. **Upstream supply path.** Trace a medically dependent Bromyard customer back to the GSP, with every alternative circuit. (11 hops)
5. Which primaries hang off a single 33 kV circuit, and how many customers is that?
6. **Blast radius.** If one 33 kV cable section fails, which feeders go off, and which vulnerable customers sit behind them? (10 hops)
7. **Back-feed.** Through which normally-open points can each Bromyard feeder be supplied, from which primary and BSP, and with how much headroom? (7 hops)
8. **Root cause.** What failed at Bromyard, what was its condition history and alarm, and which planned outage left it without a second circuit? (6 hops)
9. What did the Bromyard event cost in GS payments, PSR exposure and IIS penalty? (5 hops)
10. **Compliance trace.** Which GS regulation covers those payments, which control checks them, who owns it, and how many were late? (7 hops)
11. **Ownership roll-up.** How much generation does each ultimate owner effectively control, multiplying shares along every chain? (up to 8 hops)
12. **Conflict of interest.** Does any flexibility provider share a controlling owner with the licensee buying from it? (up to 14 hops)
13. Why is Much Marcle not connected? Show the project, work orders, parts and crews. (6 hops)
14. Which reinforcement projects with overdue work orders hold up the most connection capacity?
15. Which substations run the vulnerable relay firmware, with how much remote access, and what is the patch status? (7 hops)
16. **NIS trace.** Which NIS requirements have failing controls, what did the audit find, and who is fixing it? (6 hops)
17. Which transformers got worse while their inspections were skipped, and is there an audit finding? (5 hops)
18. **ESQCR trace.** Which feeders had tree outages on overdue spans, and which control should have prevented them? (9 hops)
19. How much SF6 sits in switchgear in each BSP area? (F-gas) (6 hops)
20. **Where the hours go.** Which steps take the most staff hours, breach their SLA most often and still have open work, and who does them? (3 hops)

More to try:

- If Worcester BSP were lost, which customers could be back-fed through 33 kV NOPs to another BSP?
- Which flexibility providers aggregate EV chargers on feeders that saw reverse power flow in summer?
- Which PSR customers' registrations were last verified over two years ago and sit on a single-circuit primary?
- Which suppliers have the most customers owed GS payments? Suppliers need telling.
- Which crews and depots handled the most P1 fault work orders during Storm Darragh?

## How it links to the enterprise layer

- **Records and datasets.** Every operational record has `RECORDED_IN` to its dataset:
  - outages, faults and restoration steps: the ADMS `outage_log`
  - customers and meters: CRM `customer_accounts`
  - PSR registrations: `psr_register`
  - companies: ERP `counterparties`
  - ...and so on. The full list is on the `Dataset` nodes' `record_labels`.
- **Work items.** `WorkItem` nodes cover:
  - the 260 largest unplanned outages and the Bromyard event (fault response, 9 steps)
  - 120 planned outages
  - every connection application and reinforcement project
  - every flexibility contract
  - a sample of GS payments, primary inspections, open work orders, PSR registrations and vegetation surveys
  - the cyber advisory
- **The organisation.**
  - Departments are based at depots (`Department -BASED_AT-> Depot`).
  - Field employees are crew members (`Employee -IN_CREW-> Crew`).
  - Inspectors and vegetation surveyors are linked to their records.
  - Reinforcement projects are `MANAGED_BY` a project manager.
- **Audits.** Audit findings `CONCERNS` the operational records they are about. So a path runs Regulation, Requirement, Control, AuditFinding, asset or record.
- **Who does the work.** People run every step. Each `ProcessStep` is `PERFORMED_BY` a role, and each work item is `ASSIGNED_TO` an employee, with `hours_taken`, `sla_breached` and `status`. Steps carry an `automatable` flag for work the company thinks software could do. Query 20 ranks the steps by staff hours, SLA breaches and open work.
- **Where an agent could help.** Fault triage and back-feed proposals, checking PSR customers during an outage, working out Guaranteed Standards payments before they fall late, moving the connections queue, and flagging assets whose inspections keep slipping.

## Write-back examples

The graph ships with no agents, so register your agent first as an `Agent` node, for example `(g:Agent {code: "my_agent"})`, as shown in [building agents](../../docs/building-agents.md). Each statement below creates a node and its edges together. Run all of a run's statements inside one change (`new_change()`, the statements, then `CHANGE SUBMIT`) with no `COMMIT` between them, so the run adds a single commit to the graph.

```cypher
// Your agent records the conflict it found on a flexibility contract and cites the licence condition
MATCH (fc:FlexContract {code: "FLX-2025-014"}), (a:Agent {code: "my_agent"}), (st:ProcessStep {code: "flex_conflict"}),
      (q:Requirement {code: "slc31e"})
CREATE (x:AgentAction {sid: "act:my-001", name: "Conflict: provider and licensee share controlling owner", kind: "conflict_flag",
        summary: "Corvid Infrastructure Partners holds 72% of the licensee and 21% of the provider", outcome: "pending",
        at: "2026-12-02T10:00:00", confidence: 0.9, review_status: "pending_review"}),
       (x)-[:TAKEN_BY]->(a), (x)-[:FOR_STEP]->(st), (x)-[:ON]->(fc), (x)-[:CITES]->(q);

// Your agent opens a work item to re-inspect Pershore T2, for an inspector to pick up
MATCH (t:Transformer {name: "Pershore T2"}), (st:ProcessStep {code: "insp_inspect"})-[:PERFORMED_BY]->(:Role)<-[:HAS_ROLE]-(p:Employee)
WITH t, st, p LIMIT 1
CREATE (w:WorkItem {sid: "wi:my-001", name: "Urgent inspection Pershore T2", status: "open", opened_at: "2026-12-02T09:00:00"}),
       (w)-[:INSTANCE_OF]->(st), (w)-[:ABOUT]->(t), (w)-[:ASSIGNED_TO]->(p);

// Your agent proposes a back-feed for a new fault
MATCH (f:HVFeeder {name: "Bromyard 11 kV Hop Kiln"}), (n:NormallyOpenPoint {code: "NOP0299"})
CREATE (r:RestorationStep {sid: "rs:my-001", name: "Proposed back-feed via NOP0299", action: "close NOP0299", seq: 1, at: "2026-12-02T07:05:00"}),
       (r)-[:OPERATED]->(n);
```

Other good write-backs:

- A `GSPayment` with `status: "due"` and `OWED_TO` a customer.
- A `WorkOrder` `RAISED_FROM` a sensor channel in alarm.
- `SET` a new `conflict_check` value on a contract after review.
- A `WorkItem` about a PSR registration whose `last_verified` is old.

## Caveats

- The network, its people and its commercial parties are synthetic. Do not quote numbers as a real DNO's performance.
- Service points, meters, customers and LCTs are a roughly 1 in 70 sample. Use `customers_served`, `customers_interrupted` and `customer_minutes_lost` for totals, and count `Customer` nodes only for "which sampled customers".
- Most primaries have two 33 kV circuits and most BSPs two 132 kV circuits. A supply-path query returns one row per combination. Use `DISTINCT` or group by the node you care about.
- `health_index` is higher-is-worse (CNAIM style).
- `OWNS.share` is a fraction. Effective ownership is the product along a chain (`reduce(x = 1.0, r IN relationships(p) | x * r.share)`), summed over chains. Cross-holdings exist (Wyvern Renewables and Malvern Green Energy hold each other), so keep `OWNS` paths bounded.
- In TuringDB a single pattern can reuse the same relationship. `(f)<-[:CONNECTS]-(n)-[:CONNECTS]->(f2)` also matches `f2 = f`, so add `WHERE f2 <> f`.
