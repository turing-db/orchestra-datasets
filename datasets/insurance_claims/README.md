# insurance_claims: Harbourline Mutual, US personal auto claims

**Use it for:** fraud rings and shared identities, following claim money to the person who approved it, claim timeliness against state deadlines, regulator complaints, controls that failed, and where staff hours go.

## What the graph is

Harbourline Mutual Insurance Company is a fictional US insurer, domiciled in Ohio, that writes private passenger auto insurance in ten states (CA, FL, GA, IL, MI, NC, NY, OH, PA, TX). The graph holds 4,000 of its policyholders, the 8,924 claims 3,548 of them reported between 2023-01-01 and 2025-12-31, and the insurer's work around those claims:

- policies, coverages, premium billing, renewals and lapses, sold through agencies, producers or direct
- claim handling from first notice of loss (FNOL) to closure, with documents, reserves, payments, fraud scores and special investigations (SIU)
- complaints to state insurance departments (DOIs), subrogation against other carriers, reinsurance, regulatory filings and reports
- the shared enterprise layer: organisation, processes, SOPs, systems, regulations, controls, risks, audits and work items (see [the enterprise layer](../../docs/enterprise-layer.md))

The snapshot date is 2025-12-31. Nothing after it has happened yet; deadlines can fall after it.

### What is real, derived or synthetic

| Part | Status |
|---|---|
| `Claimant`, `Claim`, `Vehicle`, `Provider` and the edges `FILED`, `INVOLVES`, `REPAIRED_BY`, `TREATED_BY`, `REPRESENTED_BY`, `SAME_VEHICLE_AS`, `SHARES_ADDRESS`, `SHARES_PHONE`, `SHARES_BANK_ACCOUNT` | Source data, kept with its IDs and properties. The source is itself a **synthetic** motor-insurance fraud dataset. No row is a real person. |
| `FraudRing`, `Address`, `Phone`, `BankAccount`, provider sub-labels `RepairShop`, `MedicalClinic`, `LawFirm`, `State` | Derived from the source. Identity nodes come from a union-find over the `SHARES_*` edges: claimants that share a value point to one node. The `SHARES_*` edges are kept too. |
| Regulations, regulators, fraud bureaus | Real names and real rules (NAIC Models 900, 902, 668 and 680, Texas Insurance Code ch. 542, California 10 CCR 2695, Florida s. 626.9891, GLBA, HIPAA, OFAC, SSAP No. 55). State day counts on `State` are simplified for the demo; do not use them as legal advice. |
| Everything else | Synthetic: Harbourline and its 822 staff, policies, billing, agencies, documents, reserves, payments, fraud scores and models, SIU cases, complaints, subrogation, reinsurance, filings and work items. Other carriers, reinsurers and agencies are fictional. Claim lifecycle dates are derived from the source `claim_date` and `claim_status`. |

The source dataset has 22 ring IDs (`RING000` to `RING021`) covering 524 fraud claims.

## Size

108,931 nodes and 404,452 edges, 59 node types and 108 edge types.

## Schema overview

