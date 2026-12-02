// 1. What is in the claims book? Claims by status, with labelled fraud and SIU referrals (no hops)
MATCH (c:Claim)
RETURN c.claim_status AS status, count(c) AS claims, sum(c.is_fraud) AS labelled_fraud,
       sum(CASE WHEN c.siu_referred THEN 1 ELSE 0 END) AS siu_referred, round(sum(c.claim_amount)) AS claimed_usd
ORDER BY claims DESC;

// 2. Which bank accounts are shared by the most claimants, and how much indemnity went into them? (2 hops)
MATCH (b:BankAccount)<-[:PAID_TO]-(p:ClaimPayment)
WHERE b.shared_by >= 5
RETURN b.code AS account, b.shared_by AS claimants, count(p) AS payments, round(sum(p.amount)) AS paid_usd
ORDER BY paid_usd DESC
LIMIT 10;

// 3. Fraud rings and the providers they run through (1 hop), with the provider's fraud-history flag
MATCH (r:FraudRing)-[o:OPERATES_THROUGH]->(p:Provider)
RETURN r.code AS ring, r.claim_count AS claims, r.status AS status, o.role AS role, p.name AS provider, p.fraud_history_flag AS flagged
ORDER BY claims DESC, ring, role
LIMIT 15;

// 4. Staged-accident ring RING010: one body shop, one clinic, one law firm. What else do those three providers touch? (3 hops)
// Claims outside the ring that used at least two of the ring's providers are candidates for the next SIU sweep.
MATCH (r:FraudRing {code: "RING010"})-[:OPERATES_THROUGH]->(p:Provider)<-[:REPAIRED_BY|TREATED_BY|REPRESENTED_BY]-(c:Claim)
WHERE NOT EXISTS { MATCH (c)-[:PART_OF_RING]->(:FraudRing) }
WITH c, count(DISTINCT p) AS ring_providers
WHERE ring_providers >= 2
RETURN c.claim_id AS claim, c.claim_date AS reported, ring_providers, c.claim_status AS status, c.siu_referred AS referred
ORDER BY ring_providers DESC, reported
LIMIT 15;

// 5. From a fraud ring, through its shared bank accounts, to every payment, the adjuster who approved it, their team,
//    and the control that should have stopped it, up to the regulation behind that control. (9 hops)
// Ring <- Claim <- Claimant -> BankAccount <- ClaimPayment -> Employee -> Team, ClaimPayment -> Control <- Requirement <- Regulation
MATCH (r:FraudRing {code: "RING010"})<-[:PART_OF_RING]-(:Claim)<-[:FILED]-(:Claimant)-[:HAS_BANK_ACCOUNT]->(b:BankAccount)
      <-[:PAID_TO]-(p:ClaimPayment)-[:APPROVED_BY]->(e:Employee)-[:MEMBER_OF]->(t:Team),
      (p)-[x:EXCEPTION_TO]->(ct:Control)<-[:SATISFIED_BY]-(q:Requirement)<-[:HAS_REQUIREMENT]-(reg:Regulation)
RETURN DISTINCT b.code AS account, p.code AS payment, p.amount AS amount, p.issued_date AS issued, e.name AS approved_by, t.name AS team,
       ct.name AS control_bypassed, q.name AS requirement, reg.name AS regulation
ORDER BY issued
LIMIT 20;

// 6. Which risks actually materialised? Risks whose mitigating controls were bypassed by payments, with the money and the rings (5 hops)
// Risk -> Control <- ClaimPayment -> Claim -> FraudRing, and Risk -> BusinessProcess it threatens
MATCH (rk:Risk)-[:MITIGATED_BY]->(ct:Control)<-[:EXCEPTION_TO]-(p:ClaimPayment)-[:FOR_CLAIM]->(c:Claim)
OPTIONAL MATCH (c)-[:PART_OF_RING]->(r:FraudRing)
RETURN rk.name AS risk, rk.rating AS rating, ct.name AS bypassed_control, ct.effectiveness AS effectiveness,
       count(DISTINCT p) AS payments, round(sum(p.amount)) AS paid_usd, count(DISTINCT r) AS rings
