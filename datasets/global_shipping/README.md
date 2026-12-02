# global_shipping: Meridian Line, a global container carrier in 2026

**Use it for:** following a disruption from its cause to the customers, money and documents it touched; tariff and sanctions exposure of cargo at sea; reefer failures that turn into insurance claims; SLA penalties traced to root causes; compliance traces from a regulation down to the person who handled a container; and where staff hours go.

## What the graph is

Meridian Line is a fictional global container line headquartered in Rotterdam. The graph holds one operating year (15 December 2025 to 30 November 2026) of its network and the work around it:

- the transport network: 75 real ports, 60 terminals, 14 maritime chokepoints, 11 trade lanes and 21 weekly services with their proforma rotations
- the fleet: 167 vessels in 7 classes, 988 voyages and 7,490 transport calls with planned and actual times
- 1,668 shipments from booking to delivery: bookings, shipping instructions, bills of lading, containers, seals, cargo, dangerous goods, reefer settings, cut-offs and the DCSA event stream (equipment, transport, shipment and operations events)
- parties and commercial terms: 171 customer accounts with contracts and SLAs, shippers, consignees, banks, insurers, brokers and three partner carriers in two vessel sharing agreements
- compliance: customs declarations (US AMS and ISF, EU ICS2, import entries), sanctions screening, HS codes, tariff schedules, trade agreements, CBAM
- finance and insurance: invoices, charges, payments, letters of credit, cargo insurance and claims
- disruptions as reified events with causal edges (`CAUSED`, `TRIGGERED`, `CAUSED_BY`, `RESOLVED_BY`, `ESCALATED_TO`, `FOUND`)
- the shared enterprise layer: organisation, the 26 operational workflows as processes, SOPs, systems, regulations, controls, risks, audits and work items (see [the enterprise layer](../../docs/enterprise-layer.md))

The schema follows the turingdb-shipping repository (`docs/schema.md`, DCSA-aligned): every label, edge type, edge direction and property name is the repo's own wherever this graph has the concept. All 117 repo labels and all 161 repo edge types are present. Additions are listed under caveats.

The snapshot time is 2026-11-30T12:00. Shipments arriving after it are `IN_TRANSIT` or `CONFIRMED`; their transport calls have an `eta` but no `ata`.

### What is real, derived or synthetic

| Part | Status |
|---|---|
| `Country`, `Port` (real UN/LOCODEs, approximate coordinates, rounded 2024 TEU), `Terminal` (real terminals and operators), `MaritimeChokepoint` (approximate coordinates and widths) and the countries bordering them | Real |
| Code lists: event types, port call phases and statuses, SMDG delay reasons, ISO 6346 size-type codes, package codes, Incoterms 2020, party functions, cut-off types | Real DCSA, SMDG and UN code values |
| `HSCode` (HS 2022 chapters, headings and subheadings with their official titles), `DangerousGoods` (IMDG UN numbers, class, packing group, EmS), `TradeAgreement` and its signatories | Real |
| `Regulation` | Real and correctly named: SOLAS VGM, IMDG Code, EU ETS maritime, FuelEU Maritime, CBAM, US AMS 24-hour rule, ISF 10+2, EU ICS2, OFAC, EU and UK sanctions, Hague-Visby Rules, MARPOL Annex VI, US Section 301. Requirement texts are paraphrased; do not use them as legal advice. |
| Service rotations and chokepoint transits | Derived: rotations follow the repo's service list (renamed to Meridian); every leg is routed over a coarse sea-zone graph to find the chokepoints it crosses |
| Everything else | Synthetic: every company and person, vessel names and IMO numbers, container numbers (valid ISO 6346 check digits), all document numbers, voyages, times, bookings, cargo, filings, screenings and money. The 2026 disruptions (Red Sea attacks in March, Typhoon Haishen-26 in August, a US tariff rise in November, strikes, congestion) are plausible scenarios, not records of real events. |

## Size

112,298 nodes and 460,023 edges, 137 labels and 194 edge types.

## Schema overview