```
                         (Agency)<-[:WORKS_FOR]-(Producer)<-[:SOLD_BY]-+        (Channel)<-[:SOLD_THROUGH]-+
                                                                       |                                    |
(State)<-[:RESIDES_IN]-(Claimant)-[:HOLDS_POLICY]->(InsurancePolicy)---+--[:HAS_COVERAGE]->(Coverage)       |
            |              |  |                       |   ^   -[:BILLED_TO]->(BillingAccount)-[:PAYS_FROM]->(BankAccount)
            |   [:HAS_ADDRESS|HAS_PHONE|HAS_BANK_ACCOUNT]  |   +--[:UNDER_POLICY]--+                             ^
            |              v                          |                      |                             |
            |   (Address) (Phone) (BankAccount)<------+---------[:PAID_TO]---(ClaimPayment)-[:APPROVED_BY]->(Employee:Adjuster)-[:MEMBER_OF]->(Team)
            |                                                                |      |                              
            |   [:FILED]                                          [:FOR_CLAIM]      +-[:EXCEPTION_TO]->(Control)<-[:SATISFIED_BY]-(Requirement)<-[:HAS_REQUIREMENT]-(Regulation)
            v                                                                v
         (Claim)-[:PART_OF_RING]->(FraudRing)-[:OPERATES_THROUGH]->(Provider:RepairShop|MedicalClinic|LawFirm)
          | |  |-[:REPAIRED_BY|TREATED_BY|REPRESENTED_BY]->(Provider)        <-[:ISSUED_BY]-(ClaimDocument)-[:FOR_CLAIM]->(Claim)
          | |  |-[:INVOLVES]->(Vehicle)   -[:SAME_VEHICLE_AS]->(Claim)   -[:HANDLED_BY]->(Employee)   -[:LOSS_STATE]->(State)
          | |  +-[:CLAIMED_UNDER]->(Coverage)
          | +<-[:SCORES]-(FraudScore)-[:PRODUCED_BY]->(FraudModel)
          +<-[:INVESTIGATES]-(SIUInvestigation)<-[:REFERS]-(FraudReferral)-[:SENT_TO]->(FraudBureau)
          +<-[:ABOUT_CLAIM]-(Complaint)-[:FILED_WITH]->(Regulator)<-[:REGULATED_BY]-(State)
          +<-[:FOR_CLAIM]-(ReserveChange | Subrogation)    (Subrogation)<-[:RECOVERS]-(Recovery)<-[:FUNDED_BY]-(ClaimPayment)

Enterprise layer joins:  (record)-[:RECORDED_IN]->(Dataset)<-[:HOLDS]-(System)
                         (WorkItem)-[:ABOUT]->(record)   (WorkItem)-[:INSTANCE_OF]->(ProcessStep)   (WorkItem)-[:ASSIGNED_TO]->(Employee)
                         (Claim|Complaint|BankAccount|FraudModel|DataAccessRequest)-[:CITED_IN]->(AuditFinding)
```

`InsurancePolicy` is the insurance contract. `Policy` is the enterprise layer's internal policy document (for example "Claims handling policy"); do not confuse them.

## Nodes

Domain nodes. Enterprise-layer nodes (`Employee`, `Team`, `Role`, `Control`, `Regulation`...) are described in [the enterprise layer](../../docs/enterprise-layer.md).