ORDER BY paid_usd DESC
LIMIT 10;

// 7. Who sold the policies of ring members? Ring -> claims -> claimants -> policies -> producer -> agency (5 hops)
MATCH (r:FraudRing {code: "RING010"})<-[:PART_OF_RING]-(:Claim)<-[:FILED]-(cl:Claimant)-[:HOLDS_POLICY]->(pol:InsurancePolicy)
      -[:SOLD_BY]->(pr:Producer)-[:WORKS_FOR]->(ag:Agency)
RETURN ag.name AS agency, pr.name AS producer, count(DISTINCT cl) AS ring_members, min(pol.inception) AS first_inception,
       max(pol.inception) AS last_inception
ORDER BY ring_members DESC;

// 8. One claimant, three policies, one shared bank account: each policy, its channel, the claims on it and who else uses the account (7 hops)
// Claimant -> Policy <- Claim <- ClaimPayment -> BankAccount <- other Claimants; Policy -> Producer or Channel
MATCH (cl:Claimant)-[:HOLDS_POLICY]->(x:InsurancePolicy)
WITH cl, count(x) AS policies
WHERE policies >= 3
MATCH (cl)-[:HOLDS_POLICY]->(pol:InsurancePolicy)<-[:UNDER_POLICY]-(c:Claim)<-[:FOR_CLAIM]-(p:ClaimPayment {payee_kind: "claimant"})
      -[:PAID_TO]->(b:BankAccount)<-[:HAS_BANK_ACCOUNT]-(other:Claimant),
      (pol)-[:SOLD_BY|SOLD_THROUGH]->(ch)
RETURN cl.name AS claimant, pol.policy_number AS policy, pol.policy_type AS product, ch.name AS sold_by, c.claim_id AS claim,
       c.claim_date AS reported, round(p.amount) AS paid_usd, b.code AS account, count(DISTINCT other) AS account_holders
ORDER BY reported;

// 9. Compliance trace for the late Texas claim: regulation -> requirement -> control -> audit finding -> remediation -> owner,
//    and back down: finding <- complaint -> claim -> adjuster -> team (10 hops end to end)
MATCH (reg:Regulation {code: "tx_542"})-[:HAS_REQUIREMENT]->(q:Requirement)-[:SATISFIED_BY]->(ct:Control)<-[:AGAINST]-(f:AuditFinding)
      <-[:ADDRESSES]-(rem:RemediationAction)-[:ASSIGNED_TO]->(owner:Employee),
      (f)<-[:CITED_IN]-(cmp:Complaint)-[:ABOUT_CLAIM]->(c:Claim)-[:HANDLED_BY]->(adj:Employee)-[:MEMBER_OF]->(t:Team),
      (cmp)-[:FILED_WITH]->(doi:Regulator)
RETURN q.name AS requirement, ct.name AS control, ct.effectiveness AS effectiveness, f.severity AS severity,
       rem.name AS remediation, rem.status AS remediation_status, owner.name AS remediation_owner,
       c.claim_id AS claim, c.decision_due AS due, c.decided_date AS decided, adj.name AS adjuster, t.name AS team, doi.name AS regulator;

// 10. Root cause of late decisions: are they concentrated on claims reopened by a supplemental estimate? By loss state (3 hops)
MATCH (d:ClaimDocument {doc_type: "repair_estimate"})-[:FOR_CLAIM]->(c:Claim)-[:LOSS_STATE]->(s:State)
WHERE c.decided_date IS NOT NULL
RETURN s.code AS state, s.decision_days AS decision_days, d.supplement AS reopened_by_supplement, count(DISTINCT c) AS decided_claims,
       count(DISTINCT CASE WHEN c.decision_late THEN c.claim_id END) AS late
