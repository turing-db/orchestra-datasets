// 1. Where are the deposits? Accounts and balances by region (2 hops)
MATCH (a:Account)-[:DOMICILED_AT]->(b:Branch)-[:IN_REGION]->(r:Region)
RETURN r.name AS region, count(DISTINCT b) AS branches, count(a) AS accounts, round(sum(a.balance)) AS balance_gbp
ORDER BY balance_gbp DESC;

// 2. Money flow by payment type over 900k transfers (1 hop)
// The source data keeps ordinary payments at 10-500 GBP; everything larger is fraud or a planted wire.
MATCH (:Account)-[t:TRANSFER]->()
RETURN t.description AS description, t.channel AS channel, count(t) AS transfers,
       round(sum(t.amount)) AS total_gbp, sum(CASE WHEN t.is_fraud THEN 1 ELSE 0 END) AS flagged_fraud
ORDER BY total_gbp DESC;

// 3. Cycle detection from a seed: every 4- to 7-hop transfer cycle back to account 37356 (4-7 hops)
// Unfiltered, this walks the full 900k-edge graph (about 9 transfers per account per direction).
MATCH p = (a:Account {account_idx: 37356})-[:TRANSFER*4..7]->(a)
RETURN length(p) AS hops, [n IN nodes(p) | n.account_idx] AS ring,
       [r IN relationships(p) | r.amount] AS amounts
ORDER BY hops
LIMIT 25;

// 4. Fraud ring sweep: all 4- to 7-hop cycles of high-value transfers that no AML case covers (4-7 hops)
// These are the planted rings that monitoring missed.
MATCH p = (a:Account)-[:TRANSFER*4..7]->(a)
WHERE all(r IN relationships(p) WHERE r.amount > 5000.0)
  AND NOT EXISTS { MATCH (a)<-[:CONCERNS_ACCOUNT]-(:AmlCase) }
RETURN length(p) AS ring_size, count(DISTINCT a) AS accounts_in_unworked_rings,
       collect(DISTINCT a.account_idx)[0..8] AS sample_accounts
ORDER BY ring_size;

// 5. Mule herd: which device is shared by the most customers, and how much did their accounts receive? (5 hops)
MATCH (d:Device)<-[:USES_DEVICE]-(m:Customer)
WITH d, count(DISTINCT m) AS users
WHERE users >= 5
MATCH (d)<-[:USES_DEVICE]-(m:Customer)-[:HOLDS_ACCOUNT]->(ma:Account)<-[t:TRANSFER]-(va:Account)<-[:HOLDS_ACCOUNT]-(v:Customer)
RETURN d.code AS device, d.emulator AS emulator, users AS customers_on_device,
       count(DISTINCT ma) AS mule_accounts, count(DISTINCT v) AS payers, round(sum(t.amount)) AS received_gbp,
       min(m.customer_since) AS first_onboarded, max(m.customer_since) AS last_onboarded;

// 6. Follow the herd's money into a source fraud cycle (9 to 12 hops)
// Device -> mule -> mule account -> 1-2 herd transfers (not cycle hops) -> account that sits on a high-value 4-7 hop cycle.
MATCH (d:Device)<-[:USES_DEVICE]-(c:Customer)
WITH d, count(DISTINCT c) AS users
WHERE users >= 10
MATCH (d)<-[:USES_DEVICE]-(:Customer)-[:HOLDS_ACCOUNT]->(m:Account)-[tr:TRANSFER*1..2]->(e:Account)
WHERE all(r IN tr WHERE r.amount < 9990.0)
WITH DISTINCT e
MATCH p = (e)-[:TRANSFER*4..7]->(e)
WHERE all(r IN relationships(p) WHERE r.amount > 5000.0 AND r.is_fraud)
RETURN e.account_idx AS entry_account, length(p) AS ring_size,
       [n IN nodes(p) | n.account_idx] AS ring, [r IN relationships(p) | r.description] AS descriptions;

