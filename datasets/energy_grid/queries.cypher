// 1. The network from each grid supply point down (4 hops)
// How many bulk supply points and primaries hang off each GSP, and how many customers they serve.
MATCH (p:PrimarySubstation)-[:FED_FROM]->(:Circuit33kV)-[:FED_FROM]->(b:BulkSupplyPoint)-[:FED_FROM]->(:Circuit132kV)-[:FED_FROM]->(gsp:GridSupplyPoint)
WITH DISTINCT gsp, b, p
RETURN gsp.name AS gsp, count(DISTINCT b) AS bsps, count(p) AS primaries, sum(p.customers_served) AS customers
ORDER BY customers DESC;

// 2. Most constrained primary substations (2 hops)
// Peak utilisation over 24 months against firm capacity, and the flexibility contracted in each zone.
MATCH (p:PrimarySubstation)
WHERE p.peak_utilisation_pct > 95
OPTIONAL MATCH (fc:FlexContract)-[:FOR_ZONE]->(p)
RETURN p.name AS primary, p.firm_capacity_mw AS firm_mw, p.peak_utilisation_pct AS peak_util_pct,
       p.headroom_mw AS headroom_mw, count(fc) AS flex_contracts, sum(fc.capacity) AS flex_mw
ORDER BY peak_util_pct DESC
LIMIT 10;

// 3. Worst-served 11 kV feeders (3 hops)
// Customer minutes lost over Dec 2024 to Nov 2026, unplanned outages only.
MATCH (o:UnplannedOutage)-[:INTERRUPTED]->(f:HVFeeder)-[:FED_FROM]->(p:PrimarySubstation)
RETURN f.name AS feeder, p.name AS primary, count(o) AS outages, sum(o.customer_minutes_lost) AS cml,
       f.customers_served AS customers
ORDER BY cml DESC
LIMIT 10;

// 4. Upstream supply path: a medically dependent customer in Bromyard back to the grid (11 hops)
// Customer -> service point -> LV feeder -> secondary -> 11 kV feeder -> primary -> 33 kV circuit -> BSP -> 132 kV circuit -> GSP.
// Several rows per customer = alternative paths through the second 33 kV and 132 kV circuits.
MATCH (n:PSRNeed {code: "medical_dependent"})<-[:NEEDS]-(:PSRRegistration)<-[:HAS_PSR]-(cu:Customer)
      -[:SUPPLIED_VIA]->(sp:ServicePoint)-[:FED_FROM]->(lv:LVFeeder)-[:FED_FROM]->(s:SecondarySubstation)
      -[:FED_FROM]->(f:HVFeeder)-[:FED_FROM]->(p:PrimarySubstation {name: "Bromyard primary"})
      -[:FED_FROM]->(c33:Circuit33kV)-[:FED_FROM]->(b:BulkSupplyPoint)-[:FED_FROM]->(c132:Circuit132kV)-[:FED_FROM]->(gsp:GridSupplyPoint)
RETURN cu.name AS customer, s.name AS secondary, f.name AS feeder, c33.name AS circuit_33kv, b.name AS bsp, c132.name AS circuit_132kv, gsp.name AS gsp
LIMIT 8;

// 5. Single points of failure at 33 kV (4 hops)
// Primaries fed by only one 33 kV circuit: if that circuit fails, everything below it goes off.
MATCH (c:Circuit33kV)<-[:FED_FROM]-(p:PrimarySubstation)
WHERE NOT EXISTS { MATCH (p)-[:FED_FROM]->(c2:Circuit33kV) WHERE c2 <> c }
MATCH (p)<-[:FED_FROM]-(f:HVFeeder)<-[:FED_FROM]-(s:SecondarySubstation)
RETURN c.name AS circuit, p.name AS primary, count(DISTINCT f) AS feeders, count(s) AS secondaries, sum(s.customers_served) AS customers
ORDER BY customers DESC
LIMIT 10;

// 6. Blast radius of one 33 kV cable section, down to vulnerable customers (10 hops)
// Section -> circuit -> primary -> feeders -> secondaries -> LV -> service points -> customers -> PSR needs.
MATCH (seg:CableSegment {name: "Leominster - Bromyard 33 kV circuit 1 section 2"})<-[:HAS_SEGMENT]-(:Circuit33kV)
      <-[:FED_FROM]-(p:PrimarySubstation)<-[:FED_FROM]-(f:HVFeeder)<-[:FED_FROM]-(s:SecondarySubstation)
      <-[:FED_FROM]-(:LVFeeder)<-[:FED_FROM]-(:ServicePoint)<-[:SUPPLIED_VIA]-(cu:Customer)-[:HAS_PSR]->(:PSRRegistration)-[:NEEDS]->(n:PSRNeed)
