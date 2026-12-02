// 1. Which services are planned through Bab el-Mandeb, and how many proforma legs cross it
MATCH (cp:MaritimeChokepoint {name: 'Bab el-Mandeb'})<-[t:TRANSITS]-(pf:ServiceProforma)-[:OF_SERVICE]->(sv:Service)
RETURN sv.service_code, sv.service_name, sv.routing, count(pf) AS legs
ORDER BY sv.service_code;

// 2. Port rotation of the flagship voyage NE5-2026W04-W with planned and actual arrival
MATCH (v:Voyage {voyage_number: 'NE5-2026W04-W'})<-[:PART_OF]-(tc:TransportCall)-[:AT_PORT]->(p:Port),
      (tc)-[:HAS_STATUS]->(st:PortCallStatusType)
RETURN tc.sequence, p.name, tc.eta, tc.ata, tc.delay_hours, st.port_call_status_code
ORDER BY tc.sequence;

// 3. Where are containers right now: containers of in-transit shipments loaded in November, with vessel, voyage and load port
MATCH (s:Shipment {status: 'IN_TRANSIT'})<-[:IN_SHIPMENT]-(u:UtilizedTransportEquipment)-[:USES]->(eq:Equipment)<-[:FOR_EQUIPMENT]-(ev:EquipmentEvent)-[:AT_TRANSPORT_CALL]->(tc:TransportCall)-[:PART_OF]->(v:Voyage)-[:PERFORMED_BY]->(ves:Vessel),
      (ev)-[:OF_TYPE]->(:EquipmentEventType {equipment_event_type_code: 'LOAD'}),
      (tc)-[:AT_PORT]->(pl:Port)
WHERE ev.event_datetime >= '2026-11-01'
RETURN eq.container_number, s.shipment_id, ves.name, v.voyage_number, pl.name AS loaded_at, ev.event_datetime AS loaded, s.expected_arrival_date
ORDER BY loaded DESC
LIMIT 25;

// 4. Typhoon chain, 11 hops: typhoon to congestion to reroute to B/L mismatch to reissue to notice to shipment to SLA breach to customer
MATCH (w:WeatherEvent {weather_type: 'TYPHOON'})-[:CAUSED]->(c:CongestionEvent)-[:CAUSED]->(d:DecisionEvent)-[:TRIGGERED]->(x:ExceptionEvent {exception_type: 'DOC_MISMATCH'})-[:RESOLVED_BY]->(se:ShipmentEvent)-[:TRIGGERED]->(n:NotificationEvent)-[:ABOUT_SHIPMENT]->(s:Shipment)<-[:ON_SHIPMENT]-(b:SLABreach)-[:OF_SLA]->(sla:SLA)-[:OF_CONTRACT]->(k:Contract)-[:WITH_CUSTOMER]->(cu:Customer)
RETURN w.name, d.name AS decision, x.description AS exception, s.shipment_id, b.actual_value AS transit_days, b.target_value AS sla_days, b.penalty_amount, cu.account_name;

// 5. Tariff exposure (README query adapted): shipments carrying China-origin lines under the affected HS codes that arrive after the new rate applies
MATCH (tce:TariffChangeEvent)-[:AFFECTS_HSCODE]->(hs:HSCode),
      (tce)-[:AFFECTS_ORIGIN]->(cn:Country {iso_code: 'CN'}),
      (cli:CargoLineItem)-[:CLASSIFIED_AS]->(hs),
      (cli)-[:ORIGIN_COUNTRY]->(cn),
      (cli)-[:IN_CARGO_ITEM]->(ci:CargoItem)-[:PART_OF]->(csi:ConsignmentItem)-[:IN_EQUIPMENT]->(ute:UtilizedTransportEquipment),
      (ute)-[:IN_SHIPMENT]->(s:Shipment)
WHERE s.expected_arrival_date > tce.effective_date
RETURN DISTINCT s.shipment_id, hs.code, s.expected_arrival_date, s.status
ORDER BY s.expected_arrival_date;