```
                       (TradeLane)<-[:ON_TRADE_LANE]-(Service)-[:UNDER_VSA]->(VesselSharingAgreement)<-[:IN_AGREEMENT]-(VSAPartner)-[:IS_CARRIER]->(Carrier)
                                                        ^    ^
                         (ServiceProforma)-[:OF_SERVICE]+    +-[:ON_SERVICE]-(Voyage)-[:PERFORMED_BY]->(Vessel)-[:OF_CLASS]->(VesselClass)
                          |  -[:CALLS_AT]->(Port)                              ^
                          +-[:TRANSITS]->(MaritimeChokepoint)-[:CONNECTS]->(Port)          [:PART_OF]
                                                                               |
 (Customer)-[:IS_PARTY]->(Party)<-[:BOOKED_BY]-(Booking)-[:ON_VOYAGE]->(Voyage)  (TransportCall)-[:AT_PORT]->(Port)-[:IN_COUNTRY]->(Country)
     ^                                            ^  ^                            ^    ^  -[:AT_TERMINAL]->(Terminal)
 [:WITH_CUSTOMER]                [:FROM_BOOKING]  |  +-[:ON_BOOKING]-(RequestedEquipment|DocumentParty|Commodity|Reference)
     |                                            |                               |    |
 (Contract)<-[:OF_CONTRACT]-(SLA)<-[:OF_SLA]-(SLABreach)-[:ON_SHIPMENT]->(Shipment)<-[:IN_SHIPMENT]-(UtilizedTransportEquipment)-[:USES]->(Equipment)
                                                 |                         ^  ^  ^                    |-[:HAS_SEAL]->(Seal)        ^
                                      [:CAUSED_BY]   (ShippingInstruction)-+  |  |                    +-[:HAS_REEFER_SETTINGS]-> ...  |
                                                 v          ^ [:FROM_SI]      |  +-[:FOR_SHIPMENT]-(CustomsDeclaration)-[:CLASSIFIES_AS]->(HSCode)
 (WeatherEvent|GeopoliticalEvent|TariffChangeEvent)-[:CAUSED]->(CongestionEvent|DecisionEvent)                 (EquipmentEvent)-[:FOR_EQUIPMENT]+
                                                 |                          (TransportDocument)<-[:ON_TD]-(DocumentParty)            -[:AT_TRANSPORT_CALL]->(TransportCall)
                                   [:TRIGGERED]  v
                        (ExceptionEvent)-[:RESOLVED_BY]->(ShipmentEvent)-[:TRIGGERED]->(NotificationEvent)-[:ABOUT_SHIPMENT]->(Shipment)
                        (ExceptionEvent)-[:ESCALATED_TO]->(ClaimEvent)-[:CLAIMED_UNDER]->(InsuranceCertificate)-[:COVERS_SHIPMENT]->(Shipment)
 (SanctionsList)<-[:ON_LIST]-(SanctionedEntity)-[:HAS_CODE]->(PartyIdentifyingCode)<-[:HAS_CODE]-(Party)<-[:OWNED_BY]-(Party)<-[:FOR_PARTY]-(ScreeningResult)

Enterprise layer joins:  (record)-[:RECORDED_IN]->(Dataset)<-[:HOLDS]-(System)
                         (WorkItem)-[:ABOUT]->(record)   (WorkItem)-[:INSTANCE_OF]->(ProcessStep)   (WorkItem)-[:ASSIGNED_TO]->(Employee)
                         (Regulation)-[:HAS_REQUIREMENT]->(Requirement)-[:SATISFIED_BY]->(Control)-[:APPLIES_TO]->(ProcessStep)
                         (CustomsDeclaration|Charge|TariffChangeEvent)-[:UNDER_REGULATION]->(Regulation)
```

A shipment's route is `Shipment <-[:OF_SHIPMENT]- ShipmentTransport -[:VIA_TRANSPORT]-> Transport -[:LOAD_AT|DISCHARGE_AT]-> TransportCall`. The booking also points at the voyage and vessel directly (`ON_VOYAGE`, `ON_VESSEL`). `Policy` is the enterprise layer's internal policy document; insurance is `InsuranceCertificate`.

## Nodes

Domain nodes, grouped by turingdb-shipping's nine domains. Every node has `name` and `sid`. Enterprise-layer nodes (`Employee`, `Role`, `Control`, `Regulation`...) are described in [the enterprise layer](../../docs/enterprise-layer.md).