ORDER BY late DESC
LIMIT 12;

// 11. Adjuster approvals that cluster on providers with a fraud history (3 hops)
MATCH (e:Adjuster)<-[:APPROVED_BY]-(p:ClaimPayment)-[:PAID_TO]->(pr:Provider)
WITH e, count(p) AS provider_payments, sum(CASE WHEN pr.fraud_history_flag THEN 1 ELSE 0 END) AS to_flagged
WHERE provider_payments >= 40
RETURN e.name AS adjuster, e.licensed_states AS states, e.caseload AS caseload, provider_payments, to_flagged,
       round(100.0 * to_flagged / provider_payments) AS pct_flagged
ORDER BY pct_flagged DESC
LIMIT 8;

// 12. The overriding adjuster's referrals: overridden claims, their fraud score, the adjuster's team, the failed control, its owner role and the audit finding (6 hops)
MATCH (s:FraudScore)-[:SCORES]->(c:Claim {referral_overridden: true})-[:HANDLED_BY]->(e:Employee)-[:MEMBER_OF]->(t:Team),
      (c)-[:CITED_IN]->(f:AuditFinding)-[:AGAINST]->(ct:Control)-[:OWNED_BY]->(r:Role)
RETURN e.name AS adjuster, t.name AS team, c.claim_id AS claim, s.score AS score, c.repair_provider_id AS body_shop,
       c.claim_status AS status, ct.name AS failed_control, r.name AS control_owner_role, f.severity AS finding
ORDER BY score DESC;

// 13. Model drift: fraud score by model version for the rings, with each model's validation finding (4 hops)
MATCH (m:FraudModel)<-[:PRODUCED_BY]-(s:FraudScore)-[:SCORES]->(c:Claim)-[:PART_OF_RING]->(r:FraudRing)
OPTIONAL MATCH (m)-[:CITED_IN]->(f:AuditFinding)
RETURN m.code AS model, r.code AS ring, count(c) AS claims, round(100 * avg(s.score)) / 100 AS avg_score,
       sum(CASE WHEN s.score >= 0.7 THEN 1 ELSE 0 END) AS above_threshold, f.code AS finding
ORDER BY avg_score
LIMIT 10;

// 14. Blast radius of watchlisting body shop PR000075: claims, open claims, policies, producers and agencies it touches (5 hops)
MATCH (pr:Provider {provider_id: "PR000075"})<-[:REPAIRED_BY]-(c:Claim)-[:UNDER_POLICY]->(pol:InsurancePolicy)-[:SOLD_BY]->(p:Producer)-[:WORKS_FOR]->(ag:Agency)
RETURN ag.name AS agency, count(DISTINCT p) AS producers, count(DISTINCT pol) AS policies, count(DISTINCT c) AS claims,
       sum(CASE WHEN c.claim_status = "under_review" THEN 1 ELSE 0 END) AS open_claims
ORDER BY claims DESC
LIMIT 10;

// 15. HIPAA trace: which people can reach medical records, under which grant, and was the grant reviewed? (6 hops)
// Regulation -> Requirement -> Control -> ProcessStep -> Dataset <- DataAccessRequest -> requester
MATCH (reg:Regulation {code: "hipaa"})-[:HAS_REQUIREMENT]->(q:Requirement)-[:SATISFIED_BY]->(ct:Control)-[:APPLIES_TO]->(s:ProcessStep)
      -[:READS|WRITES]->(d:Dataset {code: "med_records"})<-[:GRANTS_ACCESS_TO]-(a:DataAccessRequest)-[:REQUESTED_BY]->(who)
RETURN who.name AS requester, labels(who) AS kind, a.purpose AS purpose, a.last_reviewed AS last_reviewed, a.review_overdue AS overdue,
       count(DISTINCT ct) AS hipaa_controls_on_path
ORDER BY overdue DESC, requester
LIMIT 12;