| Label | Count | Key properties (type) | Example |
|---|---|---|---|
| `Claimant` | 4,000 | `claimant_id` (str), `name`, `age` (int), `state`, `credit_score` (int), `annual_income` (float), `policy_type`, `policy_tenure_years` (float), `prior_claims_count` (int), `address`, `phone`, `bank_account_hash` | `CL000000`, Debbie Rivas, FL |
| `Claim` | 8,924 | source: `claim_id`, `claimant_id`, `vehicle_id`, `repair_provider_id`, `clinic_provider_id`, `attorney_provider_id`, `incident_type`, `weather_condition`, `claim_date`, `police_report_filed` (bool), `injuries_count` (int), `witnesses_count` (int), `claim_amount` (float), `claim_status`, `payout_amount` (float), `is_fraud` (int 0/1), `fraud_ring_id`. Derived: `incident_date`, `reported_date`, `acknowledged_date`, `proof_of_loss_date`, `decision_due`, `decided_date`, `paid_date`, `closed_date`, `decision_late` (bool), `delay_notice_sent` (bool), `coverage_line`, `insured_fault_pct` (int), `denial_reason`, `siu_referred` (bool), `referral_overridden` (bool), `initial_reserve` (float), `handling_state`, `red_flags` (list) | `CM005080`, TX, due 2025-03-03, decided 2025-03-29 |
| `Vehicle` | 4,000 | `vehicle_id`, `make`, `model`, `model_year` (int), `vehicle_type`, `fuel_type`, `market_value` (float), `vin_hash` | `VH000000`, 2019 Hyundai Santa Fe |
| `Provider` | 250 | `provider_id`, `name`, `provider_type`, `state`, `years_in_business` (int), `fraud_history_flag` (bool). Second label `RepairShop` (112), `MedicalClinic` (108) or `LawFirm` (30) | `PR000075` Travis, Alvarado and Bridges |
| `FraudRing` | 22 | `fraud_ring_id`, `claim_count`, `claimant_count` (int), `total_claimed`, `total_paid` (float), `first_claim`, `last_claim`, `status` (confirmed, suspected), `detected` | `RING010` |
| `Address`, `Phone`, `BankAccount` | 3,631 / 3,850 / 3,668 | `address` / `phone` / `bank_account_hash`, `shared_by` (int, claimants on this node) | `BANK-00459`, shared by 5 |
| `State` | 10 | `code`, `ack_days`, `decision_days`, `payment_days`, `complaint_response_days`, `fraud_referral_days` (int, simplified) | `TX`: 15, 21, 7, 15, 30 |
| `Regulator`, `FraudBureau` | 13 / 11 | `name`, `kind`, `jurisdiction` | Texas Department of Insurance; NICB |
| `InsurancePolicy` | 4,002 | `policy_number`, `policy_type`, `state`, `inception`, `expiry`, `term_months` (int), `renewal_count` (int), `status` (active, lapsed, cancelled, non_renewed), `premium` (float), `pay_plan` | `HM-AU-FL-100001` |
| `PolicyProduct` | 3 | `name`, `coverages` (list) | Harbourline Auto Full Coverage |
| `Coverage` | 7,687 | `coverage_type` (liability, collision, comprehensive), `limit_per_person`, `limit_per_accident`, `deductible` (float) | 25,000 / 50,000 liability |
| `BillingAccount` | 4,002 | `pay_plan`, `autopay` (bool), `status`, `balance` (float) | `BA-FL-100001` |
| `PremiumPayment` | 1,911 | `amount`, `due_date`, `paid_date`, `status` (paid, paid late, missed, returned); December 2025 installments | `PP00001` |
| `PolicyEvent` | 1,569 | `kind` (lapse, reinstatement, cancellation, non_renewal, renewal, endorsement), `date`, `reason` | lapse, non-payment of premium |
| `Channel`, `Agency`, `Producer` | 3 / 36 / 140 | agency `commission_rate` (float), `state`; producer `code` (fictional NPN), `licensed_since` | Kestrel Risk Partners |
| `ClaimDocument` | 15,982 | `doc_type` (police_report, repair_estimate, medical_bill, letter_of_representation), `received_date`, `billed_amount` (float), `supplement` (bool, estimate reopened the claim), `visits` (int), `billed_codes` (list of CPT codes), `hipaa_authorization` (bool), `days_after_fnol` (int) | repair estimate for `CM000001` |
| `ReserveChange` | 3,380 | `reserve` (new value), `amount` (change), `changed_at`, `reason` | supplemental estimate |
| `ClaimPayment` | 15,596 | `amount` (float), `payment_kind` (repair, medical, injury_settlement, indemnity, deductible_refund), `payee_kind` (provider, claimant), `issued_date`, `method`, `paid_late` (bool), `ofac_result`, `payment_status` (only `blocked` when set) | `PAY003956`, blocked |
| `FraudModel` | 3 | `version`, `live_from`, `retired_on`, `validation_status`, `threshold` (0.7) | `fsm-2.4` |
| `FraudScore` | 8,924 | `score` (float 0 to 1), `band`, `model_version`, `scored_at`, `top_reasons` (list) | 0.87, high |
| `SIUInvestigation` | 554 | `status` (open, closed), `outcome` (confirmed fraud, suspected fraud..., unfounded), `opened_date`, `closed_date`, `referral_source`, `euo_held` (bool) | `SIU-00001` |
| `FraudReferral` | 638 | `referral_kind` (state fraud report, NICB questionable claim), `sent_date`, `due_date`, `late` (bool) | `FR00001` |
| `Complaint` | 140 | `reason`, `received_date`, `response_due`, `responded_date`, `response_late` (bool), `disposition` (justified, not justified, information only) | `CMP-TX-0140` |
| `Subrogation`, `Recovery`, `OtherCarrier` | 624 / 436 / 20 | `status`, `demand_amount`, `opened_date`, `demand_sent`, `statute_date`; recovery `amount`, `received_date`, `method` | Summit Ridge Mutual |
| `ReinsuranceTreaty`, `Reinsurer`, `BordereauReport` | 2 / 3 / 12 | treaty `kind`, `cession_pct`, `retention`, `limit_amount` | 25% quota share; $15,000 per-risk XoL |
| `ScreeningHit` | 26 | `list_name` (SDN), `match_score`, `disposition`, `cleared_date`, `reported_to_ofac` | `OFAC-008` |
| `RegulatoryFiling`, `RegulatoryReport` | 41 / 78 | `kind` (rate filing, MCAS, anti-fraud report, data security certification, annual statement), `period`, `due_date`, `submitted_date`, `submitted_late` (bool) | MCAS TX 2024 |
| `DataAccessRequest` | 41 | `purpose`, `requested_date`, `last_reviewed`, `review_overdue` (bool) | grant to `med_records` |
| `Employee:Adjuster` | 140 of 822 employees | adds `caseload`, `open_caseload` (int), `authority_limit` (float), `licensed_states` (list) | Nia Rahman, FL/GA/CA |

