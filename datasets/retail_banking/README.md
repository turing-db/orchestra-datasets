# retail_banking: Calder Bank

**Use it for:** money-flow cycles and mule networks, AML alert triage, KYC and PEP reviews, sanctions through ownership chains, APP scam reimbursement, and tracing any of these from a UK regulation down to a single transfer and back up to the person accountable.

## What the graph is

Calder Bank plc is a fictional UK retail and business bank, headquartered in Halifax, with 70 branches. The graph holds its accounts and the money moving between them, the customers behind the accounts, the financial crime and conduct records the bank keeps about them, and the enterprise layer shared by every graph in this repo (organisation, processes, systems, regulations, controls, audits and work items). Every step of every process is done by people.

The as-of date is **31 March 2025**. Transfers cover calendar 2024.

### What is real, derived or synthetic

| Part | Status |
|---|---|
| 100,000 accounts and 900,000 transfers | **Derived** from a synthetic payments-fraud dataset, sampled down to 100k accounts. Every source account is an `Account` and every source transfer is a `TRANSFER` edge, with `tx_id`, `amount`, `timestamp`, `description` and `is_fraud` unchanged. Source balance and risk score are kept. The source is itself synthetic: it is not bank data. |
| The 100 fraud cycles | **Derived**: the source data's planted cycles of 4 to 7 accounts, all at 9,999.00 GBP, are kept as they are. Each cycle has its own start time in 2024 and runs its hops within hours. |
| Regulators and regulations | **Real**: FCA, PRA, PSR, NCA, ICO, OFSI, FOS, HM Treasury, Companies House; MLR 2017, POCA 2002, JMLSG, SYSC, Consumer Duty, DISP, the PSR APP reimbursement requirement, PSRs 2017 and SCA, UK GDPR, the sanctions regime, UK CRR. Requirement texts are short paraphrases. |
| Branch towns and coordinates | **Real** UK towns, approximate coordinates. |
| Everything else | **Synthetic**: the bank, its staff, customers and their names, addresses, devices, products, alerts, cases, SARs, reviews, claims, complaints, credit facilities and returns. All people and companies are fictional. |

Two details matter when you read amounts. The source data draws ordinary payments between 10 and 500 GBP and every source fraud transfer at exactly 9,999.00 GBP, so any amount above 500 GBP is either source fraud or one of the few planted transfers (tx_id 9,100,001 and up). The source data draws counterparties uniformly at random, so ordinary money flow has no community structure; the structure is in the fraud cycles and the planted stories.

The source `Customer_N` string survives as `source_customer_name` on `Account` and `Customer`, and the source creation date as `source_creation_date`. `opened_date`, product and channel are synthetic.

## Size

289,804 nodes and 1,787,846 edges, 50 node types and 95 edge types.

## Schema

```
                       Region <-IN_REGION- Branch <-WORKS_AT- Employee(banker, RM)
                                             ^                     ^   ^
                                        DOMICILED_AT          OPENED_BY  MANAGED_BY
                                             |                     |   |
Product <-OF_PRODUCT- Account -[TRANSFER]-> Account -[TRANSFER]-> ExternalAccount (wires)
                        ^  ^                                  
            HOLDS_ACCOUNT  ON_ACCOUNT <- Alert -FIRED_UNDER-> RuleVersion -VERSION_OF-> Rule -IMPLEMENTS_CONTROL-> Control
                        |                  |                       ^
Person/Business:Customer                GROUPED_IN            PRODUCED <- ChangeRequest <-CONCERNS- AuditFinding
   |  |  |  |                              v
   |  |  |  +-USES_DEVICE-> Device -CONNECTED_FROM-> IPAddress
   |  |  +-LIVES_AT|REGISTERED_AT-> Address     HAS_PHONE-> Phone   HAS_EMAIL-> Email
   |  +-DIRECTOR_OF|OWNS|UBO_OF-> Business      AmlCase <-FROM_CASE- SAR -FILED_UNDER-> Regulation
   |                                               |                  |  -SUBMITTED_TO-> Authority(NCA)
   +<-OF_CUSTOMER- KycReview                 CONCERNS_ACCOUNT        +<-FOR_SAR- DamlRequest -RESTRAINS-> Account
   +<-SCREENED- ScreeningResult -MATCHED-> WatchlistEntry
   +<-CLAIMANT- Claim -PAID_TO-> Account     Claim <-ABOUT_CLAIM- Complaint <-REFERS- FosCase
   +<-BORROWER- CreditFacility -REPORTED_IN-> CapitalReturn -SUBMITTED_TO-> Authority(PRA)
AccountRestriction -ON_ACCOUNT-> Account, -ORDERED_IN-> AmlCase
```