RETURN n.name AS need, count(DISTINCT cu) AS sampled_customers, count(DISTINCT f) AS feeders, collect(DISTINCT f.name)[0..3] AS example_feeders
ORDER BY sampled_customers DESC;

// 7. Back-feed alternatives for every Bromyard feeder (7 hops)
// Feeder <- normally-open point -> neighbouring feeder -> its primary -> 33 kV -> BSP. Headroom says whether the neighbour can carry the load.
// A feeder with no row beyond itself is radial: no alternative supply.
MATCH (p:PrimarySubstation {name: "Bromyard primary"})<-[:FED_FROM]-(f:HVFeeder)
OPTIONAL MATCH (f)<-[:CONNECTS]-(n:NormallyOpenPoint)-[:CONNECTS]->(f2:HVFeeder)-[:FED_FROM]->(p2:PrimarySubstation)-[:FED_FROM]->(:Circuit33kV)-[:FED_FROM]->(b:BulkSupplyPoint)
WHERE f2 <> f
RETURN DISTINCT f.name AS feeder, f.customers_served AS customers, n.code AS nop, n.remote_controlled AS remote,
       f2.name AS alternative_feeder, p2.name AS alternative_primary, p2.headroom_mw AS headroom_mw, b.name AS via_bsp
ORDER BY feeder;

// 8. Root cause of the Bromyard loss of supply (6 hops)
// The failed section's condition history and alarms, and the planned outage that had taken the second circuit away.
MATCH (o:Outage {code: "INC-2026-00114"})<-[:CAUSED]-(f:Fault)-[:ON_ASSET]->(seg:CableSegment)<-[:HAS_SEGMENT]-(c1:Circuit33kV)
      <-[:FED_FROM]-(p:PrimarySubstation)-[:FED_FROM]->(c2:Circuit33kV)<-[:INTERRUPTED]-(po:PlannedOutage)
MATCH (f)-[:PRECEDED_BY_ALARM]->(ch:SensorChannel)
MATCH (h:HealthIndexScore)-[:FOR_ASSET]->(seg)
OPTIONAL MATCH (w:WorkOrder)-[:FOR_ASSET]->(seg)
RETURN seg.name AS failed_section, seg.construction AS construction, seg.year_installed AS installed,
       collect(DISTINCT h.quarter + " " + h.hi_band) AS health, ch.last_value AS pd_pc, ch.alarm_since AS pd_alarm_since,
       collect(DISTINCT w.code + " " + w.kind + " " + w.status) AS work_orders,
       c2.name AS other_circuit, po.code AS planned_outage, po.n1_check AS n1_check;

// 9. Bromyard consequences: Guaranteed Standards, PSR and IIS (5 hops)
// Sampled customers owed GS2 payments, how many are on the Priority Services Register, and the IIS cost of the event.
MATCH (iis:IISImpact)-[:FOR_OUTAGE]->(o:Outage {code: "INC-2026-00114"})<-[:FOR_OUTAGE]-(gs:GSPayment)-[:OWED_TO]->(cu:Customer)
OPTIONAL MATCH (cu)-[:HAS_PSR]->(r:PSRRegistration)
RETURN o.customers_interrupted AS customers_interrupted, o.customer_minutes_lost AS cml, iis.penalty_gbp AS iis_penalty_gbp,
       cu.kind AS customer_kind, count(DISTINCT gs) AS gs_payments, sum(gs.amount) AS gs_gbp, count(DISTINCT r) AS on_psr
ORDER BY gs_payments DESC;

// 10. Compliance trace: GS regulations down to payments and up to the accountable people (7 hops)
// Regulation -> requirement <- payments for the Bromyard outage; requirement -> control -> owning role <- employees.
MATCH (reg:Regulation {code: "gsop"})-[:HAS_REQUIREMENT]->(q:Requirement)<-[:UNDER]-(gs:GSPayment)-[:FOR_OUTAGE]->(o:Outage {code: "INC-2026-00114"})
MATCH (q)-[:SATISFIED_BY]->(ctl:Control)-[:OWNED_BY]->(role:Role)<-[:HAS_ROLE]-(e:Employee)
RETURN q.name AS requirement, ctl.name AS control, ctl.effectiveness AS effectiveness, role.name AS owner_role,
       count(DISTINCT gs) AS payments, count(DISTINCT CASE WHEN gs.paid_late THEN gs END) AS paid_late, collect(DISTINCT e.name)[0..3] AS owners;