| Label | Count | Key properties (type) | Example |
|---|---|---|---|
| **Transport network** | | | |
| `Port` | 75 | `unlocode`, `latitude`, `longitude` (float), `timezone`, `annual_teu` (int), `is_transshipment_hub` (bool) | `CNSHA` Shanghai |
| `Terminal` | 60 | `smdg_code`, `operator_name`, `latitude`, `longitude` | `NLRTM:APMII`, APM Terminals |
| `Facility`, `Location`, `Address` | 35 / 336 / 226 | `bic_code`; `location_name`; `street`, `city`, `postal_code` | depot at Rotterdam |
| `MaritimeChokepoint` | 14 | `chokepoint_type` (CANAL, STRAIT, CAPE), `latitude`, `longitude`, `width_nm` (float) | Bab el-Mandeb, Suez Canal |
| `TradeLane` | 11 | `origin_region`, `destination_region` | East Asia to Northern Europe |
| `Service` | 21 | `service_code`, `service_name`, `carrier_code`, `frequency_days` (int), `routing` (SUEZ, CAPE, ANY) | `NE5` Asia-North Europe 5 |
| `ServiceProforma` | 158 | `sequence`, `transit_days_from_previous`, `dwell_hours` (int) | NE5 call 4 |
| `Country` | 64 | `iso_code`, `region`, `sub_region` | `CN` |
| **Vessel and fleet** | | | |
| `VesselClass`, `VesselType` | 7 / 5 | `teu_capacity_min`, `teu_capacity_max` (int), `length_m`, `beam_m` (float) | 24,000 TEU class |
| `Vessel` | 167 | `imo_number`, `mmsi`, `call_sign`, `flag`, `teu_capacity`, `dwt`, `built_year` (int), `fuel_type`, `cii_rating` (A to E), `ets_scope` | Meridian Petrel |
| `Voyage` | 988 | `voyage_number`, `direction`, `routing_via` (SUEZ, CAPE...), `planned_departure`, `is_blank_sailing` (bool) | `NE5-2026W04-W` |
| `TransportCall` | 7,490 | `sequence` (int), `eta`, `etd`, `ata`, `atd` (ISO strings), `delay_hours` (float), `port_unlocode` | call 9 at Port Klang, +180.6 h |
| `CommercialVoyage`, `CommercialVoyageTransportCall` | 111 / 853 | `commercial_voyage_number` | `161W` |
| **Shipment and booking** | | | |
| `Booking` | 1,668 | `booking_number`, `document_status`, `submission_datetime`, `expected_departure_date`, `teu_count` (int) | `BK-2026-MRD-000001` |
| `Shipment` | 1,668 | `shipment_id`, `carrier_booking_reference`, `confirmation_datetime`, `status` (CONFIRMED, IN_TRANSIT, DISCHARGED, DELIVERED, CUSTOMS_HOLD, ROLLOVER_PENDING), `expected_arrival_date`, `estimated_duty_impact` (float) | `SHP-2026-AFA1-001651` |
| `ShipmentTransport`, `Transport` | 1,668 each | `is_under_shippers_responsibility` (bool); `sequence_number` (int) | |
| `ShipmentLocation`, `ShipmentCutOffTime` | 3,698 / 1,920 | `name`; `cut_off_datetime` | POL of SHP 000001 |
| `ShippingInstruction` | 1,668 | `si_number`, `document_status`, `is_shipped_onboard_type`, `is_electronic` (bool) | `SI-2026-000001-01` |
| `TransportDocument` | 1,635 | `document_number`, `issue_date`, `shipped_onboard_date`, `number_of_originals` (int), `port_of_discharge_unlocode`, `amendment_count` (int) | `MRDU26000586` |
| `DocumentParty`, `DisplayedAddress` | 3,598 / 1,162 | `name`; `address_line_1` to `address_line_4` | OS on BK-2026-MRD-000001 |
| `Reference`, `ShipmentCarrierClauses`, `CarrierClause` | 412 / 1,066 / 8 | `reference_value`; `clause_id`, `clause_content` | `PO-LES168-37556` |
| `ValueAddedServiceRequest` | 223 | `name` | LASH on BK-2026-MRD-000014 |
| **Equipment and cargo** | | | |
| `Equipment` | 10,500 | `container_number`, `tare_weight`, `max_gross_weight` (float), `owner_code`, `reefer_controller` (reefers only) | `MRDU1103911`, ThermoLine TL-7 v2.3 |
| `UtilizedTransportEquipment`, `Seal` | 6,308 each | `cargo_gross_weight`, `vgm` (float), `vgm_submitted_datetime`, `is_shipper_owned` (bool); `seal_number` | |
| `RequestedEquipment`, `RequestedEquipmentEquipment` | 1,668 / 1,253 | `requested_equipment_units`, `confirmed_equipment_units` (int) | |
| `ActiveReeferSettings` | 481 | `temperature_min`, `temperature_max`, `humidity_min`, `humidity_max`, `ventilation_cfm`, `o2_percent`, `co2_percent` (float), `temperature_unit` | 2 to 8 C for vaccines |
| `ConsignmentItem`, `CargoItem`, `CargoLineItem` | 1,891 / 1,891 / 2,771 | `description`, `weight`, `volume` (float), `number_of_packages` (int); line items `cargo_line_item_id`, `hs_code_text`, `shipping_marks` | colour television receivers |
| `Commodity` | 46 | `commodity_name`, `commodity_type` (DRY, REEF, DG, OOG) | Automotive brake components |
| `HSCode` | 135 | `code`, `description`, `chapter`, `hs_level` (chapter, heading, subheading) | `8507.60` lithium-ion batteries |
| `DangerousGoods` | 149 | `un_number`, `imdg_class`, `packing_group`, `proper_shipping_name`, `ems_number`, `flash_point` (float) | `UN3480` |
| **Party and commercial** | | | |
| `Carrier` | 4 | `carrier_name`, `scac_code`, `smdg_code` | Meridian Line `MRDN` |
| `Party` | 903 | `party_kind` (consignee, shipper, customer, broker, customs authority, terminal operator, bank, insurer...), `lei`, `tax_id`, `address` | Delvaux Componenten B.V. |
| `PartyIdentifyingCode`, `PartyContactDetails` | 945 / 171 | `code_value`, `code_list_name` (LEI, SCAC, EORI...); `contact_name`, `email`, `phone` | |
| `Customer` | 171 | `account_name`, `account_code`, `industry`, `tier` (strategic, key, standard), `headquarters_country`, `annual_teu_volume` (int) | Albrecht Fahrwerk AG |
| `Contract`, `SLA` | 171 / 177 | `contract_number`, `valid_from`, `valid_to`, `contract_type`; `transit_time_days` (int), `on_time_target_pct`, `penalty_per_day_usd` (float) | `MRD-LES168-2026` |
| **Events and processes** | | | |
| `EquipmentEvent`, `TransportEvent`, `ShipmentEvent`, `OperationsEvent` | 11,865 / 6,625 / 3,665 / 7 | `event_id`, `event_datetime`, `event_created_datetime`, `description`; typed by `OF_TYPE` and `HAS_CLASSIFIER` (PLN, EST, ACT) | `NWCU1381696 loaded on ...` |
| `NotificationEvent` | 1,567 | `event_id`, `event_datetime`, `notification_type` (ARRIVAL_NOTICE, DELAY_NOTIFICATION, EXCEPTION_ALERT...), `channel` (API, EMAIL, EDI, PORTAL) | arrival notice |
| `WeatherEvent`, `GeopoliticalEvent`, `LaborDisruptionEvent`, `InfrastructureEvent`, `CongestionEvent`, `TariffChangeEvent` | 4 / 1 / 2 / 2 / 4 / 1 | `name`, `event_datetime`, `start_datetime`, type-specific fields (`weather_type`, `wind_speed_knots`, `geopolitical_type`, `average_wait_hours`, `previous_rate`, `new_rate`...) | Typhoon Haishen-26 |
| `DecisionEvent` | 16 | `decision_type` (REROUTE, BLANK_SAILING), `event_datetime`, `description` | Reroute NE2 via Cape of Good Hope |
| `ExceptionEvent` | 133 | `exception_type` (SHORT_SHIP, MISSING_VGM, DOC_MISMATCH, DAMAGE, REEFER_TEMP_DEVIATION, OVERWEIGHT, SEAL_BREACH, CUSTOMS_HOLD), `resolution_status` (RESOLVED, ESCALATED, OPEN, IN_PROGRESS), `severity`, `description` | B/L shows the wrong discharge port |
| `EquipmentFailureEvent`, `InspectionEvent` | 10 / 36 | `root_cause`; `inspection_type` (PRE_SHIPMENT, CONDITION_SURVEY, DAMAGE_SURVEY, CUSTOMS_PHYSICAL), `findings`, `pass_fail` | PTI of MRDU1103911 |
| `SLABreach`, `ClaimEvent` | 350 / 199 | `actual_value`, `target_value`, `penalty_amount` (float); `claim_amount` (float), `claim_currency`, `claim_status` | breach 41.2 days against 41 |
| **Vessel sharing agreements** | | | |
| `VesselSharingAgreement`, `VesselSharingAgreementPartner`, `VesselSharingAgreementType` | 2 / 5 / 3 | `vsa_name`; partners are joined to carriers by `IS_CARRIER` | Tidewater Cooperation |
| **Regulatory and compliance** | | | |
| `CustomsDeclaration` | 2,888 | `declaration_number`, `declaration_type`, `filing_regime` (US AMS, ISF 10+2, ICS2 ENS, import entry...), `filing_date`, `status` (FILED, RELEASED, CLEARED, HELD), `duty_assessed`, `duty_rate_pct` (float) | `ENS-NL-2026-000001` |
| `CustomsEvent` | 28 | `customs_event_type` (DUTY_ASSESSED, HELD, RELEASED) | duty assessed at the Section 301 rate |
| `ScreeningResult` | 1,700 | `screening_datetime`, `result` (CLEAR, POTENTIAL_MATCH, HIT), `disposition`, `match_score` (float), `match_basis`, `screened_lists`, `matched_list` | |
| `SanctionsList`, `SanctionedEntity` | 4 / 31 | `issuing_authority`, `jurisdiction`; `entity_type`, `date_listed`, `reason` | VARNAK HOLDINGS LIMITED |
| `TariffSchedule`, `PreferentialRate`, `TradeAgreement` | 171 / 210 / 7 | `country`, `hs_code`, `origin_scope`, `mfn_duty_rate` (float), `effective_date`; `preferential_duty_rate`, `rule_of_origin_type` | US 301 on 8507.60 at 50% |
| `Certificate` | 225 | `certificate_type` (ORIGIN, PHYTO, HEALTH), `certificate_number`, `issue_date`, `expiry_date` | |
| **Finance and insurance** | | | |
| `Invoice`, `Charge` | 1,668 / 4,567 | `invoice_number`, `invoice_type`, `total_value` (float), `currency`, `due_date`, `payment_status`; `charge_name`, `charge_type` (BAS, BAF, EUS for EU ETS, RSC), `amount` | `MRD-INV-2026-000001` |
| `PaymentEvent`, `LetterOfCredit` | 198 / 44 | `payment_type` (OVERDUE_NOTICE, PENALTY_CHARGED), `amount`; `lc_number`, `lc_type`, `amount`, `expiry_date` | `LC-2026-000114` |
| `InsuranceCertificate` | 387 | `certificate_number`, `coverage_type` (ICC_A, ICC_C), `insured_value` (float), `currency` | `MC-2026-000002` |