The enterprise layer adds 5 business units, 16 departments, 43 teams, 65 roles, 822 employees, 13 processes with 82 steps, 31 SOPs, 15 systems with 21 datasets, 12 regulations with 57 requirements, 11 internal policies, 59 controls, 25 risks, 13 KPIs, 5 audits with 8 findings and remediations, and 13,387 work items, every one assigned to an employee.

## Edges

| Type | From | To | Count | Properties |
|---|---|---|---|---|
| `FILED` | Claimant | Claim | 8,924 | `relationship_date` |
| `INVOLVES` | Claim | Vehicle | 8,924 | |
| `REPAIRED_BY`, `TREATED_BY`, `REPRESENTED_BY` | Claim | Provider | 7,677 / 5,151 / 1,274 | |
| `SAME_VEHICLE_AS` | Claim | Claim | 11,725 | |
| `SHARES_ADDRESS`, `SHARES_PHONE`, `SHARES_BANK_ACCOUNT` | Claimant | Claimant | 2,024 / 226 / 1,578 | |
| `HAS_ADDRESS`, `HAS_PHONE`, `HAS_BANK_ACCOUNT` | Claimant | Address, Phone, BankAccount | 4,000 each | |
| `PART_OF_RING` | Claim | FraudRing | 524 | |
| `OPERATES_THROUGH` | FraudRing | Provider | 57 | `role` (body shop, clinic, attorney), `claims` |
| `RESIDES_IN`, `LOSS_STATE`, `LOCATED_IN`, `WRITTEN_IN` | Claimant, Claim, Provider, InsurancePolicy | State | 4,000 / 8,924 / 250 / 4,002 | |
| `REGULATED_BY`, `FRAUD_REPORTS_TO`, `ADOPTS` | State | Regulator, FraudBureau, Regulation | 10 / 10 / 48 | |
| `HOLDS_POLICY` | Claimant | InsurancePolicy | 4,002 | |
| `OF_PRODUCT`, `HAS_COVERAGE`, `BILLED_TO`, `COVERS_VEHICLE` | InsurancePolicy | PolicyProduct, Coverage, BillingAccount, Vehicle | 4,002 / 7,687 / 4,002 / 8,894 | |
| `SOLD_BY`, `SOLD_THROUGH` | InsurancePolicy | Producer, Channel | 2,804 / 1,198 | |
| `WORKS_FOR`, `IN_CHANNEL`, `LICENSED_IN` | Producer, Agency, Agency | Agency, Channel, State | 140 / 36 / 46 | |
| `PAYS_FROM` | BillingAccount | BankAccount | 4,002 | |
| `FOR_ACCOUNT`, `PAID_FROM` | PremiumPayment | BillingAccount, BankAccount | 1,911 / 1,701 | |
| `ON_POLICY` | PolicyEvent | InsurancePolicy | 1,569 | |
| `UNDER_POLICY`, `CLAIMED_UNDER` | Claim | InsurancePolicy, Coverage | 8,924 each | |
| `HANDLED_BY` | Claim, Complaint | Employee | 8,924 / 140 | |
| `SCORES`, `PRODUCED_BY` | FraudScore | Claim, FraudModel | 8,924 each | |
| `SUPERSEDES`, `VALIDATED_BY` | FraudModel | FraudModel, Employee | 2 / 3 | |
| `FOR_CLAIM` | ClaimDocument, ClaimPayment, ReserveChange, Subrogation | Claim | 15,982 / 15,596 / 3,380 / 624 | |
| `ISSUED_BY` | ClaimDocument | Provider | 13,945 | |
| `SET_BY` | ReserveChange | Employee | 3,380 | |
| `PAID_TO` | ClaimPayment | BankAccount, Provider | 7,533 / 8,063 | |
| `APPROVED_BY` | ClaimPayment, DataAccessRequest | Employee | 15,596 / 41 | |
| `EXCEPTION_TO` | ClaimPayment | Control | 356 | `reason`, `noted` |
| `INVESTIGATES`, `LINKED_TO_RING`, `ASSIGNED_TO` | SIUInvestigation | Claim, FraudRing, Employee | 554 / 373 / 554 | |
| `REFERS`, `SENT_TO` | FraudReferral | SIUInvestigation, FraudBureau | 638 each | |
| `ABOUT_CLAIM`, `FILED_BY`, `FILED_WITH` | Complaint | Claim, Claimant, Regulator | 140 each | |
| `AGAINST_CARRIER`, `ASSIGNED_TO` | Subrogation | OtherCarrier, Employee | 624 each | |
| `RECOVERS`, `RECOVERED_FROM` | Recovery | Subrogation, OtherCarrier | 436 each | |
| `FUNDED_BY` | ClaimPayment (deductible refund) | Recovery | 194 | |
| `CEDED_UNDER` | PolicyProduct, Claim | ReinsuranceTreaty | 6 / 31 | `notice_date` on claims |
| `PLACED_WITH`, `FOR_TREATY` | ReinsuranceTreaty, BordereauReport | Reinsurer, ReinsuranceTreaty | 6 / 12 | `share` |
| `FOR_PAYMENT`, `DISPOSITIONED_BY`, `REPORTED_TO` | ScreeningHit | ClaimPayment, Employee, Regulator | 26 / 26 / 1 | |
| `SUBMITTED_TO`, `REPORTS_ON`, `PREPARED_BY`, `FOR_PRODUCT` | RegulatoryFiling, RegulatoryReport | Regulator or FraudBureau, Regulation, Employee, PolicyProduct | 119 / 119 / 119 / 41 | |
| `ISSUED_BY` | Regulation | Regulator | 11 | |
| `GRANTS_ACCESS_TO`, `REQUESTED_BY` | DataAccessRequest | Dataset, Employee | 41 each | |
| `CITED_IN` | Claim, Complaint, BankAccount, FraudModel, DataAccessRequest | AuditFinding | 41 | |
| `RECORDED_IN` | every domain record | Dataset | 94,232 | |
| `ABOUT`, `INSTANCE_OF`, `ASSIGNED_TO`, `NEXT` | WorkItem | record, ProcessStep, Employee, WorkItem | 13,387 / 13,387 / 13,387 / 11,408 | |

