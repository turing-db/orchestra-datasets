# petrochem_ops: a chemical manufacturer, from molecules to money

Norvane Chemicals makes ethylene oxide derivatives at two plants:

- **Westhaven** in the Netherlands makes glycols.
- **Teesmouth** in the United Kingdom makes glycols, ethanolamines and surfactants.

The graph follows the whole operation from January 2025 to November 2026:

- the substances and their hazards
- the plants, units, equipment, sensors and components
- multi-tier suppliers, down to palm plantations
- every production lot, with its genealogy and laboratory results
- maintenance, alarms, incidents and environmental permits
- customers, orders, deliveries, certificates and invoices
- the company itself: its people, processes, systems and rules

**Size:** about 110k nodes and 451k edges, 72 node types and 127 edge types.

**What is real:** the substances, CAS numbers and GHS hazard statements, the chemistry routes, the regulations and standards, and the plant locations.

**What is synthetic:** the company, its people, suppliers, customers and every record.

## Schema overview

```
                     Regulation -HAS_REQUIREMENT-> Requirement -SATISFIED_BY-> Control -APPLIES_TO-> ProcessStep <-INSTANCE_OF- WorkItem -ABOUT-> (any record)
                         ^                                                                                          |
       Registration -UNDER-+   Permit -ISSUED_UNDER-+                                                     (enterprise layer, see docs/enterprise-layer.md)

Country <-IN_COUNTRY- SupplierSite -SOURCES_FROM-> SupplierSite (refinery, mill, plantation, cracker)
                          ^ HAS_SITE                  ^ SHIPPED_FROM
                       Supplier <-FROM_SUPPLIER- PurchaseOrder <-DELIVERED_UNDER- RawMaterialLot -HAS_RESULT-> LabResult
                                                                                   ^ CONSUMED
Plant -HAS_UNIT-> ProcessUnit -HAS_OPERATION-> UnitOperation <-PROCESSED_IN- Lot -CONSUMED-> IntermediateLot (ethylene oxide)
  |                                ^ PART_OF                                  |  -OF_GRADE-> ProductGrade <-HAS_GRADE- Product -HAS_RECIPE-> Recipe -USES-> Substance -HAS_HAZARD-> HazardStatement
  |  Component <-HAS_COMPONENT- Equipment -HAS_SENSOR-> Sensor <-ON_SENSOR- AlarmEvent -AFFECTED-> Lot
  |                                ^ ON_EQUIPMENT                             |  -HAS_RESULT-> LabResult -AGAINST_SPEC-> SpecLimit <-HAS_SPEC- ProductGrade
  |                            WorkOrder -FROM_PLAN-> MaintenancePlan         ^ CARRIES_LOT
  +-MAKES-> ProductGrade    Customer <-PLACED_BY- SalesOrder -HAS_LINE-> OrderLine <-FULFILS- Shipment -HAS_COA-> CertificateOfAnalysis
                               |  -IN_SEGMENT-> MarketSegment                          -DELIVERED_TO-> CustomerSite -IN_COUNTRY-> Country
                               +<-WITH_CUSTOMER- Contract     Invoice -BILLS-> Shipment    Complaint -ABOUT_SHIPMENT-> Shipment
```

## The main areas

| Area | Node types | Count |
|---|---|---|
| Chemistry and regulation of substances | `Substance`, `HazardStatement`, `Registration`, `SDS`, `LegalEntity` | 20 substances, 17 REACH registrations, 36 SDSs |
| Products | `Product`, `ProductGrade`, `SpecLimit`, `Recipe` | 5 products, 9 grades, 31 specification limits |
| Plants and assets | `Plant`, `ProcessUnit`, `UnitOperation`, `Stream`, `Equipment`, `Component`, `Sensor`, `MaintenancePlan`, `SparePart`, `FailureMode` | 2 plants, 8 units, 28 operations, 264 equipment items, 812 components |
| Supply | `Supplier`, `SupplierSite`, `Certification`, `PurchaseOrder`, `RawMaterialLot`, `DueDiligenceStatement` | 13 suppliers, 30 sites across 4 tiers, 2.1k raw material lots |
| Production and quality | `Lot` (and `IntermediateLot`), `LabResult`, `AlarmEvent`, `Deviation`, `NonConformance`, `CAPA` | 4.7k finished lots, 1.4k ethylene oxide lots, 19k lab results, 1.4k alarms |
| Maintenance and safety | `WorkOrder`, `SafetyIncident`, `ManagementOfChange` | 2.6k work orders, 91 incidents, 70 changes |
| Environment | `Permit`, `PermitCondition`, `EmissionPoint`, `EmissionReport` | 2 permits, 10 emission points, 230 monthly reports |
| Sales | `Customer`, `CustomerSite`, `MarketSegment`, `Contract`, `SalesOrder`, `OrderLine`, `Shipment`, `CertificateOfAnalysis`, `Invoice`, `Complaint`, `ExportDeclaration`, `Carrier` | 420 customers, 9.4k orders, 11.6k deliveries |
| Enterprise layer | see [the enterprise layer](../../docs/enterprise-layer.md) | 575 employees, 12 processes, 46 steps, 15 regulations, 24 controls, 15.3k work items |

Full node and edge tables with every property are at the end of this page.

## Stories planted in the data

Each story runs across many node types. Agents should be able to find them without being told where to look.