// 16. OFAC: the blocked payment, the claim and claimant behind it, the analyst who dispositioned it and where it was reported (5 hops)
MATCH (h:ScreeningHit)-[:FOR_PAYMENT]->(p:ClaimPayment)-[:FOR_CLAIM]->(c:Claim)<-[:FILED]-(cl:Claimant),
      (h)-[:DISPOSITIONED_BY]->(an:Employee), (p)-[:PAID_TO]->(payee)
OPTIONAL MATCH (h)-[:REPORTED_TO]->(reg:Regulator)
RETURN h.code AS hit, h.disposition AS disposition, h.match_score AS match_score, p.code AS payment, p.amount AS amount,
       payee.name AS payee, c.claim_id AS claim, cl.name AS claimant, an.name AS analyst, reg.name AS reported_to
ORDER BY disposition DESC, match_score DESC
LIMIT 8;

// 17. Subrogation: recovery rate by other carrier and how much of it went back to insureds as deductible refunds (4 hops)
MATCH (oc:OtherCarrier)<-[:AGAINST_CARRIER]-(s:Subrogation)
OPTIONAL MATCH (s)<-[:RECOVERS]-(r:Recovery)
OPTIONAL MATCH (r)<-[:FUNDED_BY]-(refund:ClaimPayment)
RETURN oc.name AS carrier, count(DISTINCT s) AS demands, round(sum(DISTINCT s.demand_amount)) AS demanded_usd,
       count(DISTINCT r) AS recoveries, count(DISTINCT refund) AS deductible_refunds
ORDER BY demanded_usd DESC
LIMIT 10;

// 18. Complaint ratio by state: complaints, justified ones and late responses per regulator, with the state day counts (3 hops)
MATCH (cmp:Complaint)-[:FILED_WITH]->(doi:Regulator)<-[:REGULATED_BY]-(st:State)
RETURN st.code AS state, doi.name AS regulator, count(cmp) AS complaints,
       sum(CASE WHEN cmp.disposition = "justified" THEN 1 ELSE 0 END) AS justified,
       sum(CASE WHEN cmp.response_late THEN 1 ELSE 0 END) AS late_responses, st.decision_days AS decision_days
ORDER BY complaints DESC;

// 19. Where the hours go: steps ranked by staff hours spent, with SLA breaches, work still open and the people doing it (3 hops)
MATCH (p:BusinessProcess)-[:HAS_STEP]->(s:ProcessStep)<-[:INSTANCE_OF]-(w:WorkItem)-[:ASSIGNED_TO]->(e:Employee)
RETURN p.name AS process, s.name AS step, s.automatable AS automatable, count(w) AS work_items,
       round(sum(w.hours_taken)) AS hours_spent, sum(CASE WHEN w.sla_breached THEN 1 ELSE 0 END) AS sla_breached,
       sum(CASE WHEN w.status <> "done" THEN 1 ELSE 0 END) AS still_open, count(DISTINCT e) AS people
ORDER BY hours_spent DESC
LIMIT 15;

// 20. Lapse denials: claims denied because the policy had lapsed, the lapse event, the billing account and the bank that paid premium (5 hops)
MATCH (ev:PolicyEvent {kind: "lapse"})-[:ON_POLICY]->(pol:InsurancePolicy)<-[:UNDER_POLICY]-(c:Claim {denial_reason: "policy lapsed at date of loss"}),
      (pol)-[:BILLED_TO]->(ba:BillingAccount)-[:PAYS_FROM]->(b:BankAccount)
OPTIONAL MATCH (re:PolicyEvent {kind: "reinstatement"})-[:ON_POLICY]->(pol)
RETURN c.claim_id AS claim, c.incident_date AS loss_date, ev.date AS lapsed, re.date AS reinstated, pol.pay_plan AS pay_plan,
       ba.autopay AS autopay, b.shared_by AS account_shared_by
ORDER BY loss_date DESC
LIMIT 10;
