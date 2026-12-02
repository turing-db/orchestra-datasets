// 1. What do the two plants make? (2 hops)
MATCH (p:Plant)-[:MAKES]->(g:ProductGrade)<-[:HAS_GRADE]-(pr:Product)
RETURN p.name AS plant, pr.name AS product, g.name AS grade
ORDER BY plant, product, grade;

// 2. Biggest customers by invoiced value (2 hops)
MATCH (c:Customer)<-[:TO_CUSTOMER]-(i:Invoice)
RETURN c.name AS customer, c.country AS country, c.size AS size, round(sum(i.amount)) AS invoiced_eur, count(i) AS invoices
ORDER BY invoiced_eur DESC
LIMIT 10;

// 3. Which lots consumed ethylene that failed incoming testing, and who supplied it? (5 hops)
// Finished lot -> EO lot -> raw ethylene lot -> failed result; raw lot -> supplier site <- supplier.
MATCH (l:Lot)-[:CONSUMED]->(eo:IntermediateLot)-[:CONSUMED]->(r:RawMaterialLot)-[:HAS_RESULT]->(res:LabResult {status: "fail"}),
      (r)-[:SHIPPED_FROM]->(site:SupplierSite)<-[:HAS_SITE]-(s:Supplier)
WHERE NOT l:IntermediateLot
RETURN s.name AS supplier, site.name AS site, r.code AS raw_lot, res.value AS acetylene_ppm,
       count(DISTINCT eo) AS eo_lots, count(DISTINCT l) AS finished_lots
ORDER BY raw_lot;

// 4. Recall radius of the contaminated cracker: every customer that received product made from its ethylene (9 hops)
// Upstream site <- tier 1 site <- raw lot <- EO lot <- finished lot <- shipment -> order line <- order -> customer -> country
MATCH (up:SupplierSite {incident: "Acetylene converter upset, May 2026"})<-[:SHIPPED_FROM]-(r:RawMaterialLot {contaminated: true})
      <-[:CONSUMED]-(eo:IntermediateLot)<-[:CONSUMED]-(l:Lot)<-[:CARRIES_LOT]-(sh:Shipment)-[:FULFILS]->(:OrderLine)
      <-[:HAS_LINE]-(:SalesOrder)-[:PLACED_BY]->(c:Customer)-[:IN_COUNTRY]->(co:Country)
RETURN c.name AS customer, co.name AS country, count(DISTINCT l) AS lots, count(DISTINCT sh) AS shipments,
       collect(DISTINCT l.status)[0..3] AS lot_status
ORDER BY lots DESC, customer
LIMIT 25;

// 5. From the C-425 vacuum alarm to the customers and their account managers (8 hops)
MATCH (e:Equipment {tag: "C-425"})-[:HAS_SENSOR]->(:Sensor)<-[:ON_SENSOR]-(a:AlarmEvent)-[:AFFECTED]->(l:Lot)
      <-[:CARRIES_LOT]-(sh:Shipment)-[:FULFILS]->(:OrderLine)<-[:HAS_LINE]-(:SalesOrder)-[:PLACED_BY]->(c:Customer)-[:MANAGED_BY]->(am:Employee)
RETURN a.name AS alarm, l.code AS lot, l.status AS lot_status, sh.code AS delivery, sh.shipped_on AS shipped, c.name AS customer, am.name AS account_manager
ORDER BY shipped;

// 6. Root cause of the Tessaro complaint: delivery -> lot -> failed result and spec; lot <- alarm -> sensor <- equipment -> operation (9 hops)
MATCH (cp:Complaint)-[:FROM_CUSTOMER]->(:Customer {name: "Tessaro Fibres"}),
      (cp)-[:ABOUT_SHIPMENT]->(:Shipment)-[:CARRIES_LOT]->(l:Lot)-[:HAS_RESULT]->(r:LabResult {status: "fail"})-[:AGAINST_SPEC]->(sp:SpecLimit),
      (l)<-[:AFFECTED]-(a:AlarmEvent)-[:ON_SENSOR]->(:Sensor)<-[:HAS_SENSOR]-(e:Equipment)-[:PART_OF]->(op:UnitOperation)
RETURN cp.code AS complaint, l.code AS lot, sp.parameter AS parameter, r.value AS result, sp.limit_high AS limit,
       a.cause AS alarm_cause, e.tag AS equipment, op.name AS operation;

// 7. Compliance trace: ISO 9001 -> requirement -> control -> step -> work items on lots released under concession, and who owns the control (8 hops)
MATCH (:Regulation {code: "iso9001"})-[:HAS_REQUIREMENT]->(q:Requirement)-[:SATISFIED_BY]->(ctl:Control)-[:APPLIES_TO]->(st:ProcessStep)
      <-[:INSTANCE_OF]-(wi:WorkItem)-[:ABOUT]->(l:Lot {concession: true}),
      (ctl)-[:OWNED_BY]->(:Role)<-[:HAS_ROLE]-(owner:Employee),
      (wi)-[:ASSIGNED_TO]->(who)