Every operational record also has `-[:RECORDED_IN]->(Dataset)`, and many have `WorkItem`s about them (see the enterprise layer below).

## Nodes

Every node has `sid` (its key, such as `acct:37356`) and `name`. Most have `code`.

| Label | Count | Key properties (type, example) |
|---|---:|---|
| `Account` | 100,019 | `account_idx` int `37356` (0-99,999 from the source; 100,000+ planted), `account_number` str `"01947533"`, `sort_code` str, `balance` float, `risk_score` float (source), `opened_date` str, `channel` str (`branch`, `app`, `online`, `phone`, `rm`), `status` str (`open`, `frozen`, `exit_notice`), `is_joint` bool, `source_account_id` int, `source_customer_name` str `"Customer_7"` |
| `Customer` | 54,772 | Always also `Person` or `Business`. `customer_ref` str `"CB-P000123"`, `customer_type` str, `risk_rating` str (`low`, `medium`, `high`), `kyc_status` str (`verified`, `edd_overdue`), `customer_since` str, `segment` str, `is_pep` bool, `vulnerable` bool |
| `Person` | 54,814 | 48,916 are customers; 5,898 are directors and owners who are not. `date_of_birth` str, `age` int, `nationality` str, `occupation` str, `pep_role` str (PEPs only) |
| `Business` | 6,872 | 5,856 are customers; 1,016 are holding companies in ownership chains. `company_number` str, `incorporated_date` str, `registered_country` str, `sic_code` str, `industry` str, `declared_turnover` float |
| `Address` | 39,063 | `line1`, `town`, `postcode`, `kind` (`residential`, `trading`, `registered office`) |
| `Device` | 10,967 | `device_id`, `model`, `os`, `emulator` bool, `rooted` bool |
| `IPAddress` | 10,030 | `ip`, `kind` (`residential`, `mobile`, `hosting`), `isp`, `is_vpn` bool |
| `Phone`, `Email` | 9,523, 9,484 | `number`; `address`, `domain` (fictional `.example` domains) |
| `Branch` | 70 | `sort_code`, `town`, `lat`, `lon`, `postcode_area` |
| `Region` | 10 | `name` |
| `Product` | 15 | `code` (`CLS`, `PRM`, `BBA`, `BCA`...), `segment`, `category` (`current`, `savings`, `credit`) |
| `ExternalAccount` | 118 | Beneficiaries and remitters at foreign banks: `beneficiary_name`, `bank_name`, `country`, `iban`, `high_risk_corridor` bool, `offshore` bool |
| `Rule` | 10 | Monitoring scenarios: `code` `"TM-STR-01"`, `typology`, `logic` |
| `RuleVersion` | 18 | `version` `"v3"`, `effective_from`, `effective_to` (absent on the live version), `threshold_amount` float, `window_days` int, `min_count` int, `is_current` bool |
| `Alert` | 3,055 | `rule_code`, `status` (`open`, `escalated`, `closed_false_positive`, `closed_no_further_action`), `score` float, `created_at`, `tx_ids` list of int `[9100231, 9100244]`, `tx_count` int, `amount` float, `disposition` |
| `AmlCase` | 170 | `typology` (`cycle shell ring`, `money mule`, `structuring`...), `status` (`open`, `investigating`, `closed_sar`, `closed_no_sar`), `opened_at`, `closed_at`, `amount` float |
| `SAR` | 107 | `kind` (`standard`, `DAML`), `submitted_at`, `nca_reference`, `days_from_case` int |
| `DamlRequest` | 25 | `decision` (`consent_granted`, `consent_refused`, `deemed_consent`), `decided_at`, `moratorium_end`, `held_amount` float |
| `AccountRestriction` | 688 | `kind` (`freeze`, `exit_notice`), `placed_at`, `reason`, `status` |
| `KycReview` | 10,289 | `kind` (`onboarding_cdd`, `onboarding_edd`, `periodic`, `edd_refresh`), `status` (`completed`, `overdue`, `in_progress`, `scheduled`), `due_date`, `completed_date`, `flag` str, `override` bool, `override_reason`, `risk_rating_set` |
| `ScreeningResult` | 1,902 | `list_kind` (`sanctions`, `pep`, `adverse_media`), `status` (`false_positive`, `pending_review`, `true_match`), `match_score` float, `screened_at` |
| `WatchlistEntry` | 502 | `list_name` (`UK Sanctions List (OFSI)`, `PEP database`, `Adverse media`), `category` (sanctions regime or PEP position), `country`, `listed_on` |
| `Claim` | 1,268 | APP scam claims: `scheme` (`PSR reimbursement requirement` from 7 Oct 2024, `CRM code (voluntary)` before), `scam_type`, `amount` float, `reimbursed` float, `excess` float, `decision`, `reported_at`, `decided_at`, `business_days_to_decide` int, `stop_the_clock` bool, `vulnerable` bool, `vulnerability_assessed` bool, `tx_ids` list of int, `on_us` bool |
| `Complaint` | 1,330 | `category`, `received_at`, `final_response_at`, `status`, `outcome`, `within_8_weeks` bool, `root_cause`, `consumer_duty_outcome` |
| `FosCase` | 157 | `referred_at`, `outcome` (`upheld`, `not_upheld`, `pending`), `decided_at`, `award` float |
| `CreditFacility` | 4,040 | `kind` (product code), `credit_limit` float, `exposure` float, `ifrs9_stage` int, `pd` float, `lgd` float, `risk_weight` float, `rwa` float, `arrears_days` int |
| `CapitalReturn` | 8 | COREP C 07.00 and C 01.00 for each 2024 quarter: `template`, `period_end`, `submitted_at`, `cet1_ratio` float, `total_rwa` float (Q4 C 07.00) |
| `ChangeRequest` | 19 | `raised_at`, `approved_at`, `deployed_at`, `status`, `change_type`, `summary`, `test_evidence` bool, `pir_completed` bool |
| `Authority` | 9 | `code` (`NCA`, `FCA`, `PRA`, `PSR`, `ICO`, `OFSI`, `FOS`, `HMT`, `CH`) |
| Enterprise layer | | `Employee` 1,018, `WorkItem` 23,746, `Role` 64, `ProcessStep` 73, `Control` 52, `Requirement` 47, `SOP` 23, `KPI` 22, `Risk` 22, `Dataset` 25, `System` 14, `BusinessProcess` 12, `Regulation` 11, `AuditFinding` 10, `RemediationAction` 10, `Policy` 9, `Audit` 5 and the org units. See [the enterprise layer](../../docs/enterprise-layer.md). Roles carrying a senior manager function have `smf`, for example `SMF17 Money Laundering Reporting Officer`. |