1. **Vacuum loss on the drying column, August 2026.**
   - On 10 August the vacuum pump seal on column C-425 at Westhaven leaked and the column lost vacuum for 13 hours.
   - The DEG, TEG and antifreeze MEG lots made in those days have water above the limit. They were released under concession.
   - The lots went to Tessaro Fibres, Brennmoor Resins, Kaldvik Coolants and others. Tessaro complained on 1 October.
   - The non-conformance links to an open audit finding on the lot release control (F-2025-031). The CAPA changes two SOPs.
2. **Contaminated ethylene, May 2026.**
   - A converter upset at the Halvard Rafnes cracker (tier 2 behind Halvard Olefins) put acetylene into ethylene delivered to Teesmouth.
   - EO catalyst selectivity dropped, and MEG and MEA lots went off colour.
   - Every Teesmouth product that used that EO is in the recall radius, including amines and surfactants. That radius is wider than the off-spec lots alone.
3. **EUDR gap.**
   - Riau Oleo Industries buys from a palm oil mill whose four smallholder plantations have no geolocation on file.
   - Since 30 December 2025 its fatty alcohol has had no due diligence statement. It went into ethoxylate lots shipped to EU customers.
   - An audit finding and a remediation are overdue.
4. **Triethanolamine exports.**
   - Triethanolamine is a Chemical Weapons Convention Schedule 3 chemical.
   - TEA deliveries to a Turkish distributor left Teesmouth with the end-user certificate still pending.
   - Export declarations, an external audit finding and open trade-compliance work items record this.
5. **Compressor trip, September 2026.**
   - The thrust bearing inspection on recycle gas compressor K-210 was deferred twice without approval. This is the same pattern an earlier audit found.
   - The compressor tripped on 14 September. Teesmouth made no EO-based lots for six days and flared.
   - Orders under contracts with an on-time clause were delayed, and penalties are recorded on the orders.
   - The flare exceedance is reported against the permit condition.
   - At Westhaven, a separate flare exceedance in August was notified late.

Smaller patterns:

- an MEA SDS revision that must reach every recent recipient
- customers over their credit limit
- open management-of-change reviews
- single points of failure in the tank farms

## Questions it answers

1. If the Halvard Rafnes cracker had a problem on a given day, which customers received product made from it, and in which countries?
2. Why did Tessaro's DEG fail, what happened in the plant, and who else got the same lots?
3. Which EU shipments of surfactants trace back to plantations without geolocation, and is there a due diligence statement for each?
4. Which triethanolamine exports went out without an end-user certificate, who was the account manager, and which rule was broken?
5. What did the K-210 trip cost in contract penalties, and which deferred work order caused it?
6. Who signed the release of the concession lots, and what is their management line?
7. Which safety-critical equipment has overdue work, and which audit finding already flagged that control?
8. Which customers still need the revised MEA safety data sheet?
9. Which countries appear anywhere in the supply chain of each product, down to tier 4?
10. How does order to cash run: who performs each step, with which system, SOP and controls, and which steps are marked automatable?
11. Who works with personal data: which datasets hold it, which system they live in, and which roles' steps read them?
12. Which pieces of equipment would stop the most product grades if they failed?
13. Where do the staff hours go: which steps take the most hours, breach their SLA most often and still have open work?

The Cypher for these is in [`queries.cypher`](queries.cypher). Run it with `python scripts/queries.py petrochem_ops`. Many of them follow paths of 7 to 9 hops.

## Key conventions

- Every node has `sid` (unique key, for example `lot:DEGTG-WH-2608-0252`, `equip:TM:K-210`, `customer:tessaro`) and `name`. Most have `code`.
- Dates are ISO strings (`"2026-08-10"`), timestamps are ISO date-times. Compare them as strings.
- Quantities are tonnes (`quantity`) unless the property says otherwise. Prices and amounts are euros.
- `Lot` covers finished lots. Ethylene oxide lots carry both `Lot` and `IntermediateLot`, so `MATCH (l:Lot) WHERE NOT l:IntermediateLot` gives finished goods only.
- Lot genealogy: `(:Lot)-[:CONSUMED]->(:IntermediateLot)-[:CONSUMED]->(:RawMaterialLot)`. Ethoxylates and amines also consume raw lots directly.
- `LabResult.kind` is `release` (finished lots) or `incoming` (raw materials). `status` is `pass` or `fail`.
- Supplier tiers: `(:Supplier)-[:HAS_SITE]->(:SupplierSite {tier: 1})-[:SOURCES_FROM]->(:SupplierSite {tier: 2})...`. Plantations sit at the end of the palm chains.

## Linking to the enterprise layer

The operational records are tied into the shared layer (see [the enterprise layer](../../docs/enterprise-layer.md)) in four ways:

- Every main record has `RECORDED_IN` to its dataset: lots to MES batch records, results to the LIMS, orders to the ERP.
- Work items cover order to cash, procure to pay, quality release, complaints, maintenance, management of change, incidents and trade compliance.
- `Registration`, `Permit`, `SDS`, `ExportDeclaration` and `DueDiligenceStatement` point to the `Regulation` nodes with `UNDER` or `ISSUED_UNDER`.
- `CAPA -CHANGES-> SOP`, `CAPA -RELATES_TO-> AuditFinding` and `Department -BASED_AT-> Plant` close the loop.

People run every step. Each `ProcessStep` is `PERFORMED_BY` a role, and each of the 15.3k work items is `ASSIGNED_TO` an employee, with `hours_taken`, `sla_breached` and a `status`. Steps carry an `automatable` flag that marks where the company thinks software could take over. Query 20 ranks the steps by staff hours, SLA breaches and open work.