// 7. Blast radius of the herd device: victims, claims, reimbursements and complaints (6 hops)
MATCH (d:Device)<-[:USES_DEVICE]-(c:Customer)
WITH d, count(DISTINCT c) AS users
WHERE users >= 10
MATCH (d)<-[:USES_DEVICE]-(m:Customer)-[:HOLDS_ACCOUNT]->(ma:Account)<-[:PAID_TO]-(cl:Claim)-[:CLAIMANT]->(v:Customer)
OPTIONAL MATCH (cl)<-[:ABOUT_CLAIM]-(cmp:Complaint)
RETURN ma.account_number AS mule_account, m.name AS mule, count(DISTINCT v) AS victims,
       sum(CASE WHEN v.age >= 70 THEN 1 ELSE 0 END) AS victims_over_70,
       round(sum(cl.amount)) AS claimed_gbp, round(sum(cl.reimbursed)) AS reimbursed_gbp,
       count(DISTINCT cmp) AS complaints, ma.status AS account_status
ORDER BY claimed_gbp DESC;

// 8. APP victim to the banker who opened the mule account (8 hops)
// Dorothy Pennington's claim -> receiving account -> its holder -> onboarding review with a failed check
// -> who approved the override -> their branch; and was the approver the same person who opened the account?
MATCH (v:Customer {name: "Dorothy Pennington"})<-[:CLAIMANT]-(cl:Claim)-[:PAID_TO]->(ma:Account)<-[:HOLDS_ACCOUNT]-(mule:Customer)
      <-[:OF_CUSTOMER]-(k:KycReview)-[:APPROVED_BY]->(e:Employee)-[:WORKS_AT]->(b:Branch),
      (ma)-[:OPENED_BY]->(opener:Employee)
RETURN cl.code AS claim, cl.amount AS amount, cl.decision AS decision, ma.account_number AS receiving_account,
       ma.opened_date AS opened, mule.name AS holder, k.flag AS kyc_flag, k.override_reason AS override_reason,
       e.name AS override_approved_by, opener.name AS account_opened_by, b.name AS branch,
       e.code = opener.code AS same_person;

// 9. Root cause of the missed structuring: rule versions, the change that produced each, and alerts fired (3 hops)
MATCH (r:Rule {code: "TM-STR-01"})<-[:VERSION_OF]-(v:RuleVersion)
OPTIONAL MATCH (v)<-[:FIRED_UNDER]-(al:Alert)
OPTIONAL MATCH (v)<-[:PRODUCED]-(cr:ChangeRequest)-[:APPROVED_BY]->(ap:Employee)
RETURN v.version AS version, v.effective_from AS from_date, v.effective_to AS to_date, v.threshold_amount AS threshold,
       v.window_days AS window_days, count(DISTINCT al) AS alerts, cr.code AS change, cr.test_evidence AS tested,
       cr.raised_at AS raised, cr.approved_at AS approved, ap.name AS approved_by
ORDER BY from_date;

// 10. Lookback: structuring credits since the change that no structuring alert covered (1 hop + negative pattern)
MATCH (s:Account)-[t:TRANSFER]->(a:Account)
WHERE t.description = "structuring deposit below threshold" AND t.timestamp >= "2024-03-14"
  AND NOT EXISTS { MATCH (a)<-[:ON_ACCOUNT]-(al:Alert) WHERE al.rule_code = "TM-STR-01" }
RETURN CASE WHEN t.amount > 9990.0 THEN "single 9,999 GBP credits inside source fraud cycles"
            ELSE "three credits of about 3,200 GBP in 3 days" END AS pattern,
       count(t) AS missed_credits, count(DISTINCT a) AS accounts, round(sum(t.amount)) AS total_gbp,
       min(t.timestamp) AS first_seen, max(t.timestamp) AS last_seen
ORDER BY first_seen;

// 11. From regulation to the broken change and the person who must fix it (10 hops)
// Regulation -> requirement -> control <- audit finding -> change request -> rule version -> rule,
// and finding <- remediation -> employee -> role.
MATCH (reg:Regulation)-[:HAS_REQUIREMENT]->(q:Requirement)-[:SATISFIED_BY]->(c:Control)<-[:AGAINST]-(f:AuditFinding)
      -[:CONCERNS]->(cr:ChangeRequest)-[:PRODUCED]->(v:RuleVersion)-[:VERSION_OF]->(r:Rule),
      (f)<-[:ADDRESSES]-(rem:RemediationAction)-[:ASSIGNED_TO]->(e:Employee)-[:HAS_ROLE]->(role:Role),
      (f)-[:RAISED_IN]->(au:Audit)