## Edges

| Type | From | To | Count | Properties |
|---|---|---|---:|---|
| `TRANSFER` | `Account`, `ExternalAccount` | `Account`, `ExternalAccount` | 900,535 | `tx_id` int, `amount` float, `timestamp` str, `description` str, `is_fraud` bool, `channel` str (`Faster Payments`, `BACS`, `Direct Debit`, `Card`, `ATM`, `SWIFT`, `CHAPS`, `Cash deposit`) |
| `HOLDS_ACCOUNT` | `Customer` | `Account` | 106,330 | `role` (`primary`, `joint`), `since` |
| `OF_PRODUCT` | `Account`, `CreditFacility` | `Product` | 104,059 | |
| `DOMICILED_AT` | `Account` | `Branch` | 100,019 | |
| `OPENED_BY` | `Account` | `Employee` | 20,679 | branch openings since 2012 |
| `MANAGED_BY` | `Customer` | `Employee` | 10,300 | relationship managers and personal bankers |
| `LIVES_AT`, `REGISTERED_AT` | `Person`, `Business` | `Address` | 48,916, 5,856 | `since` |
| `USES_DEVICE` | `Customer` | `Device` | 11,130 | `first_seen` |
| `CONNECTED_FROM` | `Device` | `IPAddress` | 10,762 | `last_seen` |
| `HAS_PHONE`, `HAS_EMAIL` | `Customer` | `Phone`, `Email` | 9,484 each | |
| `DIRECTOR_OF` | `Person` | `Business` | 9,036 | `appointed`, `role` |
| `OWNS` | `Person`, `Business` | `Business` | 9,559 | `share` float (0-1) |
| `UBO_OF` | `Person` | `Business` | 8,543 | `effective_share` float (percent, through the chain) |
| `WORKS_AT` | `Employee` | `Branch` | 447 | |
| `IN_REGION` | `Branch` | `Region` | 70 | |
| `IMPLEMENTS_CONTROL` | `Rule` | `Control` | 10 | |
| `VERSION_OF` | `RuleVersion` | `Rule` | 18 | |
| `FIRED_UNDER` | `Alert` | `RuleVersion` | 3,055 | |
| `ON_ACCOUNT` | `Alert`, `AccountRestriction` | `Account` | 3,743 | |
| `CLOSED_BY` | `Alert` | `Employee` | 1 | |
| `GROUPED_IN` | `Alert` | `AmlCase` | 330 | |
| `CONCERNS_ACCOUNT`, `SUBJECT`, `INVESTIGATED_BY` | `AmlCase` | `Account`, `Customer`, `Employee` | 599, 625, 170 | |
| `FROM_CASE`, `ABOUT_SUBJECT` | `SAR` | `AmlCase`, `Customer` | 107, 543 | |
| `FILED_UNDER` | `SAR`, `CapitalReturn` | `Regulation` | 115 | |
| `SUBMITTED_TO` | `SAR`, `CapitalReturn` | `Authority` | 115 | |
| `FOR_SAR`, `RESTRAINS` | `DamlRequest` | `SAR`, `Account` | 25, 131 | |
| `ORDERED_IN` | `AccountRestriction` | `AmlCase` | 688 | |
| `OF_CUSTOMER`, `REVIEWED_BY` | `KycReview` | `Customer`, `Employee` | 10,289 each | |
| `APPROVED_BY` | `KycReview`, `SAR`, `AccountRestriction`, `ChangeRequest`, `CreditFacility` | `Employee` | 4,954 | |
| `SCREENED`, `MATCHED`, `DISPOSITIONED_BY` | `ScreeningResult` | `Customer` or `Person`, `WatchlistEntry`, `Employee` | 1,902 each | |
| `PART_OF_REVIEW` | `ScreeningResult` | `KycReview` | 1 | |
| `CLAIMANT`, `FROM_ACCOUNT`, `PAID_TO`, `UNDER` | `Claim` | `Customer`, `Account`, `Account`, `Regulation` | 1,268 each | |
| `HANDLED_BY` | `Claim`, `Complaint` | `Employee` | 2,598 | |
| `RAISED_BY` | `Complaint`, `ChangeRequest` | `Customer`, `Employee` | 1,349 | |
| `ABOUT_ACCOUNT`, `ABOUT_CLAIM`, `ABOUT_RESTRICTION` | `Complaint` | `Account`, `Claim`, `AccountRestriction` | 1,216, 115, 65 | |
| `REFERS`, `DECIDED_BY_BODY` | `FosCase` | `Complaint`, `Authority` | 157 each | |
| `BORROWER`, `LINKED_ACCOUNT`, `REPORTED_IN` | `CreditFacility` | `Customer`, `Account`, `CapitalReturn` | 4,040 each | |
| `CHANGED` | `ChangeRequest` | `Rule`, `System` | 19 | |
| `PRODUCED`, `DEPLOYED_BY` | `ChangeRequest` | `RuleVersion`, `Employee` | 8, 18 | |
| `CONCERNS` | `AuditFinding` | `ChangeRequest` | 2 | |
| `IMPLEMENTED_BY` | `RemediationAction` | `ChangeRequest` | 1 | |
| `ENFORCED_BY` | `Regulation` | `Authority` | 13 | |
| `RECORDED_IN` | every operational record | `Dataset` | 264,573 | |
| Enterprise layer | | | | `ASSIGNED_TO`, `ABOUT`, `INSTANCE_OF`, `NEXT` for 23,746 work items, and the shared types in [the enterprise layer](../../docs/enterprise-layer.md) |