// 11. Ownership roll-up: effective generation each ultimate owner controls (1 to 8 hops)
// Effective share = product of OWNS.share along each chain; summed over every chain, so owners with several routes count each.
MATCH path = (u:UltimateOwner)-[:OWNS*1..8]->(s:GenerationSite)
WITH u, s, reduce(x = 1.0, r IN relationships(path) | x * r.share) AS eff
RETURN u.name AS ultimate_owner, count(DISTINCT s) AS sites, round(sum(eff * s.rating_mw)) AS effective_mw,
       round(max(eff) * 100) AS max_stake_pct
ORDER BY effective_mw DESC;

// 12. Conflict of interest: flexibility providers controlled by the licensee's own controlling owner (up to 14 hops)
// Owner -OWNS*-> licensee (effective share over 50%) and owner -OWNS*-> provider of a contract the licensee buys.
MATCH lp = (u:UltimateOwner)-[:OWNS*1..6]->(lic:Licensee)
WITH u, lic, reduce(x = 1.0, r IN relationships(lp) | x * r.share) AS lic_share
WHERE lic_share > 0.5
MATCH pp = (u)-[:OWNS*1..8]->(prov:Company)
MATCH (prov)<-[:PROVIDER]-(fc:FlexContract)-[:BUYER]->(lic), (fc)-[:FOR_ZONE]->(zone:PrimarySubstation)
RETURN u.name AS owner, round(lic_share * 100) AS licensee_stake_pct, prov.name AS provider, length(pp) AS ownership_hops,
       round(100 * reduce(x = 1.0, r IN relationships(pp) | x * r.share)) AS provider_stake_pct,
       [c IN nodes(pp) | c.name] AS chain, fc.code AS contract, fc.product AS product, zone.name AS zone, fc.conflict_check AS check_recorded;

// 13. A connection stuck behind reinforcement (6 hops)
// Application -> reinforcement project -> work orders -> parts and crews, with the blocking reason.
MATCH (ca:ConnectionApplication {code: "CA-2025-0187"})-[:DEPENDS_ON]->(rp:ReinforcementProject)-[:HAS_WORK_ORDER]->(wo:WorkOrder)
OPTIONAL MATCH (wo)-[:USES_PART]->(part:SparePart)
OPTIONAL MATCH (wo)-[:ASSIGNED_CREW]->(crew:Crew)-[:BASED_AT]->(d:Depot)
RETURN ca.name AS application, rp.name AS project, rp.delay_days AS delay_days, wo.code AS work_order, wo.kind AS kind,
       wo.status AS status, wo.due AS due, wo.blocked_reason AS blocked_reason, part.name AS part, part.stock AS stock,
       part.lead_time_weeks AS lead_weeks, crew.name AS crew
ORDER BY due;

// 14. Every application waiting on a project with an overdue work order (4 hops)
// How much capacity is held up, per project, and how many applications queue behind them at the same GSP.
MATCH (ca:ConnectionApplication)-[:DEPENDS_ON]->(rp:ReinforcementProject)-[:HAS_WORK_ORDER]->(wo:WorkOrder)
WHERE wo.overdue = true
OPTIONAL MATCH (behind:ConnectionApplication)-[:QUEUED_BEHIND]->(ca)
WITH rp, ca, count(DISTINCT wo) AS overdue_wos, count(behind) AS next_in_queue
RETURN rp.name AS project, rp.forecast_completion AS forecast, count(ca) AS applications,
       round(sum(ca.requested_mw)) AS mw_waiting, max(overdue_wos) AS overdue_work_orders, collect(ca.code)[0..4] AS examples
ORDER BY mw_waiting DESC;

// 15. Cyber advisory exposure under NIS (7 hops)
// Advisory -> firmware -> relays -> substations, with remote access, the SCADA comms path and the patch work order.
MATCH (adv:CyberAdvisory {code: "SVA-2026-031"})-[:AFFECTS]->(fw:FirmwareVersion)<-[:RUNS_FIRMWARE]-(r:ProtectionRelay)-[:INSTALLED_AT]->(s:Substation)
OPTIONAL MATCH (s)<-[:MONITORS]-(:RTU)-[:COMMS_VIA]->(link:CommsLink)-[:TERMINATES_AT]->(cc:ControlCentre {code: "CC-WOR"})
OPTIONAL MATCH (wo:WorkOrder)-[:RAISED_FROM]->(adv)
WHERE (wo)-[:FOR_ASSET]->(s)
RETURN s.name AS substation, s.customers_served AS customers, count(DISTINCT r) AS relays,
       count(DISTINCT CASE WHEN r.remote_access THEN r END) AS with_remote_access, link.kind AS comms,
       collect(DISTINCT wo.status) AS patch_status
ORDER BY customers DESC;