The 30 small DCSA and SMDG code-list labels (`EquipmentEventType`, `PortCallStatusType`, `SMDGDelayReason`, `ISOEquipmentCode`, `PackageCode`, `Incoterm`, `CutOffTime`, `PartyFunction` and so on) each carry `<x>_code`, `<x>_name` and `<x>_description`.

The enterprise layer adds 4 business units, 14 departments, 38 teams, 60 roles, 1,004 employees, 26 processes with 112 steps, 26 SOPs, 13 systems with 21 datasets, 14 regulations with 47 requirements, 8 internal policies, 40 controls, 22 risks, 11 KPIs, 5 audits with 6 findings and remediations, and 5,368 work items.

## Edges

The most used edge types by domain. There are 194 edge types in all.

| Type | From | To | Count | Properties |
|---|---|---|---|---|
| `ON_TRADE_LANE`, `OPERATED_BY`, `UNDER_VSA` | Service | TradeLane, Carrier, VesselSharingAgreement | 21 / 21 / 17 | |
| `OF_SERVICE`, `CALLS_AT`, `TRANSITS` | ServiceProforma | Service, Port, MaritimeChokepoint | 158 / 158 / 104 | `routing` on `TRANSITS` |
| `CONNECTS`, `BORDERED_BY` | MaritimeChokepoint | Port, Country | 23 / 25 | |
| `CONNECTED_TO` | Port | Port | 70 | `distance_nm` |
| `AT_PORT`, `IN_COUNTRY` | Terminal, Facility, TransportCall, CustomsEvent; Port, Address, SanctionedEntity | Port; Country | 7,613 / 332 | |
| `OF_CLASS`, `OF_VESSEL_TYPE`, `FLAGGED_IN`, `OWNED_BY` | Vessel | VesselClass, VesselType, Country, Party | 167 each | |
| `ON_SERVICE`, `PERFORMED_BY` | Voyage | Service, Vessel | 988 each | |
| `PART_OF`, `AT_PORT`, `AT_TERMINAL`, `HAS_STATUS`, `NEXT` | TransportCall | Voyage, Port, Terminal, PortCallStatusType, TransportCall | 7,490 / 7,490 / 6,606 / 7,490 / 6,502 | |
| `BOOKED_BY`, `ORIGIN`, `DESTINATION`, `ON_VOYAGE`, `ON_VESSEL`, `CARRIED_BY`, `UNDER_INCOTERM` | Booking | Party, Port, Port, Voyage, Vessel, Carrier, Incoterm | 1,668 each | |
| `ON_BOOKING` | RequestedEquipment, DocumentParty, Commodity, Reference, ValueAddedServiceRequest | Booking | 7,569 | |
| `FROM_BOOKING` | Shipment | Booking | 1,668 | |
| `OF_SHIPMENT`, `VIA_TRANSPORT`, `LOAD_AT`, `DISCHARGE_AT` | ShipmentTransport, ShipmentLocation, ShipmentCutOffTime; ShipmentTransport; Transport | Shipment; Transport; TransportCall | 7,286 / 1,668 / 1,668 / 1,668 | |
| `FOR_SHIPMENT` | ShippingInstruction, CustomsDeclaration, Invoice, Certificate, LetterOfCredit | Shipment | 6,493 | |
| `FROM_SI`, `ISSUED_BY` | TransportDocument | ShippingInstruction, Carrier | 1,635 each | |
| `ON_TD`, `ON_SI`, `REFERS_TO`, `HAS_FUNCTION` | DocumentParty | TransportDocument, ShippingInstruction, Party, PartyFunction | 3,528 / 3,598 / 3,598 / 3,598 | |
| `IN_SHIPMENT`, `USES`, `HAS_SEAL`, `HAS_REEFER_SETTINGS` | UtilizedTransportEquipment | Shipment, Equipment, Seal, ActiveReeferSettings | 6,308 / 6,308 / 6,308 / 481 | |
| `IN_EQUIPMENT`, `ON_TRANSPORT_DOCUMENT` | ConsignmentItem | UtilizedTransportEquipment, TransportDocument | 6,351 / 1,852 | |
| `PART_OF`, `CLASSIFIED_AS` | CargoItem | ConsignmentItem, HSCode | 1,891 each | |
| `IN_CARGO_ITEM`, `CLASSIFIED_AS`, `ORIGIN_COUNTRY` | CargoLineItem | CargoItem, HSCode, Country | 2,771 each | |
| `OF_CARGO` | DangerousGoods | CargoItem | 149 | |
| `IN_HEADING` | HSCode | HSCode | 104 | |
| `ALLOCATED_EQUIPMENT`, `OF_REQUEST` | RequestedEquipmentEquipment | Equipment, RequestedEquipment | 1,253 each | |
| `IS_PARTY`, `WITH_CUSTOMER`, `WITH_CARRIER`, `FOR_TRADE_LANE` | Customer; Contract | Party; Customer, Carrier, TradeLane | 175 / 171 each | |
| `OF_CONTRACT`, `FOR_ORIGIN`, `FOR_DESTINATION` | SLA | Contract, Port, Port | 177 each | |
| `HAS_CODE` | Party, SanctionedEntity | PartyIdentifyingCode | 948 | |
| `OWNED_BY` | Party | Party | 3 | `ownership_pct` |
| `FOR_EQUIPMENT`, `AT_TRANSPORT_CALL`, `AT_LOCATION`, `OF_TYPE` | EquipmentEvent | Equipment, TransportCall, Location, EquipmentEventType | 11,865 / 11,849 / 11,865 / 11,865 | |
| `AT_TRANSPORT_CALL`, `HAS_DELAY_REASON` | TransportEvent | TransportCall, SMDGDelayReason | 6,625 / 857 | |
| `ABOUT_BOOKING`, `ABOUT_SI`, `ABOUT_TD` | ShipmentEvent | Booking, ShippingInstruction, TransportDocument | 1,687 / 323 / 1,655 | |
| `ABOUT_SHIPMENT`, `SENT_BY`, `SENT_TO` | NotificationEvent | Shipment, Party, Party | 1,583 / 1,567 / 1,567 | |
| `CAUSED` | Weather, Geopolitical, Tariff, Labor, Infrastructure, Congestion, EquipmentFailure events | Congestion, Decision, Transport, Customs, Exception events | 327 | |
| `TRIGGERED` | Decision, Transport, Shipment, Exception, Equipment, Customs, Tariff events; SLABreach | Decision, Exception, Transport, Notification, Inspection events; ClaimEvent | 1,868 | |
| `CAUSED_BY` | SLABreach; CustomsEvent; ExceptionEvent | DecisionEvent, TransportEvent, ExceptionEvent; ExceptionEvent, TariffChangeEvent; ScreeningResult | 383 | |
| `RESOLVED_BY`, `ESCALATED_TO`, `FOUND` | ExceptionEvent; ExceptionEvent; InspectionEvent | ShipmentEvent, CustomsEvent; ClaimEvent; ExceptionEvent | 42 / 15 / 26 | |
| `AFFECTED`, `REGARDING_VOYAGE`, `REGARDING_SERVICE`, `DECIDED_BY` | DecisionEvent | Shipment, Voyage, Service, Party | 116 / 44 / 16 / 16 | |
| `AFFECTS_CHOKEPOINT`, `AFFECTED_AREA`, `AFFECTED_REGION`, `AFFECTED_TRADE_LANE` | Weather, Geopolitical events | MaritimeChokepoint, Port, Country, TradeLane | 5 / 12 / 5 / 4 | |
| `AFFECTS_HSCODE`, `AFFECTS_ORIGIN`, `AFFECTS_DESTINATION`, `SUPERSEDES`, `ESTABLISHES` | TariffChangeEvent | HSCode, Country, Country, TariffSchedule, TariffSchedule | 6 / 1 / 1 / 6 / 6 | |
| `ON_SHIPMENT` | ExceptionEvent, SLABreach, ClaimEvent, Charge, ScreeningResult, PaymentEvent, InspectionEvent, Reference, ShipmentCarrierClauses | Shipment | 8,661 | |
| `ON_EQUIPMENT`, `ON_DOCUMENT` | ExceptionEvent, InspectionEvent; ExceptionEvent | Equipment; TransportDocument | 78 / 20 | |
| `OF_SLA` | SLABreach | SLA | 350 | |
| `CLAIMED_UNDER`, `FILED_BY`, `AGAINST`, `FOR_EQUIPMENT` | ClaimEvent | InsuranceCertificate, Party, Party, Equipment | 8 / 199 / 203 / 15 | |
| `IN_AGREEMENT`, `IS_CARRIER`, `COVERS_TRADE_LANE`, `OF_VSA_TYPE` | VSA partner; VesselSharingAgreement | VesselSharingAgreement, Carrier; TradeLane, type | 5 / 5 / 6 / 2 | |
| `FILED_BY`, `FILED_AT`, `CLASSIFIES_AS`, `UNDER_REGULATION` | CustomsDeclaration | Party, Port, HSCode, Regulation | 2,888 / 2,888 / 4,665 / 1,455 | |
| `FOR_DECLARATION`, `PERFORMED_BY` | CustomsEvent | CustomsDeclaration, Party | 28 each | |
| `FOR_PARTY`, `ON_SHIPMENT`, `MATCHED_ENTITY` | ScreeningResult | Party, Shipment, SanctionedEntity | 1,700 / 1,700 / 140 | |
| `ON_LIST` | SanctionedEntity | SanctionsList | 31 | |
| `FOR_COUNTRY`, `FOR_HSCODE`; `UNDER_AGREEMENT` | TariffSchedule, PreferentialRate | Country, HSCode; TradeAgreement | 171 / 381 / 210 | |
| `HAS_SIGNATORY` | TradeAgreement | Country | 50 | |
| `SUBJECT_TO` | Vessel | Regulation | 387 | |
| `REQUIRES_FOR_HSCODE`, `APPLIES_IN` | Regulation | HSCode, Country | 10 / 102 | |
| `REQUIRED_BY` | CarrierClause | Regulation | 8 | |
| `ISSUED_TO`, `ISSUED_BY` | Invoice | Party | 1,668 each | |
| `ON_SHIPMENT`, `ON_TRANSPORT_DOCUMENT`, `LEVIED_BY`, `UNDER_REGULATION` | Charge | Shipment, TransportDocument, Carrier, Regulation | 4,567 / 4,479 / 4,567 / 1,516 | |
| `FOR_INVOICE`, `FROM_PARTY`, `TO_PARTY` | PaymentEvent | Invoice, Party, Party | 198 each | |
| `BENEFICIARY`, `ISSUED_BY`, `REQUIRES_DOCUMENT` | LetterOfCredit | Party, Party, TransportDocument | 44 each | |
| `COVERS_SHIPMENT`, `ISSUED_BY` | InsuranceCertificate | Shipment, Party | 387 each | |
| `RECORDED_IN` | every operational record | Dataset | 68,811 | |
| `ABOUT`, `INSTANCE_OF`, `ASSIGNED_TO`, `NEXT` | WorkItem | record, ProcessStep, Employee, WorkItem | 5,368 / 5,368 / 5,368 / 3,943 | |