RETURN reg.name AS regulation, q.name AS requirement, c.name AS control, c.effectiveness AS effectiveness,
       f.code AS finding, f.severity AS severity, au.date AS audit_date, cr.code AS change, r.code AS rule, v.threshold_amount AS live_threshold,
       rem.name AS remediation, rem.due AS due, rem.status AS remediation_status, e.name AS owner, role.name AS owner_role;

// 12. PEP with an overdue EDD refresh and a linked company wiring money to high-risk corridors (7 hops)
MATCH (w:WatchlistEntry)<-[:MATCHED]-(s:ScreeningResult {status: "true_match"})-[:SCREENED]->(p:Customer)
      -[:UBO_OF]->(b:Customer)-[:HOLDS_ACCOUNT]->(a:Account)-[t:TRANSFER]->(x:ExternalAccount),
      (k:KycReview {status: "overdue"})-[:OF_CUSTOMER]->(p),
      (b)-[:MANAGED_BY]->(rm:Employee)
WHERE x.high_risk_corridor
RETURN p.name AS pep, w.category AS pep_position, b.name AS company, b.declared_turnover AS declared_turnover,
       k.due_date AS edd_due, rm.name AS relationship_manager, count(t) AS wires, round(sum(t.amount)) AS wired_gbp,
       collect(DISTINCT x.country) AS corridors, min(t.timestamp) AS first_wire, max(t.timestamp) AS last_wire;

// 13. The one alert on those wires: who closed it, under which rule, while the EDD review was overdue (8 hops)
MATCH (p:Customer {is_pep: true})-[:UBO_OF]->(b:Customer)-[:HOLDS_ACCOUNT]->(a:Account)<-[:ON_ACCOUNT]-(al:Alert)
      -[:FIRED_UNDER]->(v:RuleVersion)-[:VERSION_OF]->(r:Rule),
      (al)-[:CLOSED_BY]->(an:Employee)-[:HAS_ROLE]->(role:Role),
      (k:KycReview {status: "overdue"})-[:OF_CUSTOMER]->(b)-[:MANAGED_BY]->(rm:Employee)
RETURN b.name AS company, r.code AS rule, al.created_at AS alerted, al.amount AS amount, al.status AS status,
       al.disposition AS disposition, an.name AS closed_by, role.name AS closer_role, k.due_date AS edd_due, rm.name AS rm;

// 14. Sanctions exposure through ownership: a beneficial owner on the UK Sanctions List, 2-4 ownership layers up (7 hops)
// The person is not a customer; nobody screened them.
MATCH (p:Person)-[:OWNS*2..4]->(b:Customer)-[:HOLDS_ACCOUNT]->(a:Account)-[t:TRANSFER]->(x:ExternalAccount),
      (w:WatchlistEntry {list_name: "UK Sanctions List (OFSI)"})
WHERE w.name = p.name AND t.timestamp >= w.listed_on
  AND NOT EXISTS { MATCH (p)<-[:SCREENED]-(:ScreeningResult) }
RETURN p.name AS designated_owner, w.category AS regime, w.listed_on AS designated, b.name AS customer,
       count(t) AS payments_since_designation, round(sum(t.amount)) AS paid_gbp, collect(DISTINCT x.country) AS destinations;

// 15. Rule to alert to case to SAR to regulation to the accountable senior manager (10 hops)
MATCH (r:Rule)<-[:VERSION_OF]-(:RuleVersion)<-[:FIRED_UNDER]-(al:Alert)-[:GROUPED_IN]->(c:AmlCase)<-[:FROM_CASE]-(s:SAR)
      -[:FILED_UNDER]->(reg:Regulation)-[:HAS_REQUIREMENT]->(q:Requirement {code: "poca_s330"})-[:SATISFIED_BY]->(ctl:Control {code: "sar_timely"})
      -[:OWNED_BY]->(role:Role)<-[:HAS_ROLE]-(acc:Employee),
      (s)-[:APPROVED_BY]->(ap:Employee)
RETURN r.code AS rule, count(DISTINCT al) AS alerts, count(DISTINCT c) AS cases, count(DISTINCT s) AS sars,
       round(avg(s.days_from_case)) AS avg_days_case_to_sar, collect(DISTINCT ap.name)[0..3] AS approvers,
       reg.name AS regulation, role.smf AS accountable_function, acc.name AS accountable_person