## Stories in the data

1. **A staged-accident ring through one body shop, one clinic and one law firm.** All 42 claims of `RING010` (August to October 2025) use body shop `PR000075` (fraud history), clinic `PR000104` and law firm `PR000188` (fraud history). Its medical bills repeat the same five soft-tissue CPT codes, attorney letters arrive 0 to 2 days after FNOL, and 19 of its members bought their policies through one producer at Kestrel Risk Partners weeks before the loss. The SIU cases are still open, yet 100 payments ($137k) on 25 of its claims were released past the SIU hold (`EXCEPTION_TO` the hold control, audit finding `f_hold`). Its claimants' bank accounts also received money on 62 claims outside the ring.
2. **One claimant, three policies, one shared bank account.** Claimant `CL001690` (Kimberly Gray, TX) holds three policies on three products, sold by two producers and the direct channel. Her claims on all three were paid into `BANK-00459`, which four other claimants also use. The shared-account alert only fires at 25 claimants per account, so it never fired (finding `f_shared`, control effectiveness `ineffective`).
3. **A claim decided past the statutory deadline.** Texas claim `CM005080` (an injury claim reopened by a supplemental estimate) was due a decision on 2025-03-03 and was decided on 2025-03-29 without a delay notice. The claimant complained to the Texas Department of Insurance (`CMP-TX-0140`, justified, answered late). Internal audit cited it in finding `f_clock` against the decision clock control, which stops counting on reopened claims; remediation "Restart the decision clock on reopen" is in progress. Late decisions overall cluster on claims with a supplemental estimate.
4. **An adjuster whose approvals cluster on flagged providers.** APD adjuster Nia Rahman (`E00208`, Florida and Georgia) handled 255 claims, four times the adjuster average of 64, and 47% of her payments to providers went to providers with a fraud history (all other adjusters together: 20%). She overrode 12 mandatory SIU referrals with no supervisor review (finding `f_override`, control `override_review` ineffective).
5. **Fraud model drift.** Model `fsm-2.4` (July 2024 to February 2025) scored every `RING018` claim below the 0.7 referral threshold (average 0.32), while the other rings averaged above 0.7. Monthly monitoring did not track capture rate by ring (finding `f_drift`).
6. **An OFAC match.** Of 26 potential SDN matches on payees, 25 were false positives; payment `PAY003956` was blocked and reported to OFAC.