// 6. Tariff exposure by customer and contract: briefed shipments still at sea, with the estimated extra duty
MATCH (tce:TariffChangeEvent)-[:TRIGGERED]->(n:NotificationEvent)-[:ABOUT_SHIPMENT]->(s:Shipment)-[:FROM_BOOKING]->(b:Booking)-[:BOOKED_BY]->(p:Party)<-[:IS_PARTY]-(cu:Customer)<-[:WITH_CUSTOMER]-(k:Contract)
RETURN cu.account_name, cu.tier, k.contract_number, count(s) AS shipments, sum(b.teu_count) AS teu, sum(s.estimated_duty_impact) AS extra_duty_usd
ORDER BY extra_duty_usd DESC;

// 7. Red Sea cascade, 8 hops: attacks to Cape reroute to blank sailing to rolled cargo to the customer who booked it
MATCH (geo:GeopoliticalEvent)-[:CAUSED]->(rr:DecisionEvent)-[:TRIGGERED]->(bl:DecisionEvent {decision_type: 'BLANK_SAILING'})-[:TRIGGERED]->(x:ExceptionEvent {exception_type: 'SHORT_SHIP'})-[:ON_SHIPMENT]->(s:Shipment)-[:FROM_BOOKING]->(b:Booking)-[:BOOKED_BY]->(p:Party)<-[:IS_PARTY]-(cu:Customer)
RETURN rr.name AS reroute, bl.name AS blank_sailing, s.shipment_id, cu.account_name, b.teu_count, x.resolution_status
ORDER BY blank_sailing;

// 8. Red Sea cost to customers: SLA breaches caused by the Cape reroute decisions, penalties per account
MATCH (geo:GeopoliticalEvent)-[:CAUSED]->(d:DecisionEvent)<-[:CAUSED_BY]-(br:SLABreach)-[:OF_SLA]->(sla:SLA)-[:OF_CONTRACT]->(k:Contract)-[:WITH_CUSTOMER]->(cu:Customer)
RETURN cu.account_name, cu.tier, count(br) AS breaches, sum(br.penalty_amount) AS penalties_usd
ORDER BY penalties_usd DESC
LIMIT 15;

// 9. Blast radius if the Strait of Malacca closed today: services through it and the shipments now at sea on them
MATCH (cp:MaritimeChokepoint {name: 'Strait of Malacca'})<-[:TRANSITS]-(:ServiceProforma)-[:OF_SERVICE]->(sv:Service)
WITH DISTINCT sv
MATCH (sv)<-[:ON_SERVICE]-(v:Voyage)<-[:ON_VOYAGE]-(b:Booking)<-[:FROM_BOOKING]-(s:Shipment)
WHERE s.status = 'IN_TRANSIT'
RETURN sv.service_code, count(s) AS shipments, sum(b.teu_count) AS teu, sum(b.declared_value) AS cargo_value
ORDER BY teu DESC;

// 10. Sanctions hit through ownership, 10 hops: list to listed entity to shared LEI to holding to consignee to screening to hold to customs event to declaration to shipment
MATCH (sl:SanctionsList {issuing_authority: 'OFAC'})<-[:ON_LIST]-(se:SanctionedEntity)-[:HAS_CODE]->(pic:PartyIdentifyingCode)<-[:HAS_CODE]-(h:Party)<-[o:OWNED_BY]-(cons:Party)<-[:FOR_PARTY]-(sr:ScreeningResult)<-[:CAUSED_BY]-(x:ExceptionEvent)<-[:CAUSED_BY]-(ce:CustomsEvent)-[:FOR_DECLARATION]->(cd:CustomsDeclaration)-[:FOR_SHIPMENT]->(s:Shipment)
RETURN se.name, se.date_listed, h.name AS owner, cons.name AS consignee, o.ownership_pct, s.shipment_id, s.status, cd.status AS declaration, x.resolution_status;