Edge directions to remember: money flows along `TRANSFER` from payer to payee. Ownership points from owner to owned (`(p:Person)-[:OWNS*1..4]->(b:Business)`). Records point at what they are about (`Alert -> Account`, `KycReview -> Customer`, `Claim -> Account`).

## Stories in the data

The 100 source cycles are the base layer. Each runs within a few hours somewhere in 2024; 93 raised at least one alert and became a case, and query 4 finds the rings no case covers. Six stories sit on top.

1. **The September mule herd.** Fourteen customers aged 18 to 23 were onboarded between 3 and 15 September 2024, all on one rooted Android emulator (`Device` with 14 users) behind one hosting-range IP. Twenty-three customers, ten of them aged 68 or over, paid them about 218,000 GBP between October and early December 2024 in impersonation, investment and purchase scams. The mules forwarded the money within hours, to each other, to a crypto exchange in Lithuania, and into account 16693 (38 transfers between 11 October and 30 November). On 14 December account 16693 starts one of the source data's 6-account fraud cycles. Monitoring alerted on only 4 of the 14 accounts; that case went to a SAR with a DAML that the NCA refused. The other 10 accounts are still open.
2. **The APP victim and the banker.** Dorothy Pennington, 79 and flagged vulnerable, sent 24,500 GBP in two payments to mule account `01947533` on 12 November 2024 after a bank impersonation call. Calder reimbursed her in full under the PSR rules. The receiving account is Calder's own: opened at the Leicester branch on 8 September 2024 by a personal banker who also approved the override of a failed liveness check and an unverified address, raising and approving it alone. Six claims point at that account and none was referred to the FIU (finding F-APP-02).
3. **The PEP with an overdue EDD.** Arman Seitkali, a former deputy minister of energy of Kazakhstan and a true PEP screening match since 2019, owns 60 percent of Halvard Marine Logistics Ltd through Orrin Holdings Limited (BVI) and is its director. Both EDD refreshes were due on 30 April 2024 and are still overdue. Between July and November 2024 Halvard wired about 5.0m GBP in nine SWIFT payments to the UAE, Cyprus, the BVI and Kazakhstan, against a declared turnover of 1.2m GBP, funded by inbound wires from a Kazakh energy transit company. The single alert (TM-HRC-04) was closed at level 1 as "consistent with known trade activity".
4. **The silenced structuring rule.** Change CR-2024-0117 on 14 March 2024 was meant to extend TM-STR-01's window to 7 days. It was raised and approved on the same day with no test evidence, and deployed `threshold_amount` 90,000 instead of 9,000. The rule looks for credits between the threshold and 10,000 GBP, so it can no longer fire. Its v2 version raised 14 alerts in early 2024: 6 on three-credit patterns and 8 on source structuring credits. v3 has raised none. Since the change, 8 accounts received three credits of about 3,200 GBP within 3 days, and 67 source structuring credits of 9,999 GBP arrived between 20 March and 14 December, all unalerted. Internal audit raised F-TM-01 (high) in November 2024; the remediation was due 28 February 2025 and is overdue; the fix, CR-2025-0031, is approved but not deployed.
5. **The sanctioned owner three layers up.** Corvane Trading Ltd (Manchester) is owned by Brightwater Ventures Ltd (Cyprus), 70 percent owned by Talvik Holdings SA (Panama), owned by Ruslan Teremov, designated on the UK Sanctions List under the Russia regime on 21 August 2024. Screening covered only the nominee director (finding F-SAN-01). Corvane made 6 cross-border payments, about 1.13m GBP, after the designation. Nobody has screened Teremov, frozen the account or reported to OFSI.
6. **The FOS decision.** Graham Whitlow, 71, was also a victim of the herd. His 8,900 GBP claim was declined for gross negligence without a vulnerability assessment. He complained, Calder did not uphold it, and the Financial Ombudsman upheld it on 4 March 2025 with a 9,200 GBP award; he had been recently bereaved. This is the Consumer Duty trace in query 17.