ORDER BY sars DESC;

// 16. SAR with a refused DAML: what is held, on whose accounts, and how the funds got there (6 hops)
MATCH (d:DamlRequest {decision: "consent_refused"})-[:FOR_SAR]->(s:SAR)-[:FROM_CASE]->(c:AmlCase)-[:CONCERNS_ACCOUNT]->(a:Account)
      <-[t:TRANSFER]-(:Account)<-[:HOLDS_ACCOUNT]-(payer:Customer)
RETURN s.code AS sar, d.decided_at AS refused_on, d.moratorium_end AS moratorium_end, d.held_amount AS held_gbp,
       c.typology AS typology, count(DISTINCT a) AS accounts, count(DISTINCT payer) AS distinct_payers,
       round(sum(t.amount)) AS inbound_gbp
ORDER BY inbound_gbp DESC
LIMIT 10;

// 17. Consumer Duty trace: FOS-upheld complaints about declined APP claims, back to the failing control and regulation (7 hops)
MATCH (fos:FosCase {outcome: "upheld"})-[:REFERS]->(cmp:Complaint)-[:ABOUT_CLAIM]->(cl:Claim)-[:CLAIMANT]->(v:Customer),
      (cl)-[:UNDER]->(reg:Regulation)-[:HAS_REQUIREMENT]->(q:Requirement)-[:SATISFIED_BY]->(ctl:Control {code: "app_vuln"})<-[:AGAINST]-(f:AuditFinding)
WHERE cl.decision = "declined_gross_negligence"
RETURN v.name AS customer, v.age AS age, cl.code AS claim, cl.vulnerability_assessed AS vulnerability_assessed,
       fos.award AS award, fos.decided_at AS fos_decided, reg.name AS regulation, q.name AS requirement, ctl.name AS control, f.code AS finding
ORDER BY fos_decided;

// 18. Insider risk: branch bankers who approved their own IDV overrides, and what those accounts received (5 hops)
MATCH (k:KycReview {override: true})-[:APPROVED_BY]->(e:Employee)<-[:REVIEWED_BY]-(k),
      (k)-[:OF_CUSTOMER]->(c:Customer)-[:HOLDS_ACCOUNT]->(a:Account),
      (e)-[:WORKS_AT]->(b:Branch)
OPTIONAL MATCH (a)<-[cl:PAID_TO]-(:Claim)
RETURN e.name AS banker, b.name AS branch, count(DISTINCT k) AS self_approved_overrides,
       count(DISTINCT c) AS customers, count(cl) AS app_claims_against_their_accounts
ORDER BY app_claims_against_their_accounts DESC, self_approved_overrides DESC
LIMIT 10;

// 19. Capital: RWA by product in the Q4 2024 COREP credit risk return, submitted to the PRA (3 hops)
MATCH (p:Product)<-[:OF_PRODUCT]-(f:CreditFacility)-[:REPORTED_IN]->(r:CapitalReturn)-[:SUBMITTED_TO]->(a:Authority)
WHERE r.period_end = "2024-12-31"
RETURN r.code AS return_code, a.name AS submitted_to, p.name AS product, count(f) AS facilities,
       round(sum(f.exposure)) AS exposure_gbp, round(sum(f.rwa)) AS rwa_gbp,
       sum(CASE WHEN f.ifrs9_stage = 3 THEN 1 ELSE 0 END) AS stage_3
ORDER BY rwa_gbp DESC;

// 20. Where the hours go: steps ranked by staff hours spent, with SLA breaches, work still open and the people doing it (3 hops)
MATCH (p:BusinessProcess)-[:HAS_STEP]->(s:ProcessStep)<-[:INSTANCE_OF]-(w:WorkItem)-[:ASSIGNED_TO]->(e:Employee)
RETURN p.name AS process, s.name AS step, s.automatable AS automatable, count(w) AS work_items,
       round(sum(w.hours_taken)) AS hours_spent, sum(CASE WHEN w.sla_breached THEN 1 ELSE 0 END) AS sla_breached,
       sum(CASE WHEN w.status <> "done" THEN 1 ELSE 0 END) AS still_open, count(DISTINCT e) AS people
ORDER BY hours_spent DESC
LIMIT 15;