// 11. Reefer failure to cargo claim: PTI remark, failure root cause, temperature exception, claim and the insurance that covers it
MATCH (pe:EquipmentEvent)-[:TRIGGERED]->(pti:InspectionEvent)-[:ON_EQUIPMENT]->(eq:Equipment)<-[:FOR_EQUIPMENT]-(f:EquipmentFailureEvent)-[:CAUSED]->(x:ExceptionEvent)-[:ESCALATED_TO]->(cl:ClaimEvent)-[:CLAIMED_UNDER]->(ic:InsuranceCertificate)-[:ISSUED_BY]->(ins:Party),
      (cl)-[:ON_SHIPMENT]->(s:Shipment)
RETURN eq.container_number, eq.reefer_controller, pti.findings AS pti_note, f.root_cause, s.shipment_id, cl.claim_amount, cl.claim_currency, cl.claim_status, ins.name AS insurer
ORDER BY cl.claim_amount DESC;

// 12. Reefer exposure now: containers with the faulty controller firmware on cargo that is booked or at sea
MATCH (eq:Equipment {reefer_controller: 'ThermoLine TL-7 v2.3'})<-[:USES]-(u:UtilizedTransportEquipment)-[:IN_SHIPMENT]->(s:Shipment)-[:FROM_BOOKING]->(b:Booking)-[:FOR_COMMODITY]->(cm:Commodity),
      (u)-[:HAS_REEFER_SETTINGS]->(rs:ActiveReeferSettings)
WHERE s.status = 'IN_TRANSIT' OR s.status = 'CONFIRMED'
RETURN eq.container_number, s.shipment_id, s.status, cm.commodity_name, rs.temperature_min, rs.temperature_max, s.expected_arrival_date
ORDER BY s.expected_arrival_date;

// 13. Root causes of one customer's SLA breaches: walk back up to three causal steps from each breach
MATCH (cu:Customer {account_name: 'Albrecht Fahrwerk AG'})<-[:WITH_CUSTOMER]-(:Contract)<-[:OF_CONTRACT]-(:SLA)<-[:OF_SLA]-(br:SLABreach)-[:CAUSED_BY]->(x)<-[:CAUSED|TRIGGERED*1..3]-(root)
RETURN root.name AS cause, count(DISTINCT br) AS breaches, sum(br.penalty_amount) AS penalty_usd
ORDER BY breaches DESC;

// 14. Shipments stuck behind port congestion: congestion to delayed arrival to the discharge call to shipments and customers
MATCH (ce:CongestionEvent)-[:CAUSED]->(te:TransportEvent)-[:AT_TRANSPORT_CALL]->(tc:TransportCall)<-[:DISCHARGE_AT]-(tr:Transport)<-[:VIA_TRANSPORT]-(st:ShipmentTransport)-[:OF_SHIPMENT]->(s:Shipment)-[:FROM_BOOKING]->(b:Booking)-[:BOOKED_BY]->(p:Party)
RETURN ce.name, count(DISTINCT tc) AS delayed_calls, count(DISTINCT s) AS shipments, count(DISTINCT p) AS customers, sum(b.teu_count) AS teu
ORDER BY shipments DESC;

// 15. Compliance trace, SOLAS VGM: regulation to requirement to control to process step to work item to the late-VGM exception and the person who handled it
MATCH (reg:Regulation {code: 'solas_vgm'})-[:HAS_REQUIREMENT]->(rq:Requirement)-[:SATISFIED_BY]->(ctl:Control)-[:APPLIES_TO]->(st:ProcessStep)<-[:INSTANCE_OF]-(w:WorkItem)-[:ABOUT]->(x:ExceptionEvent)-[:ON_SHIPMENT]->(s:Shipment),
      (w)-[:ASSIGNED_TO]->(e:Employee)-[:HAS_ROLE]->(r:Role)
RETURN rq.name, ctl.name, st.name, x.exception_type, s.shipment_id, e.name, r.name, w.status, w.sla_breached
LIMIT 25;