Background patterns: 201 claims decided late (2.3%), 554 SIU investigations (about a third unfounded), 140 DOI complaints with Texas the most, 624 subrogation files with 436 recoveries, lapse denials with reinstatements, 50 late fraud referrals, and grants to the medical records dataset whose quarterly review is overdue.

## Questions it answers

All of these are in [`queries.cypher`](queries.cypher).

1. From fraud ring RING010, through its shared bank accounts, to every payment, the adjuster who approved it, their team, the control that should have stopped it and the regulation behind that control (9 hops).
2. Which risks actually materialised: which risk's controls were bypassed by payments, for how much money, across how many rings?
3. Who sold the policies of ring members, and how soon before the first staged loss?
4. Which claims outside a ring used two or more of the ring's providers?
5. For the claimant with three policies: which policy, which channel, which claims, and who else uses the account the money went to?
6. For the late Texas claim: requirement, control, finding, remediation and its owner, then back down to the complaint, the claim, the adjuster and the team (10 hops).
7. Are late decisions concentrated on claims reopened by a supplemental estimate, and in which states?
8. Which adjusters' approvals cluster on providers with a fraud history, and which referrals did they override?
9. Which model version missed which ring?
10. If body shop PR000075 is watchlisted, which claims, open claims, policies, producers and agencies are affected?
11. Which people can reach medical records under HIPAA, and is their grant reviewed?
12. Which OFAC hits were real, on which payment and claim, and who cleared or reported them?
13. Which other carriers owe Harbourline the most, and were deductibles returned to insureds?
14. Which state has the most justified complaints, and how many responses were late?
15. Where do the staff hours go: which steps take the most hours, breach their SLA most often and still have open work, and who does them?
16. Which denials were for a lapsed policy, and was the policy reinstated afterwards?

More to try:
- Which providers appear in more than one ring? (`FraudRing -> Provider <- FraudRing`)
- Which claimants share an address and a phone but not a bank account?
- Which subrogation demands were sent more than 60 days after payment (SOP `sop_subro`)?
- Which fraud referrals to a state bureau were late, by state and investigator?

## How it links to the enterprise layer