Good places for an agent here are the repetitive steps on that list: tracing a complaint back through lot genealogy, checking a delivery for a missing end-user certificate or due diligence statement, or preparing a lot release for the person who signs it.

## Writing back

The graph has no agents in it. When your agent writes, register it first as an `Agent` node, for example `(g:Agent {code: "my_agent"})`, as shown in [building agents](../../docs/building-agents.md). Its actions are then `AgentAction` nodes linked to it. Two examples for this graph follow, assuming the agent `my_agent` is already registered.

Your agent records a complaint trace and, in the same change, opens a work item for a person to pick up:

```python
c.set_graph("petrochem_ops")
c.new_change()
c.query('MATCH (g:Agent {code: "my_agent"}), (cp:Complaint {code: "CP-2601"}), (s:ProcessStep {code: "cc_trace"}), '
        '(k:Control {code: "lot_release"}) '
        'CREATE (a:AgentAction {sid: "act:my-001", name: "Traced CP-2601", kind: "trace", '
        'summary: "Two lots from the C-425 vacuum loss", outcome: "investigation drafted", at: "2026-12-12T10:00:00", '
        'confidence: 0.9, review_status: "pending_review"})-[:TAKEN_BY]->(g), '
        '(a)-[:ON]->(cp), (a)-[:FOR_STEP]->(s), (a)-[:CITES]->(k)')
c.query('MATCH (s:ProcessStep {code: "maint_schedule"})-[:PERFORMED_BY]->(:Role)<-[:HAS_ROLE]-(p:Employee), '
        '(e:Equipment {tag: "K-210"}) WITH s, e, p LIMIT 1 '
        'CREATE (w:WorkItem {sid: "wi:my-k210-1", name: "Approve deferral of K-210 inspection", code: "WI-MY-0001", '
        'status: "open", opened_at: "2026-12-12T09:00:00"})-[:INSTANCE_OF]->(s), (w)-[:ABOUT]->(e), (w)-[:ASSIGNED_TO]->(p)')
c.query("CHANGE SUBMIT")
c.checkout("main")
```