## Stories in the data

1. **Typhoon Haishen-26 and the wrong discharge port.** The typhoon (11 to 16 August 2026) closes Shanghai. Network planning reroutes `NE3-2026W22-W` and `NE5-2026W22-W` to discharge at Busan. Six bills of lading still show Shanghai as the port of discharge, so six `DOC_MISMATCH` exceptions are raised. Each is resolved by a reissued B/L (`RESOLVED_BY` a ShipmentEvent), which triggers a customer notice. Three of those shipments then miss their SLA transit time, including two for Albrecht Fahrwerk AG at USD 9,000 each. Audit finding `f_bl_recall` notes that reissued B/Ls went out before all originals were surrendered. Chain: `WeatherEvent -> CongestionEvent -> DecisionEvent -> ExceptionEvent -> ShipmentEvent -> NotificationEvent -> Shipment <- SLABreach -> SLA -> Contract -> Customer` (11 hops).
2. **US Section 301 tariff rise on cargo already at sea.** On 2026-10-20 the USTR raises duties on China-origin lithium-ion batteries (8507.60), solar modules (8541.43) and flat-rolled steel (7208 to 7210) from 25 to 50 percent, effective 2026-11-20. 19 shipments that are still at sea or booked arrive after that date with affected China-origin cargo lines, for three customers: Lakeshore Energy Storage (12 shipments, about USD 1.83M extra duty), Ironvale Steel Trading (6) and Valparo Metals (1). 17 customs events record duty assessed at the new rate. The rush to ship before the deadline congests the yards at Shanghai, Ningbo and Yantian and leads to a late blank sailing on the transpacific `TP9` service, which leaves 12 shipments with status `ROLLOVER_PENDING`.
3. **Red Sea attacks, Cape rerouting and blank sailings.** Renewed attacks in March 2026 close Bab el-Mandeb to Meridian. Six Suez services (`NE2`, `NE5`, `SE2`, `SE3`, `ME1`, `ME2`) switch to the Cape of Good Hope. The longer loop forces blank sailings, and 19 shipments on those sailings are rolled to a later voyage. The Cape decisions cause 299 SLA breaches, with penalties led by Ruixiang Freight (66 breaches, USD 1.12M), Quarrytown Steel Trading (47) and Albrecht Fahrwerk (37). Flagship shipment `SHP-2026-AFA1-001651` (Albrecht brake parts, Hamburg to Shanghai on `NE5-2026W04-W`) was already sailing when the decision came. Its voyage turned at Le Havre for the Cape and reached Port Klang and Shanghai about 180 hours late. It was delivered but breached its SLA.
4. **Sanctions hit through ownership.** On 2026-09-18 Varnak Holdings Ltd (Cyprus) is added to the OFAC, EU and UK lists. It owns 62 percent of Delvaux Componenten B.V. and 55 percent of Lindmark Electronics AB, two consignees on shipments booked by Shenghua Microdevices. The listed entity shares its LEI with Varnak's `Party` node (`HAS_CODE`), and ownership runs through `Party -[:OWNED_BY {ownership_pct}]-> Party`. Five shipments were screened clear by name at booking. The rescreen after the list update raised five hits, and all five shipments are now `CUSTOMS_HOLD` with open or escalated exceptions. Audit findings `f_ownership` (ownership screening by name only) and `f_rescreen` (rescreen two days late) point at the controls that failed.
5. **Reefer firmware fault to an insurance claim.** Reefer `MRDU1103911` carries Halvorsen Biologics vaccines (2 to 8 C) from Aarhus to Singapore on `SHP-2026-HBA1-000634`. Its pre-trip inspection passed but noted that controller ThermoLine TL-7 v2.3 is listed in maker bulletin MB-2026-07 (defrost termination fault), with the upgrade deferred. On 2026-09-02 the defrost cycle fails to end, the temperature exception escalates to a cargo claim of EUR 1,733,733 under survey, and the claim is made under an Aldermoor Marine Insurance certificate. Eight failures of TL-7 v2.3 controllers are recorded over the year. Four TL-7 v2.3 containers are on cargo that is at sea or booked now. Audit finding `f_firmware` says the bulletin was never applied.