- Every domain record has `RECORDED_IN` to a dataset (claims, claim documents, medical records, claim payments, payee accounts, SIU cases...), so a record reaches its system (`HOLDS`), the steps that read or write it, the controls on those steps and the regulations behind them.
- 13,387 work items cover claim handling (FNOL to close, 12 steps) for 485 claims, SIU investigations, complaints, subrogation, payment disbursement, underwriting, billing lapses, reserving, reinsurance, regulatory reporting, provider vetting, model governance and data access. Work items on adjuster steps are assigned to the claim's own adjuster. Work items that would start after the snapshot have status `queued`.
- Claims, payments, reserves, SIU cases, subrogation files, complaints and screening hits link straight to employees (`HANDLED_BY`, `APPROVED_BY`, `SET_BY`, `ASSIGNED_TO`, `DISPOSITIONED_BY`), who link to teams, roles and departments.
- `ClaimPayment -[:EXCEPTION_TO]-> Control` records a payment that went through a control that should have stopped or flagged it.
- Audit findings are cited by the records behind them (`CITED_IN`), so you can go from a single claim to the finding, the remediation and its owner.
- People run every step. Each `ProcessStep` is `PERFORMED_BY` a role, each work item is `ASSIGNED_TO` an employee and records `hours_taken`, `sla_breached` and `status`, and every data access request comes from an employee. Steps carry an `automatable` flag for work the company thinks software could do. Query 19 ranks steps by staff hours, SLA breaches and open work.
- Opportunities for an agent here include FNOL intake and coverage checks, triaging fraud scores and SIU referrals, holding payments that hit a control, drafting DOI complaint responses inside the state deadline, and chasing subrogation demands.

## Write-back examples

The graph ships with no agents. Register your agent first as an `Agent` node, for example `(g:Agent {code: "my_agent"})`, as shown in [building agents](../../docs/building-agents.md). Then it can record what it did.

Your agent proposes an SIU referral for a claim that used two RING010 providers (query 4):

```python
c.set_graph("insurance_claims")
c.new_change()
c.query('MATCH (g:Agent {code: "my_agent"}), (s:ProcessStep {code: "cl_siu_referral"}), (x:Claim {claim_id: "CM007410"}), '
        '(k:Control {code: "siu_threshold"}) '
        'CREATE (a:AgentAction {sid: "act:my-001", name: "Refer CM007410: two RING010 providers", kind: "refer", '
        'summary: "Claim uses body shop PR000075 and law firm PR000188 of RING010", outcome: "referral proposed", '
        'at: "2026-01-05T09:00:00", confidence: 0.82, review_status: "pending_review"})-[:TAKEN_BY]->(g), '
        '(a)-[:FOR_STEP]->(s), (a)-[:ON]->(x), (a)-[:CITES]->(k)')
c.query("CHANGE SUBMIT")
c.checkout("main")
```

The node and its edges are created in one statement, so the change needs no `COMMIT` and adds a single commit to the graph. Put everything one run of your agent writes into one change like this, rather than one change per action (see [building agents](../../docs/building-agents.md#keep-the-history-small)).

Other useful writes:
- A payment hold: `AgentAction {kind: "hold"}` on a `ClaimPayment`, citing `ctl:siu_hold` or `ctl:shared_account`.
- A ring candidate: a new `FraudRing {status: "suspected"}` with `PART_OF_RING` from the claims your agent grouped, plus an `AgentAction {kind: "link"}` on it.
- A DOI response draft: `AgentAction {kind: "draft"}` on a `Complaint`, citing the state requirement (`req:tx_decide`, `req:ca_decide`).
- An open `WorkItem {status: "open"}` with `INSTANCE_OF` the step and `ASSIGNED_TO` a person, when your agent hands work back.

## Caveats

- The source claims are synthetic. Each claimant's vehicles change from claim to claim, and the same vehicle appears in several claimants' claims (`SAME_VEHICLE_AS`); that is how the source was generated.
- 452 claimants have no claims; they are policyholders that appear through shared identities.
- `address` strings come from a fake-address generator and their state does not match the claimant's `state`.
- State day counts and regulator response deadlines are simplified. The NAIC models are adopted differently in each state; `ADOPTS` edges are illustrative.
- Payments split the source `payout_amount` across payees; documents, reserves and dates are synthetic.