// 16. NIS compliance trace: regulation to audit finding to the person fixing it (6 hops)
MATCH (reg:Regulation {code: "nis"})-[:HAS_REQUIREMENT]->(q:Requirement)-[:SATISFIED_BY]->(ctl:Control)<-[:AGAINST]-(f:AuditFinding)-[:RAISED_IN]->(a:Audit)
OPTIONAL MATCH (rem:RemediationAction)-[:ADDRESSES]->(f)
OPTIONAL MATCH (rem)-[:ASSIGNED_TO]->(e:Employee)-[:HAS_ROLE]->(role:Role)
RETURN q.name AS requirement, ctl.name AS control, f.severity AS severity, f.text AS finding, a.name AS audit,
       rem.name AS remediation, rem.due AS due, e.name AS assigned_to, role.name AS role;

// 17. Assets whose condition worsened while inspections were skipped (5 hops)
// Health index rise over 8 quarters, skipped inspections at the site or on the asset, and any audit finding about it.
MATCH (h1:HealthIndexScore {quarter: "2025-Q1"})-[:FOR_ASSET]->(t:Transformer)<-[:FOR_ASSET]-(h8:HealthIndexScore {quarter: "2026-Q4"})
WHERE h8.health_index - h1.health_index > 2.0
MATCH (t)-[:LOCATED_AT]->(site:Substation)
OPTIONAL MATCH (i:Inspection)-[:INSPECTED]->(x)
WHERE (x = site OR x = t) AND i.status = "skipped"
OPTIONAL MATCH (fnd:AuditFinding)-[:CONCERNS]->(t)
RETURN t.name AS asset, h1.health_index AS hi_2025q1, h8.health_index AS hi_2026q4, h8.hi_band AS band, site.name AS site,
       count(DISTINCT i) AS skipped_inspections, collect(DISTINCT i.skip_reason) AS reasons, fnd.code AS audit_finding, fnd.status AS finding_status
ORDER BY skipped_inspections DESC, hi_2026q4 DESC
LIMIT 10;

// 18. ESQCR trace: overhead line clearance rule down to the outages it should have prevented (9 hops)
// Regulation -> requirement -> control -> step -> dataset <- overdue vegetation survey <- fault -> outage, then span -> feeder.
MATCH (reg:Regulation {code: "esqcr"})-[:HAS_REQUIREMENT]->(q:Requirement {code: "esqcr_r17"})-[:SATISFIED_BY]->(ctl:Control {code: "vegetation_clearance"})
      -[:APPLIES_TO]->(st:ProcessStep)-[:WRITES]->(ds:Dataset)<-[:RECORDED_IN]-(v:VegetationSurvey {status: "overdue"})
      <-[:ATTRIBUTED_TO]-(f:Fault)-[:CAUSED]->(o:Outage)
MATCH (v)-[:ON_SEGMENT]->(:Segment)<-[:HAS_SEGMENT]-(fd:HVFeeder)
WITH DISTINCT ctl, fd, v, o
RETURN fd.name AS feeder, count(DISTINCT v) AS overdue_spans, count(o) AS tree_outages, sum(o.customer_minutes_lost) AS cml,
       ctl.name AS control
ORDER BY cml DESC
LIMIT 10;

// 19. SF6 held in switchgear by bulk supply area (F-gas records) (6 hops)
MATCH (sw:Switchgear)-[:LOCATED_AT]->(s:SecondarySubstation)-[:FED_FROM]->(:HVFeeder)-[:FED_FROM]->(:PrimarySubstation)-[:FED_FROM]->(:Circuit33kV)-[:FED_FROM]->(b:BulkSupplyPoint)
WHERE sw.sf6_kg > 0
WITH DISTINCT b, sw
RETURN b.name AS bsp, count(sw) AS sf6_units, round(sum(sw.sf6_kg)) AS sf6_kg
ORDER BY sf6_kg DESC;

// 20. Where the hours go: steps ranked by staff hours spent, with SLA breaches, work still open and the people doing it (3 hops)
MATCH (p:BusinessProcess)-[:HAS_STEP]->(s:ProcessStep)<-[:INSTANCE_OF]-(w:WorkItem)-[:ASSIGNED_TO]->(e:Employee)
RETURN p.name AS process, s.name AS step, s.automatable AS automatable, count(w) AS work_items,
       round(sum(w.hours_taken)) AS hours_spent, sum(CASE WHEN w.sla_breached THEN 1 ELSE 0 END) AS sla_breached,
       sum(CASE WHEN w.status <> "done" THEN 1 ELSE 0 END) AS still_open, count(DISTINCT e) AS people
ORDER BY hours_spent DESC
LIMIT 15;