Background patterns: 347 SLA breaches worth USD 3,573,250 in penalties, mostly from the Red Sea; congestion at Singapore (April to May), Rotterdam (June to August) and the Chinese export ports before the tariff (October to November); strikes in Belgium; a canal lock outage; and routine exceptions (29 missing VGM, 19 damage, 14 document mismatch, 8 overweight, 8 seal breach, 3 misdeclared cargo).

## Questions it answers

All of these are in [`queries.cypher`](queries.cypher).

1. Which services are planned through Bab el-Mandeb, and how many proforma legs cross it? (6 rows)
2. What is the port rotation of the flagship voyage `NE5-2026W04-W`, with planned and actual arrival? (10)
3. Where are the containers of in-transit shipments loaded in November, on which vessel, voyage and load port? (25)
4. Typhoon chain, 11 hops: typhoon to congestion to reroute to B/L mismatch to reissue to notice to shipment to SLA breach to customer. (3)
5. Tariff exposure (the turingdb-shipping README query, adapted): shipments carrying China-origin lines under the affected HS codes that arrive after the new rate applies. (42)
6. Tariff exposure by customer and contract, with the estimated extra duty. (3)
7. Red Sea cascade, 8 hops: attacks to Cape reroute to blank sailing to rolled cargo to the customer who booked it. (19)
8. Red Sea cost to customers: SLA breaches caused by the Cape reroute decisions, penalties per account. (15)
9. Blast radius if the Strait of Malacca closed today: services through it and the shipments at sea on them, with TEU and cargo value. (7)
10. Sanctions hit through ownership, 10 hops: list to listed entity to shared LEI to holding to consignee to screening to exception to customs event to declaration to shipment. (5)
11. Reefer failure to cargo claim: PTI remark, failure root cause, temperature exception, claim and insurer. (4)
12. Reefer exposure now: containers with the faulty controller firmware on cargo that is booked or at sea. (4)
13. Root causes of Albrecht Fahrwerk's SLA breaches, walking back up to three causal steps (`[:CAUSED|TRIGGERED*1..3]`). (4)
14. Shipments stuck behind port congestion: congestion to delayed arrival to the discharge call to shipments and customers. (4)
15. Compliance trace for SOLAS VGM: regulation to requirement to control to process step to work item to the late-VGM exception and the person who handled it. (25)
16. Audit findings by regulation, with the remediation and the person accountable for it. (9)
17. CBAM trace: covered HS chapters down to the declared subheadings, the import declarations and the customers importing them. (15)
18. VSA capacity in October: slot capacity per partner carrier on each vessel sharing agreement. (5)
19. Where the hours go: steps ranked by staff hours spent, with SLA breaches, work still open and the people doing it. (15)
20. Who is working the customs holds: open work items on hold exceptions with step, system, person, role and department. (13)