Around these: about 2,800 false-positive alerts drawn from real patterns in the source transfers (velocity spikes, many-payer bursts, rapid pass-through, dormancy gaps, reciprocal payments), an alert backlog from December 2024, 618 overdue EDD refreshes, 1,268 APP claims of which about 1,200 sit on real source transfers, and about 360 legitimate trade wires in and out of 180 business customers.

## Questions to ask

All of these run in [`queries.cypher`](queries.cypher).

1. Which 4- to 7-hop transfer cycles pass through account 37356? (query 3, 4-7 hops over the full 900k edges)
2. Which high-value transfer rings has no AML case looked at? (query 4)
3. Which device is shared by the most customers, and how much did their accounts receive and from how many payers? (query 5)
4. Where does the herd's money go: which fraud cycle does it reach within two hops? (query 6, 9 to 12 hops)
5. For each mule account, how many victims, how many over 70, how much was claimed and reimbursed? (query 7)
6. Who opened the account that Dorothy Pennington's money went to, who approved its KYC override, and are they the same person? (query 8)
7. Why has the structuring rule been silent since March 2024, and which change did it? (queries 9 and 10)
8. Which regulations does that broken change breach, through which controls and findings, and who owns the fix? (query 11, 10 hops)
9. Which PEP has an overdue EDD while their company wires money to high-risk corridors, and who closed the alert? (queries 12 and 13)
10. Is any customer owned, through two to four layers, by a person on the UK Sanctions List, and what did it pay after the designation? (query 14)
11. For each monitoring rule, how many alerts became cases and SARs under POCA section 330, and who is the accountable SMF? (query 15, 10 hops)
12. Which SARs had a DAML refused, what is held, and how many distinct payers fed those accounts? (query 16)
13. Which FOS-upheld complaints trace back to the vulnerability control and its audit finding? (query 17)
14. Which branch bankers approve their own IDV overrides, and do APP claims land on those accounts? (query 18)
15. Where do the staff hours go: which steps take the most hours, breach their SLA most often and still have open work, and who does them? (query 20)