RETURN q.name AS requirement, ctl.name AS control, st.name AS step, l.code AS lot, who.name AS done_by,
       collect(DISTINCT owner.name)[0..2] AS control_owners
ORDER BY lot
LIMIT 20;

// 8. EUDR exposure: palm-derived product on the EU market traced back to plantations with no geolocation (9 hops)
MATCH (pl:SupplierSite {kind: "plantation", geolocation_on_file: false})<-[:SOURCES_FROM*1..3]-(:SupplierSite)<-[:SHIPPED_FROM]-(r:RawMaterialLot)
      <-[:CONSUMED]-(l:Lot)<-[:CARRIES_LOT]-(sh:Shipment)-[:DELIVERED_TO]->(:CustomerSite)-[:IN_COUNTRY]->(co:Country {eu_member: true})
WHERE r.received_on >= "2025-12-30" AND NOT EXISTS { MATCH (:DueDiligenceStatement)-[:COVERS]->(r) }
RETURN co.name AS country, count(DISTINCT sh) AS shipments, count(DISTINCT l) AS lots, count(DISTINCT r) AS raw_lots_without_dds,
       round(sum(DISTINCT sh.quantity)) AS tonnes_approx
ORDER BY shipments DESC;

// 9. Triethanolamine (CWC Schedule 3) shipped without an end-user certificate, back to the order and the account manager (8 hops)
MATCH (ed:ExportDeclaration {enduser_certificate: "pending"})-[:FOR_SHIPMENT]->(sh:Shipment)-[:CARRIES_LOT]->(l:Lot)-[:OF_GRADE]->(:ProductGrade)-[:IS_SUBSTANCE]->(s:Substance),
      (sh)-[:FULFILS]->(:OrderLine)<-[:HAS_LINE]-(so:SalesOrder)-[:PLACED_BY]->(c:Customer)-[:MANAGED_BY]->(am:Employee),
      (ed)-[:UNDER]->(rg:Regulation)
RETURN ed.code AS declaration, sh.shipped_on AS shipped, s.name AS substance, s.cwc_schedule AS schedule, c.name AS customer,
       ed.destination AS destination, am.name AS account_manager, rg.name AS regulation
ORDER BY shipped;

// 10. The K-210 trip: deferred work orders -> trip -> delayed orders under contracts with an on-time clause (5 hops)
MATCH (wo:WorkOrder {deferred: true})-[:ON_EQUIPMENT]->(e:Equipment {tag: "K-210"}),
      (a:AlarmEvent)-[:CAUSED_BY]->(wo),
      (so:SalesOrder)-[:DELAYED_BY]->(a),
      (so)-[:UNDER_CONTRACT]->(ct:Contract)-[:WITH_CUSTOMER]->(c:Customer)
RETURN e.name AS equipment, wo.code AS deferred_work_order, wo.deferral_reason AS reason, a.name AS event,
       count(DISTINCT so) AS delayed_orders, count(DISTINCT c) AS customers, sum(so.otif_penalty_eur) AS penalties_eur;

// 11. Safety-critical equipment with deferred or overdue work, up to the plant and the audit finding on the control (7 hops)
MATCH (wo:WorkOrder)-[:ON_EQUIPMENT]->(e:Equipment {safety_critical: true})-[:PART_OF]->(op:UnitOperation)<-[:HAS_OPERATION]-(u:ProcessUnit)<-[:HAS_UNIT]-(p:Plant),
      (f:AuditFinding)-[:AGAINST]->(:Control {code: "psv_inspection"})
WHERE wo.status IN ["overdue", "deferred"]
RETURN p.name AS plant, u.name AS unit, e.tag AS equipment, e.kind AS kind, count(wo) AS late_work_orders, f.text AS audit_finding
ORDER BY late_work_orders DESC, equipment
LIMIT 20;

// 12. How order to cash runs: each step with its role, system, SOP and controls, and whether it is marked automatable
MATCH (p:BusinessProcess {code: "o2c"})-[:HAS_STEP]->(s:ProcessStep)-[:PERFORMED_BY]->(r:Role)
OPTIONAL MATCH (s)-[:USES_SYSTEM]->(sys:System)
OPTIONAL MATCH (s)-[:FOLLOWS]->(sop:SOP)
OPTIONAL MATCH (c:Control)-[:APPLIES_TO]->(s)
RETURN s.seq AS seq, s.name AS step, r.name AS role, sys.name AS system, sop.code AS sop,
       collect(DISTINCT c.name) AS controls, s.automatable AS automatable
ORDER BY seq;

// 13. Open work: open or blocked items, what it is about, and the SLA (3 hops)
MATCH (wi:WorkItem)-[:INSTANCE_OF]->(s:ProcessStep)<-[:HAS_STEP]-(p:BusinessProcess),
      (wi)-[:ABOUT]->(rec)
WHERE wi.status IN ["open", "blocked"]
OPTIONAL MATCH (wi)-[:ASSIGNED_TO]->(who)
RETURN p.name AS process, s.name AS step, rec.code AS record, wi.status AS status, wi.opened_at AS opened, s.sla_hours AS sla_hours, who.name AS assigned_to
ORDER BY opened
LIMIT 25;