More to try:
- Which open shipments have a consignee whose owner is on any sanctions list, whatever the ownership share? (`Party -[:OWNED_BY]-> Party -[:HAS_CODE]-> PartyIdentifyingCode <-[:HAS_CODE]- SanctionedEntity`)
- Which letters of credit require a B/L that was amended after the typhoon?
- Which voyages carry the most dangerous goods through a chokepoint with an active geopolitical event?
- Which customers would lose a preferential rate if the origin of a cargo line were moved from Viet Nam to China?
- Which vessels with a CII rating of D or E sail most often under EU ETS scope?

## How it links to the enterprise layer

- The 26 workflows of the turingdb-shipping repo (`docs/workflows.md`) are the 26 `BusinessProcess` nodes `wf01` to `wf26`, with the same names and step order (112 steps). Each step has a role, a system, an SOP, and the datasets it reads and writes. Core processes hand off to each other (`HANDS_OFF_TO`), for example booking to B/L issue to invoicing.
- Every operational record has `RECORDED_IN` to a dataset (bookings, voyage schedule, vessel events, equipment moves, transport documents, customs filings, screening results, reefer telemetry, billing, disruption log, SLA register...). From any record you can reach its system (`HOLDS`), the steps that read or write it, the controls on those steps and the regulations behind them.
- 5,368 work items are attached to real records: bookings, B/Ls, customs filings, screenings, invoices, exceptions, SLA breaches, voyages and disruption events. Work items on story records follow the story timeline; for example, the tariff exposure reviews open from 2026-10-21. Every work item is `ASSIGNED_TO` an employee and records `hours_taken`, `sla_breached` and `status`.
- Exceptions, customs events, inspections and claims link to parties and, through work items, to the employees who handled them, who link to teams, roles and departments.
- `Charge -[:UNDER_REGULATION]-> Regulation` marks EU ETS surcharges, and `CustomsDeclaration -[:UNDER_REGULATION]-> Regulation` links each filing to AMS, ISF, ICS2, CBAM or Section 301.
- Audits test controls (`TESTED`); findings are raised against a control (`AGAINST`) and addressed by a remediation with an owner.
- People run every step. Each `ProcessStep` is `PERFORMED_BY` a role and carries an `automatable` flag for work the company thinks software could do. Query 19 ranks the steps by staff hours, SLA breaches and open work.
- Opportunities for an agent here include booking intake, checking B/Ls against the voyage after a reroute, screening parties through their owners, finding cargo exposed to a new tariff, watching reefer telemetry, and walking an SLA breach back to its root cause.