Ideas to go further:
- Count fraud by month: each source cycle runs within a few hours, and the cycles are spread across 2024.
- Run query 4 without the `amount > 5000.0` predicate: about 9 transfers leave each account, so unfiltered 4-7 hop cycles exist everywhere. Rank them by amount, time ordering or shared identities.
- Join cycles to identities: rings whose members share a device, phone or formation-agent address.
- Re-run the structuring rule with its v2 parameters on the transfers since March 2024 and write the lookback alerts back.

## How it links to the enterprise layer

- Every operational record has `RECORDED_IN` to its dataset: accounts to `Deposit accounts ledger` (Calder Core Ledger), alerts to `Monitoring alerts` (Transaction monitoring engine), SARs and DAMLs to `SAR and DAML register` (Financial crime case manager), claims to `APP scam claims` (Fraud and claims platform), and so on.
- `WorkItem`s exist for alerts (generate, level 1, level 2, escalate), cases, SARs, restrictions and exits, KYC reviews, APP claims, complaints, rule changes, credit facilities and COREP returns, each `ASSIGNED_TO` an employee, with `hours_taken`, `sla_breached` and `status`. Each `ProcessStep` is `PERFORMED_BY` a role and carries an `automatable` flag for work the company thinks software could do. Query 20 ranks the steps by staff hours, SLA breaches and open work.
- `Rule -[:IMPLEMENTS_CONTROL]-> Control` ties monitoring scenarios to `tm_coverage`, which satisfies MLR 2017 regulations 18 and 28(11) and SYSC 6.1.
- `SAR -[:FILED_UNDER]-> Regulation (POCA)` and `Claim -[:UNDER]-> Regulation (PSR or Consumer Duty)` let a trace start at the record and climb to requirement, control, owning role and named employee.
- Senior manager functions are on `Role.smf`: SMF17 (MLRO), SMF16 (compliance oversight), SMF4 (chief risk officer), SMF1 (chief executive), SMF24.
- Opportunities for an agent here include level 1 alert triage, network analysis around a case, KYC and EDD refreshes, first drafts of SARs, APP claim decisions inside the deadline, complaints triage, and checking that monitoring rules still fire after a change.