// 14. Who works with personal data: datasets that hold it, the system they live in, and the roles whose steps read them (3 hops)
MATCH (d:Dataset {contains_pii: true})<-[:HOLDS]-(sys:System)
OPTIONAL MATCH (r:Role)<-[:PERFORMED_BY]-(s:ProcessStep)-[:READS]->(d)
RETURN d.name AS dataset, sys.name AS system, collect(DISTINCT r.name) AS roles_reading, count(DISTINCT s) AS steps
ORDER BY steps DESC;

// 15. Customers who must get the revised MEA safety data sheet: shipped MEA in the 12 months before the revision (7 hops)
MATCH (sds:SDS)<-[:HAS_SDS]-(g:ProductGrade {code: "MEA-99"}),
      (sh:Shipment)-[:WITH_SDS]->(sds),
      (sh)-[:FULFILS]->(:OrderLine)<-[:HAS_LINE]-(:SalesOrder)-[:PLACED_BY]->(c:Customer)
WHERE sh.shipped_on >= "2025-07-15" AND sh.shipped_on < sds.revised_on
RETURN sds.code AS sds, sds.version AS new_version, count(DISTINCT c) AS customers_to_notify, count(DISTINCT sh) AS shipments
ORDER BY customers_to_notify DESC;

// 16. Countries in each product family's supply chain, down to tier 4 (up to 8 hops)
MATCH (pr:Product)-[:HAS_GRADE]->(:ProductGrade)<-[:OF_GRADE]-(l:Lot)-[:CONSUMED*1..2]->(r:RawMaterialLot)-[:SHIPPED_FROM]->(:SupplierSite)
      -[:SOURCES_FROM*0..3]->(site:SupplierSite)-[:IN_COUNTRY]->(co:Country)
WHERE l.produced_on >= "2026-11-01"
RETURN pr.name AS product, collect(DISTINCT co.name) AS supply_countries, count(DISTINCT site) AS sites
ORDER BY product;

// 17. Flare exceedances, the permit condition they broke, the law behind it, and the control owner who must report (8 hops)
MATCH (er:EmissionReport {exceedance: true})-[:AGAINST_CONDITION]->(pc:PermitCondition)<-[:HAS_CONDITION]-(pm:Permit)-[:ISSUED_UNDER]->(rg:Regulation)
      -[:HAS_REQUIREMENT]->(q:Requirement)-[:SATISFIED_BY]->(c:Control {code: "exceedance_report"})-[:OWNED_BY]->(:Role)<-[:HAS_ROLE]-(e:Employee)
RETURN er.code AS report, er.measured AS measured, pc.limit_value AS limit, er.notified_late AS notified_late, pm.name AS permit,
       rg.name AS regulation, q.name AS requirement, collect(e.name)[0..3] AS responsible
ORDER BY report;

// 18. Who released the vacuum-loss lots, and their management line up to the chief executive (up to 7 hops)
MATCH (wi:WorkItem)-[:ABOUT]->(l:Lot {concession: true}),
      (wi)-[:INSTANCE_OF]->(:ProcessStep {code: "qr_release"}),
      (wi)-[:ASSIGNED_TO]->(e:Employee)-[:REPORTS_TO*1..4]->(boss:Employee)-[:HAS_ROLE]->(r:Role)
WHERE l.produced_on >= "2026-08-10" AND l.produced_on <= "2026-08-12"
RETURN l.code AS lot, e.name AS released_by, boss.name AS manager, r.name AS manager_role
ORDER BY lot, manager_role;

// 19. Single points of failure: equipment whose failure would stop the most product grades (5 hops)
MATCH (e:Equipment {safety_critical: true})-[:PART_OF]->(op:UnitOperation)<-[:PROCESSED_IN]-(l:Lot)-[:OF_GRADE]->(g:ProductGrade)
WHERE l.produced_on >= "2026-10-01"
RETURN e.tag AS equipment, e.kind AS kind, op.name AS operation, count(DISTINCT g) AS grades, count(DISTINCT l) AS lots_last_2_months
ORDER BY grades DESC, lots_last_2_months DESC
LIMIT 10;

// 20. Where the hours go: steps ranked by staff hours spent, with SLA breaches, work still open and the people doing it (3 hops)
MATCH (p:BusinessProcess)-[:HAS_STEP]->(s:ProcessStep)<-[:INSTANCE_OF]-(w:WorkItem)-[:ASSIGNED_TO]->(e:Employee)
RETURN p.name AS process, s.name AS step, s.automatable AS automatable, count(w) AS work_items,
       round(sum(w.hours_taken)) AS hours_spent, sum(CASE WHEN w.sla_breached THEN 1 ELSE 0 END) AS sla_breached,
       sum(CASE WHEN w.status <> "done" THEN 1 ELSE 0 END) AS still_open, count(DISTINCT e) AS people
ORDER BY hours_spent DESC
LIMIT 15;