## Write-back examples

The graph ships with no agents. Register your agent first as an `Agent` node, for example `(g:Agent {code: "my_agent"})`, as shown in [building agents](../../docs/building-agents.md). Then it can record what it did.

Your agent records a tariff exposure review for a shipment that is still at sea:

```python
c.set_graph("global_shipping")
c.new_change()
c.query('MATCH (g:Agent {code: "my_agent"}), (st:ProcessStep {code: "wf21_s2"}), '
        '(s:Shipment {shipment_id: "SHP-2026-IST1-001001"}), (k:Control {code: "ctl_tariff_watch"}) '
        'CREATE (a:AgentAction {sid: "act:my-001", name: "Tariff exposure SHP-2026-IST1-001001", kind: "flag", '
        'summary: "China-origin 7208.10 steel arriving after 2026-11-20; Section 301 rate 50 percent applies", '
        'outcome: "customer briefing proposed", at: "2026-11-30T13:00:00", confidence: 0.9, review_status: "pending_review"})'
        '-[:TAKEN_BY]->(g), (a)-[:FOR_STEP]->(st), (a)-[:ON]->(s), (a)-[:CITES]->(k)')
c.query("CHANGE SUBMIT")
c.checkout("main")
```

The node and its edges are created in one statement, so the change needs no `COMMIT` and adds a single commit to the graph. Put everything one run of your agent writes into one change like this, rather than one change per action (see [building agents](../../docs/building-agents.md#keep-the-history-small)).

Other useful writes:
- A sanctions hold proposal: `AgentAction {kind: "hold"}` on a `ScreeningResult`, citing `ctl_screen_ownership` and the OFAC 50 percent rule requirement.
- A firmware recall: `AgentAction {kind: "recall"}` on each `Equipment` with `reefer_controller: "ThermoLine TL-7 v2.3"`, citing `ctl_firmware_bulletin`.
- A rebooking: a new `ShipmentEvent` on the rolled `Booking` with `ABOUT_BOOKING`, and a `NotificationEvent` it `TRIGGERED` to the customer's party.
- An open `WorkItem {status: "open"}` with `INSTANCE_OF` the step and `ASSIGNED_TO` an employee, when your agent hands work back.

## Caveats

- Additions to the repo schema, used where the repo has no edge for the concept: `ClaimEvent -[:CLAIMED_UNDER]-> InsuranceCertificate`, `ExceptionEvent -[:CAUSED_BY]-> ScreeningResult`, `SanctionedEntity -[:HAS_CODE]-> PartyIdentifyingCode`, `Party -[:OWNED_BY {ownership_pct}]-> Party`, `CustomsDeclaration` and `Charge -[:UNDER_REGULATION]-> Regulation`, and `CarrierClause -[:REQUIRED_BY]-> Regulation`. Added properties include `Shipment.status`, `expected_arrival_date` and `estimated_duty_impact`; `Voyage.routing_via`, `planned_departure` and `is_blank_sailing`; `TransportCall.delay_hours` and `port_unlocode`; `Vessel.cii_rating` and `ets_scope`; and `Equipment.reefer_controller`.
- `ScreeningResult.result` is a string (CLEAR, POTENTIAL_MATCH, HIT). TuringDB keeps one type per property name across the graph, so no other node uses `result` as a number.
- All dates are ISO strings. They compare correctly as strings (`tc.ata > tc.eta`, `s.expected_arrival_date >= '2026-11-20'`).
- The network is a sample of Meridian's: 21 services and 167 vessels, about 1,650 shipments for the year rather than millions. Shipment volumes per voyage are therefore small; capacity figures (`slot_capacity_teu`) come from vessel classes, not from booked cargo.
- Port coordinates, transit days and distances are approximate. Duty rates on `TariffSchedule` are illustrative, apart from the Section 301 rates of the story.
- Container counts per shipment and weights are sampled per commodity; VGM is the cargo plus tare weight with small noise.