## Write-back examples

The graph ships with no agents. Register your agent first as an `Agent` node, for example `(g:Agent {code: "my_agent"})`, as shown in [building agents](../../docs/building-agents.md). Then it can record what it did.

Your agent escalates an alert after triage, citing the SOP:

```python
c.set_graph("retail_banking")
c.new_change()
c.query('MATCH (ag:Agent {code: "my_agent"}), (st:ProcessStep {code: "tm_l1"}), (al:Alert {code: "AL-003012"}), '
        '(s:SOP {code: "sop_tm_triage"}) '
        'CREATE (a:AgentAction {sid: "act:my-001", name: "Escalate AL-003012", kind: "triage_decision", '
        'summary: "Payer also alerted in last 90 days", outcome: "escalated", at: "2025-03-31T10:00:00", '
        'confidence: 0.82, review_status: "pending_review"})-[:TAKEN_BY]->(ag), '
        '(a)-[:FOR_STEP]->(st), (a)-[:ON]->(al), (a)-[:CITES]->(s)')
c.query("CHANGE SUBMIT")
c.checkout("main")
```

The node and its edges are created in one statement, so the change needs no `COMMIT` and adds a single commit to the graph. Put everything one run of your agent writes into one change like this, rather than one change per action (see [building agents](../../docs/building-agents.md#keep-the-history-small)).

Other writes that fit this graph:

- **Widen the herd case**: a `WorkItem {status: "open"}` on step `inv_network` `ABOUT` the herd `AmlCase`, plus `(case)-[:CONCERNS_ACCOUNT]->(account)` for the 10 unalerted mule accounts.
- **Lookback alerts**: new `Alert {rule_code: "TM-STR-01", tx_ids: [...], status: "open"}` nodes `FIRED_UNDER` the v2 `RuleVersion`, `ON_ACCOUNT` each account found by query 10, with an `AgentAction` from your agent that `CITES` finding `F-TM-01`.
- **Sanctions escalation**: a `ScreeningResult {list_kind: "sanctions", status: "pending_review"}` that `SCREENED` Ruslan Teremov and `MATCHED` his `WatchlistEntry`, and an `AccountRestriction {kind: "freeze"}` `ON_ACCOUNT` Corvane's account, citing requirement `ofsi_freeze`.
- **FIU referral**: an `AmlCase {typology: "money mule"}` with `CONCERNS_ACCOUNT` to account `01947533` and the 7 `Claim`s that paid it.
- **Overdue EDD escalation**: an `AgentAction` `ON` the overdue `KycReview`, `CITES` requirement `mlr_r35`, plus an open `WorkItem` assigned to the MLRO.

## Caveats

- Ordinary source transfers are uniformly random between accounts and capped at 500 GBP, so customer behaviour (salary in, bills out) is not realistic at the account level. Use descriptions and the planted stories for behaviour; use the source cycles for graph structure.
- Only about 10,000 customers (the digitally active subset, the rings and the story customers) have device, IP, phone and email nodes.
- All counterparties of the source transfers are Calder customers, so every claim on a source transfer is "on-us".
- Requirement texts paraphrase the rules; they are not legal text.