// 16. Audit findings by regulation, with the remediation and the person accountable for it
MATCH (reg:Regulation)-[:HAS_REQUIREMENT]->(rq:Requirement)-[:SATISFIED_BY]->(ctl:Control)<-[:AGAINST]-(f:AuditFinding)-[:RAISED_IN]->(au:Audit),
      (rm:RemediationAction)-[:ADDRESSES]->(f),
      (rm)-[:ASSIGNED_TO]->(e:Employee)-[:HAS_ROLE]->(r:Role)
RETURN reg.name, rq.name, au.name, f.severity, f.status, rm.name, rm.due, e.name, r.name
ORDER BY f.severity;

// 17. CBAM trace: covered HS chapters down to the declared subheadings, the import declarations and the customers importing them
MATCH (reg:Regulation {code: 'cbam'})-[:REQUIRES_FOR_HSCODE]->(ch:HSCode)<-[:IN_HEADING*1..2]-(sub:HSCode)<-[:CLASSIFIES_AS]-(cd:CustomsDeclaration)-[:UNDER_REGULATION]->(reg),
      (cd)-[:FOR_SHIPMENT]->(s:Shipment)-[:FROM_BOOKING]->(b:Booking)-[:BOOKED_BY]->(p:Party)<-[:IS_PARTY]-(cu:Customer)
RETURN ch.code AS chapter, sub.code AS subheading, cu.account_name, count(DISTINCT s) AS shipments, sum(cd.duty_assessed) AS duty
ORDER BY shipments DESC
LIMIT 15;

// 18. VSA capacity in October: slot capacity per partner carrier on each vessel sharing agreement
MATCH (vsa:VesselSharingAgreement)<-[:IN_AGREEMENT]-(:VesselSharingAgreementPartner)-[:IS_CARRIER]->(ca:Carrier)<-[:OPERATED_BY]-(sv:Service)-[:UNDER_VSA]->(vsa),
      (sv)<-[:ON_SERVICE]-(v:Voyage)-[:PERFORMED_BY]->(ves:Vessel)
WHERE v.planned_departure >= '2026-10-01' AND v.planned_departure < '2026-11-01'
RETURN vsa.name, ca.carrier_name, count(DISTINCT sv) AS services, count(DISTINCT v) AS voyages, sum(ves.teu_capacity) AS slot_capacity_teu
ORDER BY vsa.name, slot_capacity_teu DESC;

// 19. Where the hours go: steps ranked by staff hours spent, with SLA breaches, work still open and the people doing it (3 hops)
MATCH (p:BusinessProcess)-[:HAS_STEP]->(s:ProcessStep)<-[:INSTANCE_OF]-(w:WorkItem)-[:ASSIGNED_TO]->(e:Employee)
RETURN p.name AS process, s.name AS step, s.automatable AS automatable, count(w) AS work_items,
       round(sum(w.hours_taken)) AS hours_spent, sum(CASE WHEN w.sla_breached THEN 1 ELSE 0 END) AS sla_breached,
       sum(CASE WHEN w.status <> "done" THEN 1 ELSE 0 END) AS still_open, count(DISTINCT e) AS people
ORDER BY hours_spent DESC
LIMIT 15;

// 20. Who is working the customs holds: open work items on hold exceptions with step, system, person, role and department
MATCH (x:ExceptionEvent {exception_type: 'CUSTOMS_HOLD'})<-[:ABOUT]-(w:WorkItem)-[:INSTANCE_OF]->(st:ProcessStep)-[:USES_SYSTEM]->(sy:System),
      (w)-[:ASSIGNED_TO]->(who:Employee)-[:HAS_ROLE]->(r:Role)-[:IN_DEPARTMENT]->(d:Department),
      (x)-[:ON_SHIPMENT]->(s:Shipment)
RETURN s.shipment_id, x.resolution_status, st.name, sy.name, who.name, r.name, d.name, w.status;