The node and its edges are created in one statement, so the change needs no `COMMIT` and adds a single commit to the graph. Put everything one run of your agent writes into one change like this, rather than one change per action (see [building agents](../../docs/building-agents.md#keep-the-history-small)).

## Full schema

The first label of each node is shown; `IntermediateLot` is a second label on ethylene oxide lots.

| Label | Count | Properties (type, example) |
|---|---:|---|
| `LabResult` | 19,107 | `kind` string (incoming), `name` string (Acetylene 1), `parameter` string (Acetylene), `status` string (pass), `tested_on` string (2025-01-02), `unit` string (ppm), `value` float (0.828) |
| `WorkItem` | 15,270 | `closed_at` string (2026-05-07T13:05:13), `code` string (WI-0000001), `hours_taken` float (6.09), `name` string (Raise requisition from plan for RM-...), `opened_at` string (2026-05-07T07:00:00), `sla_breached` bool (false), `status` string (done) |
| `OrderLine` | 11,962 | `name` string (SO-100001/1), `quantity` float (21.0), `requested_on` string (2025-02-04), `unit_price` float (1546.341667960107) |
| `Shipment` | 11,600 | `code` string (DL-800001), `late` bool (false), `name` string (DL-800001), `quantity` float (21.0), `shipped_on` string (2025-01-28) |
| `CertificateOfAnalysis` | 11,600 | `code` string (COA-800001), `issued_on` string (2025-01-28), `name` string (CoA DL-800001) |
| `Invoice` | 11,600 | `amount` float (34448.8), `code` string (INV-900001), `issued_on` string (2025-01-28), `name` string (INV-900001), `status` string (paid) |
| `SalesOrder` | 9,433 | `code` string (SO-100001), `incoterm` string (DDP), `name` string (SO-100001), `ordered_on` string (2025-01-21), `otif_penalty_eur` float (5000.0), `status` string (delivered) |
| `Lot` | 6,069 | `code` string (EO-WH-20250101), `concession` bool (true), `grade` string (EO intermediate), `name` string (EO-WH-20250101), `produced_on` string (2025-01-01), `quantity` float (673.7), `selectivity` float (87.51), `status` string (consumed) |
| `WorkOrder` | 2,599 | `code` string (WO-700001), `deferral_reason` string (Production priority, no reliability...), `deferred` bool (false), `kind` string (preventive), `name` string (Inspect R-110), `planned_on` string (2025-04-02), `status` string (done) |
| `RawMaterialLot` | 2,134 | `code` string (RM-00001), `contaminated` bool (false), `name` string (ETHYLENE-WH-00001), `quantity` float (1434.11), `received_on` string (2025-01-02), `status` string (consumed) |
| `ExportDeclaration` | 1,548 | `code` string (EXD-800001), `declared_on` string (2025-01-28), `destination` string (MA), `enduser_certificate` string (received), `name` string (Schedule 3 export DL-800001) |
| `AlarmEvent` | 1,402 | `cause` string (Vacuum pump seal leak, standby pump...), `code` string (AL-WH-260810-01), `ended_at` string (2026-08-11T03:05:00), `name` string (Loss of vacuum on drying column C-425), `peak` float (0.52), `priority` string (high), `report` string (We lost vacuum on C-425 at 14:20, t...), `started_at` string (2026-08-10T14:20:00) |
| `Component` | 812 | `kind` string (shell), `name` string (Shell of R-110) |
| `Employee` | 575 | `code` string (E00002), `email` string (xavier.haddad.00002@norvane.example), `name` string (Xavier Haddad), `start_date` string (2014-04-20) |
| `CustomerSite` | 567 | `country` string (IT), `name` string (Tessaro Fibres site 1) |
| `Sensor` | 423 | `limit_high` float (270.0), `limit_low` float (230.0), `name` string (Temperature on R-110), `setpoint` float (250.0), `tag` string (TI-1100), `unit` string (°C), `variable` string (temperature) |
| `Customer` | 420 | `code` string (C-20000), `country` string (IT), `credit_limit` float (6000000.0), `name` string (Tessaro Fibres), `payment_terms` string (60 days), `since` string (2009-11-03), `size` string (key) |
| `PurchaseOrder` | 322 | `code` string (PO-450001), `name` string (PO-450001), `ordered_on` string (2024-12-22), `status` string (closed), `unit_price` float (900.2957448626337) |
| `Deviation` | 282 | `code` string (DEV-26001), `name` string (Water above limit after vacuum loss...), `raised_on` string (2026-08-10), `severity` string (major), `status` string (open), `text` string (Water above limit after vacuum loss...) |
| `Equipment` | 264 | `criticality` string (A), `installed` string (1991), `kind` string (reactor), `name` string (Reactor R-110), `safety_critical` bool (true), `tag` string (R-110) |
| `MaintenancePlan` | 253 | `code` string (MP-WH-R-110), `interval_days` int (180), `name` string (Inspection plan for R-110), `task` string (Lubrication and alignment) |
| `EmissionReport` | 230 | `code` string (ER-WH-FLARE-2025-01), `exceedance` bool (false), `limit_value` float (2.0), `measured` float (1.08), `month` string (2025-01), `name` string (Ground flare 2025-01), `notified_late` bool (false), `submitted_on` string (2025-01-11) |
| `Complaint` | 175 | `code` string (CP-2601), `name` string (Hazy diethylene glycol, water 0.11 ...), `received_on` string (2026-10-01), `status` string (open), `text` string (Hazy diethylene glycol, water 0.11 ...) |
| `SparePart` | 120 | `code` string (SP-10000), `lead_time_days` int (14), `name` string (Gasket kit type 1), `stock` int (0) |
| `SafetyIncident` | 91 | `code` string (INC-TM-0000), `name` string (Relief valve lifted), `occurred_on` string (2026-07-04), `pse_tier` string (Tier 3), `status` string (closed) |
| `Contract` | 76 | `annual_volume_t` float (34958.0), `code` string (SA-20000), `end` string (2027-12-31), `name` string (Supply agreement Tessaro Fibres), `otif_clause` bool (true), `penalty_eur` float (5000.0), `start` string (2025-01-01) |
| `ManagementOfChange` | 70 | `code` string (MOC-2025-000), `name` string (Change tank service on TV-214), `raised_on` string (2026-01-01), `status` string (in review) |
| `Role` | 56 | `code` string (ceo), `level` int (0), `name` string (Chief executive officer) |
| `Team` | 46 | `code` string (ops_wh_t0), `name` string (Westhaven shift A) |
| `ProcessStep` | 46 | `automatable` bool (true), `code` string (o2c_entry), `name` string (Enter sales order), `seq` int (1), `sla_hours` float (4.0) |
| `SDS` | 36 | `code` string (SDS-MEG_FG-EU-EN), `jurisdiction` string (EU), `language` string (en), `name` string (SDS MEG fibre grade (EU, en)), `revised_on` string (2025-06-02), `version` string (4.1) |
| `SpecLimit` | 31 | `limit_high` float (0.05), `limit_low` float (99.9), `method` string (Gas chromatography), `name` string (MEG fibre grade Purity), `parameter` string (Purity), `unit` string (wt %) |
| `SupplierSite` | 30 | `country` string (NO), `deforestation_risk` string (low), `geolocation_on_file` bool (true), `incident` string (Acetylene converter upset, May 2026), `kind` string (steam cracker), `lat` float (5.2239), `lon` float (116.5144), `name` string (Halvard Rafnes cracker), `tier` int (1) |
| `UnitOperation` | 28 | `code` string (WH-EO-reaction), `kind` string (reaction), `name` string (Westhaven eo reaction), `pressure_bar` float (20.0), `temperature_c` float (250.0) |
| `Certification` | 27 | `name` string (ISO 9001 Halvard Olefins), `standard` string (ISO 9001), `valid_to` string (2026-01-14) |
| `Country` | 26 | `code` string (NL), `eu_member` bool (true), `name` string (Netherlands), `region` string (Europe) |
| `Requirement` | 24 | `code` string (reach_reg), `name` string (Registration of substances above 1 t/y), `text` string (Each substance manufactured or impo...) |
| `Control` | 24 | `automated` bool (false), `code` string (reg_tracking), `effectiveness` string (effective), `frequency` string (monthly), `kind` string (preventive), `name` string (Registration and tonnage register p...) |
| `Stream` | 24 | `code` string (S-WH-120), `flow_t_h` float (2.2), `name` string (reaction to absorption), `temperature_c` float (40.0) |
| `DueDiligenceStatement` | 23 | `code` string (DDS-NL-2026919), `filed_on` string (2026-01-07), `name` string (EUDR DDS 1919), `status` string (filed) |
| `SOP` | 22 | `code` string (SOP-OPS-001), `instructions` list (["Review open alarms, bypassed trip...), `name` string (Shift handover), `summary` string (How shifts hand over the plant state.), `version` string (3.2) |
| `HazardStatement` | 22 | `code` string (H220), `name` string (H220 Extremely flammable gas), `text` string (Extremely flammable gas) |
| `Substance` | 20 | `cas` string (74-85-1), `cwc_schedule` int (3), `formula` string (C2H4), `kind` string (feedstock), `name` string (Ethylene), `palm_derived` bool (false) |
| `Registration` | 17 | `code` string (01-2152048651), `name` string (EU REACH EO), `status` string (active), `tonnage_band` string (100000-1000000 t) |
| `Department` | 15 | `code` string (ops_wh), `name` string (Westhaven operations) |
| `Dataset` | 15 | `classification` string (confidential), `code` string (sales_orders), `contains_pii` bool (false), `name` string (Sales orders and deliveries), `record_labels` list (["SalesOrder", "OrderLine", "Shipme...), `retention_years` int (10) |
| `Regulation` | 15 | `authority` string (ECHA), `code` string (eu_reach), `jurisdiction` string (EU), `kind` string (regulation), `name` string (REACH Regulation (EC) No 1907/2006) |
| `FailureMode` | 13 | `code` string (FM-00), `name` string (No failure found) |
| `Supplier` | 13 | `approved` bool (true), `code` string (V-3000), `country` string (NO), `name` string (Halvard Olefins), `risk_tier` string (standard) |
| `BusinessProcess` | 12 | `category` string (core), `code` string (o2c), `name` string (Order to cash) |
| `Risk` | 12 | `category` string (process safety), `code` string (r_lopc), `impact` int (5), `likelihood` int (2), `name` string (Loss of containment of ethylene oxide), `rating` int (10) |
| `System` | 11 | `code` string (erp), `criticality` string (high), `kind` string (ERP), `name` string (SAP S/4HANA), `vendor` string (SAP) |
| `EmissionPoint` | 10 | `code` string (EM-WH-FLARE), `metric` string (smoke-free hours), `name` string (Westhaven ground flare) |
| `PermitCondition` | 10 | `code` string (WH-COND-FLARE), `limit_value` float (2.0), `metric` string (smoke-free hours), `name` string (Ground flare limit 2 smoke-free hours), `notify_within_hours` int (24) |
| `MarketSegment` | 10 | `code` string (polyester), `name` string (Polyester fibre and PET resin) |
| `Policy` | 9 | `code` string (pol_quality), `name` string (Quality policy), `version` string (1.0) |
| `ProductGrade` | 9 | `code` string (MEG-FG), `dangerous_goods` bool (false), `list_price_eur_t` float (610.0), `name` string (MEG fibre grade), `un_number` string (UN2491) |
| `KPI` | 8 | `actual` float (91.4), `code` string (otif), `direction` string (higher_is_better), `name` string (On time in full), `target` float (95.0), `unit` string (%) |
| `ProcessUnit` | 8 | `code` string (WH-EO), `name` string (Westhaven EO unit) |
| `Carrier` | 7 | `adr_certified` bool (true), `mode` string (barge), `name` string (Rijnvaart Tankers) |
| `AuditFinding` | 6 | `code` string (F-2025-031), `name` string (Three lots released under concessio...), `severity` string (high), `status` string (open), `text` string (Three lots released under concessio...) |
| `RemediationAction` | 6 | `code` string (REM-F-2025-031), `due` string (2026-03-31), `name` string (Make the concession signature a har...), `status` string (overdue) |
| `Recipe` | 6 | `code` string (RC-MEG-01), `name` string (Monoethylene glycol recipe), `revision` int (3) |
| `BusinessUnit` | 5 | `code` string (manufacturing), `name` string (Manufacturing) |
| `Audit` | 5 | `auditor` string (Internal audit), `code` string (IA-2025-03), `date` string (2025-09-18), `name` string (Lot release and concessions, Westhaven) |
| `Product` | 5 | `code` string (MEG), `name` string (Monoethylene glycol) |
| `LegalEntity` | 2 | `code` string (NL-NCBV), `country` string (NL), `name` string (Norvane Chemicals B.V.) |
| `Plant` | 2 | `code` string (WH), `country` string (NL), `lat` float (51.951), `lon` float (4.106), `name` string (Norvane Westhaven glycol plant), `seveso_tier` string (upper) |
| `Permit` | 2 | `authority` string (DCMR), `code` string (EP-WH-2019-02), `issued_on` string (2019-04-01), `name` string (Environmental permit Westhaven) |
| `NonConformance` | 2 | `code` string (NC-2026-014), `name` string (Low EO selectivity from contaminate...), `raised_on` string (2026-05-23), `root_cause` string (Acetylene in ethylene from Halvard ...), `status` string (closed) |
| `CAPA` | 2 | `code` string (CAPA-2026-009), `due` string (2026-07-31), `name` string (Add acetylene check per ethylene re...), `status` string (effective) |
| `Enterprise` | 1 | `code` string (norvane), `founded` int (1987), `hq_country` string (NL), `industry` string (Ethylene oxide derivatives), `name` string (Norvane Chemicals) |

| Edge | From | To | Count | Properties |
|---|---|---|---:|---|
| `ABOUT` | `WorkItem` | `AlarmEvent` | 8 |  |
| `ABOUT` | `WorkItem` | `Complaint` | 240 |  |
| `ABOUT` | `WorkItem` | `ExportDeclaration` | 10 |  |
| `ABOUT` | `WorkItem` | `Lot` | 3,741 |  |
| `ABOUT` | `WorkItem` | `ManagementOfChange` | 96 |  |
| `ABOUT` | `WorkItem` | `RawMaterialLot` | 1,363 |  |
| `ABOUT` | `WorkItem` | `SalesOrder` | 8,165 |  |
| `ABOUT` | `WorkItem` | `SupplierSite` | 16 |  |
| `ABOUT` | `WorkItem` | `WorkOrder` | 1,631 |  |
| `ABOUT_SHIPMENT` | `Complaint` | `Shipment` | 175 |  |
| `ADDRESSES` | `CAPA` | `NonConformance` | 2 |  |
| `ADDRESSES` | `RemediationAction` | `AuditFinding` | 6 |  |
| `AFFECTED` | `AlarmEvent` | `Lot` | 3 |  |
| `AGAINST` | `AuditFinding` | `Control` | 6 |  |
| `AGAINST_CONDITION` | `EmissionReport` | `PermitCondition` | 230 |  |
| `AGAINST_SPEC` | `LabResult` | `SpecLimit` | 18,015 |  |
| `APPLIES_TO` | `Control` | `ProcessStep` | 31 |  |
| `ASSIGNED_TO` | `CAPA` | `Employee` | 2 |  |
| `ASSIGNED_TO` | `RemediationAction` | `Employee` | 6 |  |
| `ASSIGNED_TO` | `WorkItem` | `Employee` | 15,270 |  |
| `ASSIGNED_TO` | `WorkOrder` | `Employee` | 2,597 |  |
| `AT_OPERATION` | `SafetyIncident` | `UnitOperation` | 91 |  |
| `AT_UNIT` | `EmissionPoint` | `ProcessUnit` | 10 |  |
| `BASED_AT` | `Department` | `Plant` | 2 |  |
| `BILLS` | `Invoice` | `Shipment` | 11,600 |  |
| `BY_CARRIER` | `Shipment` | `Carrier` | 11,600 |  |
| `CARRIES` | `Stream` | `Substance` | 4 |  |
| `CARRIES_LOT` | `Shipment` | `Lot` | 13,320 |  |
| `CAUSED_BY` | `AlarmEvent` | `WorkOrder` | 1 |  |
| `CAUSED_BY` | `Deviation` | `AlarmEvent` | 3 |  |
| `CAUSED_BY` | `Deviation` | `Lot` | 22 |  |
| `CHANGES` | `CAPA` | `SOP` | 3 |  |
| `CHANGES` | `ManagementOfChange` | `Equipment` | 70 |  |
| `CONSUMED` | `Lot` | `Lot` | 9,342 |  |
| `CONSUMED` | `Lot` | `RawMaterialLot` | 7,683 |  |
| `COVERS` | `DueDiligenceStatement` | `RawMaterialLot` | 23 |  |
| `COVERS` | `Permit` | `Plant` | 2 |  |
| `COVERS_GRADE` | `Contract` | `ProductGrade` | 173 |  |
| `DEFINED_IN` | `Control` | `Policy` | 24 |  |
| `DELAYED_BY` | `SalesOrder` | `AlarmEvent` | 51 |  |
| `DELIVERED_TO` | `Shipment` | `CustomerSite` | 11,600 |  |
| `DELIVERED_UNDER` | `RawMaterialLot` | `PurchaseOrder` | 2,134 |  |
| `FAILURE_MODE` | `WorkOrder` | `FailureMode` | 2,596 |  |
| `FOLLOWS` | `ProcessStep` | `SOP` | 40 |  |
| `FOLLOWS_RECIPE` | `Lot` | `Recipe` | 6,069 |  |
| `FOR_EQUIPMENT` | `MaintenancePlan` | `Equipment` | 253 |  |
| `FOR_GRADE` | `OrderLine` | `ProductGrade` | 11,962 |  |
| `FOR_LOT` | `CertificateOfAnalysis` | `Lot` | 11,600 |  |
| `FOR_PLANT` | `PurchaseOrder` | `Plant` | 322 |  |
| `FOR_POINT` | `EmissionReport` | `EmissionPoint` | 230 |  |
| `FOR_SHIPMENT` | `ExportDeclaration` | `Shipment` | 1,548 |  |
| `FOR_SUBSTANCE` | `PurchaseOrder` | `Substance` | 322 |  |
| `FOR_SUBSTANCE` | `Registration` | `Substance` | 17 |  |
| `FROM_CUSTOMER` | `Complaint` | `Customer` | 175 |  |
| `FROM_PLAN` | `WorkOrder` | `MaintenancePlan` | 2,310 |  |
| `FROM_SUPPLIER` | `PurchaseOrder` | `Supplier` | 322 |  |
| `FULFILS` | `Shipment` | `OrderLine` | 11,600 |  |
| `HANDS_OFF_TO` | `BusinessProcess` | `BusinessProcess` | 4 |  |
| `HAS_COA` | `Shipment` | `CertificateOfAnalysis` | 11,600 |  |
| `HAS_COMPONENT` | `Equipment` | `Component` | 812 |  |
| `HAS_CONDITION` | `Permit` | `PermitCondition` | 10 |  |
| `HAS_DEPARTMENT` | `BusinessUnit` | `Department` | 15 |  |
| `HAS_GRADE` | `Product` | `ProductGrade` | 9 |  |
| `HAS_HAZARD` | `Substance` | `HazardStatement` | 53 |  |
| `HAS_LINE` | `SalesOrder` | `OrderLine` | 11,962 |  |
| `HAS_OPERATION` | `ProcessUnit` | `UnitOperation` | 28 |  |
| `HAS_RECIPE` | `Product` | `Recipe` | 5 |  |
| `HAS_REQUIREMENT` | `Regulation` | `Requirement` | 24 |  |
| `HAS_RESULT` | `Lot` | `LabResult` | 18,015 |  |
| `HAS_RESULT` | `RawMaterialLot` | `LabResult` | 1,092 |  |
| `HAS_ROLE` | `Employee` | `Role` | 575 |  |
| `HAS_SDS` | `ProductGrade` | `SDS` | 36 |  |
| `HAS_SENSOR` | `Equipment` | `Sensor` | 423 |  |
| `HAS_SITE` | `Customer` | `CustomerSite` | 567 |  |
| `HAS_SITE` | `Supplier` | `SupplierSite` | 13 |  |
| `HAS_SPEC` | `ProductGrade` | `SpecLimit` | 31 |  |
| `HAS_STEP` | `BusinessProcess` | `ProcessStep` | 46 |  |
| `HAS_TEAM` | `Department` | `Team` | 46 |  |
| `HAS_UNIT` | `Enterprise` | `BusinessUnit` | 5 |  |
| `HAS_UNIT` | `Plant` | `ProcessUnit` | 8 |  |
| `HELD_BY` | `Permit` | `LegalEntity` | 2 |  |
| `HELD_BY` | `Registration` | `LegalEntity` | 17 |  |
| `HOLDS` | `System` | `Dataset` | 15 |  |
| `HOLDS_CERT` | `Supplier` | `Certification` | 27 |  |
| `IMPLEMENTS` | `Policy` | `Regulation` | 18 |  |
| `IMPLEMENTS` | `SOP` | `Policy` | 22 |  |
| `INPUT_TO` | `Stream` | `UnitOperation` | 24 |  |
| `INSTANCE_OF` | `WorkItem` | `ProcessStep` | 15,270 |  |
| `INTEGRATES_WITH` | `System` | `System` | 17 |  |
| `IN_COUNTRY` | `Customer` | `Country` | 420 |  |
| `IN_COUNTRY` | `CustomerSite` | `Country` | 567 |  |
| `IN_COUNTRY` | `Plant` | `Country` | 2 |  |
| `IN_COUNTRY` | `Supplier` | `Country` | 13 |  |
| `IN_COUNTRY` | `SupplierSite` | `Country` | 30 |  |
| `IN_DEPARTMENT` | `Role` | `Department` | 50 |  |
| `IN_SEGMENT` | `Customer` | `MarketSegment` | 420 |  |
| `ISSUED_UNDER` | `Permit` | `Regulation` | 2 |  |
| `IS_SUBSTANCE` | `ProductGrade` | `Substance` | 9 |  |
| `LED_TO` | `SafetyIncident` | `EmissionReport` | 1 |  |
| `LIMITS` | `PermitCondition` | `EmissionPoint` | 10 |  |
| `MADE_AT` | `Lot` | `Plant` | 6,069 |  |
| `MAKES` | `Plant` | `ProductGrade` | 11 |  |
| `MAKES` | `Recipe` | `Substance` | 1 |  |
| `MANAGED_BY` | `Customer` | `Employee` | 420 |  |
| `MEASURES` | `KPI` | `BusinessProcess` | 8 |  |
| `MEMBER_OF` | `Employee` | `Team` | 569 |  |
| `MITIGATED_BY` | `Risk` | `Control` | 23 |  |
| `MONITORED_BY` | `EmissionPoint` | `Sensor` | 10 |  |
| `NEXT` | `ProcessStep` | `ProcessStep` | 34 |  |
| `NEXT` | `WorkItem` | `WorkItem` | 11,998 |  |
| `OF_GRADE` | `Lot` | `ProductGrade` | 4,677 |  |
| `OF_SUBSTANCE` | `Lot` | `Substance` | 1,392 |  |
| `OF_SUBSTANCE` | `RawMaterialLot` | `Substance` | 2,134 |  |
| `ON_COMPONENT` | `WorkOrder` | `Component` | 288 |  |
| `ON_EQUIPMENT` | `WorkOrder` | `Equipment` | 2,599 |  |
| `ON_LOT` | `Deviation` | `Lot` | 282 |  |
| `ON_SENSOR` | `AlarmEvent` | `Sensor` | 1,402 |  |
| `OPERATED_BY` | `Plant` | `LegalEntity` | 2 |  |
| `OUTPUTS` | `UnitOperation` | `Stream` | 24 |  |
| `OWNED_BY` | `BusinessProcess` | `Role` | 12 |  |
| `OWNED_BY` | `Control` | `Role` | 24 |  |
| `OWNED_BY` | `Deviation` | `Employee` | 282 |  |
| `OWNED_BY` | `Policy` | `Role` | 9 |  |
| `OWNED_BY` | `Risk` | `Role` | 12 |  |
| `OWNED_BY` | `SOP` | `Role` | 22 |  |
| `OWNED_BY` | `System` | `Department` | 11 |  |
| `PART_OF` | `Equipment` | `UnitOperation` | 264 |  |
| `PART_OF` | `LegalEntity` | `Enterprise` | 2 |  |
| `PERFORMED_BY` | `ProcessStep` | `Role` | 46 |  |
| `PLACED_BY` | `PurchaseOrder` | `Employee` | 322 |  |
| `PLACED_BY` | `SalesOrder` | `Customer` | 9,433 |  |
| `PROCESSED_IN` | `Lot` | `UnitOperation` | 27,254 |  |
| `RAISED_BY` | `ManagementOfChange` | `Employee` | 70 |  |
| `RAISED_FROM` | `NonConformance` | `Complaint` | 9 |  |
| `RAISED_FROM` | `NonConformance` | `Deviation` | 25 |  |
| `RAISED_IN` | `AuditFinding` | `Audit` | 6 |  |
| `READS` | `ProcessStep` | `Dataset` | 51 |  |
| `RECEIVED_AT` | `RawMaterialLot` | `Plant` | 2,134 |  |
| `RECORDED_IN` | `AlarmEvent` | `Dataset` | 1,402 |  |
| `RECORDED_IN` | `CAPA` | `Dataset` | 2 |  |
| `RECORDED_IN` | `CertificateOfAnalysis` | `Dataset` | 11,600 |  |
| `RECORDED_IN` | `Certification` | `Dataset` | 27 |  |
| `RECORDED_IN` | `Complaint` | `Dataset` | 175 |  |
| `RECORDED_IN` | `Contract` | `Dataset` | 76 |  |
| `RECORDED_IN` | `Customer` | `Dataset` | 840 |  |
| `RECORDED_IN` | `Deviation` | `Dataset` | 282 |  |
| `RECORDED_IN` | `DueDiligenceStatement` | `Dataset` | 23 |  |
| `RECORDED_IN` | `EmissionReport` | `Dataset` | 230 |  |
| `RECORDED_IN` | `Equipment` | `Dataset` | 253 |  |
| `RECORDED_IN` | `ExportDeclaration` | `Dataset` | 1,548 |  |
| `RECORDED_IN` | `Invoice` | `Dataset` | 11,600 |  |
| `RECORDED_IN` | `LabResult` | `Dataset` | 19,107 |  |
| `RECORDED_IN` | `Lot` | `Dataset` | 6,069 |  |
| `RECORDED_IN` | `MaintenancePlan` | `Dataset` | 253 |  |
| `RECORDED_IN` | `ManagementOfChange` | `Dataset` | 70 |  |
| `RECORDED_IN` | `NonConformance` | `Dataset` | 2 |  |
| `RECORDED_IN` | `Permit` | `Dataset` | 2 |  |
| `RECORDED_IN` | `PurchaseOrder` | `Dataset` | 322 |  |
| `RECORDED_IN` | `RawMaterialLot` | `Dataset` | 2,134 |  |
| `RECORDED_IN` | `Registration` | `Dataset` | 17 |  |
| `RECORDED_IN` | `SDS` | `Dataset` | 36 |  |
| `RECORDED_IN` | `SafetyIncident` | `Dataset` | 91 |  |
| `RECORDED_IN` | `SalesOrder` | `Dataset` | 9,433 |  |
| `RECORDED_IN` | `Sensor` | `Dataset` | 413 |  |
| `RECORDED_IN` | `Shipment` | `Dataset` | 11,600 |  |
| `RECORDED_IN` | `Supplier` | `Dataset` | 13 |  |
| `RECORDED_IN` | `WorkOrder` | `Dataset` | 2,597 |  |
| `RELATES_TO` | `CAPA` | `AuditFinding` | 1 |  |
| `REPORTED_BY` | `AlarmEvent` | `Employee` | 2 |  |
| `REPORTS_TO` | `Employee` | `Employee` | 574 |  |
| `REPORTS_TO_ROLE` | `Role` | `Role` | 55 |  |
| `RESOLVED_BY` | `AlarmEvent` | `WorkOrder` | 2 |  |
| `ROOT_CAUSE_AT` | `NonConformance` | `SupplierSite` | 1 |  |
| `SATISFIED_BY` | `Requirement` | `Control` | 38 |  |
| `SHIPPED_FROM` | `RawMaterialLot` | `SupplierSite` | 2,134 |  |
| `SHIPPED_FROM` | `Shipment` | `Plant` | 11,600 |  |
| `SHIP_TO` | `OrderLine` | `CustomerSite` | 11,962 |  |
| `SOURCES_FROM` | `SupplierSite` | `SupplierSite` | 17 |  |
| `STORED_IN` | `Lot` | `Equipment` | 4,677 |  |
| `SUPPLIES` | `Supplier` | `Substance` | 13 |  |
| `TESTED` | `Audit` | `Control` | 12 |  |
| `TESTED_BY` | `LabResult` | `Employee` | 5,769 |  |
| `THREATENS` | `Risk` | `BusinessProcess` | 19 |  |
| `TO_CUSTOMER` | `Invoice` | `Customer` | 11,600 |  |
| `TRACED_TO` | `Complaint` | `AlarmEvent` | 6 |  |
| `TRACES_TO` | `DueDiligenceStatement` | `SupplierSite` | 138 |  |
| `TRIGGERED_BY` | `SafetyIncident` | `AlarmEvent` | 1 |  |
| `UNDER` | `DueDiligenceStatement` | `Regulation` | 23 |  |
| `UNDER` | `ExportDeclaration` | `Regulation` | 1,548 |  |
| `UNDER` | `Registration` | `Regulation` | 17 |  |
| `UNDER` | `SDS` | `Regulation` | 36 |  |
| `UNDER_CONTRACT` | `SalesOrder` | `Contract` | 5,903 |  |
| `USES` | `Recipe` | `Substance` | 16 | kg_per_t |
| `USES_PART` | `WorkOrder` | `SparePart` | 288 |  |
| `USES_SYSTEM` | `ProcessStep` | `System` | 46 |  |
| `WITH_CUSTOMER` | `Contract` | `Customer` | 76 |  |
| `WITH_SDS` | `Shipment` | `SDS` | 11,600 |  |
| `WRITES` | `ProcessStep` | `Dataset` | 42 |  |
