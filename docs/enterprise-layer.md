# The enterprise layer (shared by every graph)

Every graph in this repo has two halves.

- **Operational records** are specific to the domain: plants, lots and orders; claims and policies; accounts and transfers; grid assets and outages; voyages and containers.
- **The enterprise layer** has the same node and edge types in every graph. It covers how the company is organised, which processes it runs, who does each step, the rules it must follow and the systems that hold its data.

Every company here is run by people. Each step of each process is performed by a role, every piece of work is assigned to an employee, and the graph records how long it took and whether it met its SLA. That makes it the place to look for work an agent could take on, and an agent that learns this layer once can work in any of the five graphs.

```
Enterprise -HAS_UNIT-> BusinessUnit -HAS_DEPARTMENT-> Department -HAS_TEAM-> Team <-MEMBER_OF- Employee
Employee -HAS_ROLE-> Role -IN_DEPARTMENT-> Department        Employee -REPORTS_TO-> Employee
Role -REPORTS_TO_ROLE-> Role

BusinessProcess -HAS_STEP-> ProcessStep -NEXT-> ProcessStep      BusinessProcess -HANDS_OFF_TO-> BusinessProcess
ProcessStep -PERFORMED_BY-> Role     ProcessStep -USES_SYSTEM-> System     ProcessStep -FOLLOWS-> SOP
ProcessStep -READS|WRITES-> Dataset  System -HOLDS-> Dataset              System -INTEGRATES_WITH-> System
KPI -MEASURES-> BusinessProcess      BusinessProcess|Policy|SOP|Control|Risk|System -OWNED_BY-> Role|Department

Regulation -HAS_REQUIREMENT-> Requirement -SATISFIED_BY-> Control -APPLIES_TO-> ProcessStep
Policy -IMPLEMENTS-> Regulation      SOP -IMPLEMENTS-> Policy             Control -DEFINED_IN-> Policy
Risk -MITIGATED_BY-> Control         Risk -THREATENS-> BusinessProcess
Audit -TESTED-> Control              AuditFinding -RAISED_IN-> Audit     AuditFinding -AGAINST-> Control
RemediationAction -ADDRESSES-> AuditFinding     RemediationAction -ASSIGNED_TO-> Employee
```

## Where the two halves meet

| Edge | Meaning |
|---|---|
| `(record)-[:RECORDED_IN]->(Dataset)` | The dataset (and through `HOLDS`, the system) a record lives in. Every main record type has it. |
| `(WorkItem)-[:INSTANCE_OF]->(ProcessStep)` | One step of a process carried out for one record. |
| `(WorkItem)-[:ABOUT]->(record)` | The record the work was about (a claim, a lot, an alert, an outage...). |
| `(WorkItem)-[:ASSIGNED_TO]->(Employee)` | The person who did it, or who holds it now. |
| `(WorkItem)-[:NEXT]->(WorkItem)` | The order the work happened in for that record. |
| `(Department)-[:BASED_AT]->(site)` | Where a department works, when the domain has sites. |

These edges make long questions possible. Two examples:

- "Which GDPR requirement covers the dataset this claim is in, which control satisfies it, and who owns that control?" This walks `Claim → Dataset ← ProcessStep ← Control ← Requirement ← Regulation`, then `Control → Role ← Employee`. That is 7 hops.
- "Which open work items breached their SLA on steps whose control failed its last audit?" This walks `WorkItem → ProcessStep ← Control ← AuditFinding → Audit`.
- "Where do staff hours go, and which of those steps are marked automatable?" This walks `BusinessProcess → ProcessStep ← WorkItem → Employee` and sums `hours_taken`.

## Node types

Every node in every graph has `sid` (a unique key such as `step:fnol_triage`) and `name`. Most also have `code`, a short human ID.

| Label | Key properties |
|---|---|
| `Enterprise` | `name`, `industry`, `hq_country`, `founded` |
| `BusinessUnit`, `Department`, `Team` | `name`, `code` |
| `Role` | `name`, `code`, `level` (0 chief executive, 1 unit head, 2 manager, 3 lead, 4 staff), `skills` (list) |
| `Employee` | `name`, `code`, `email` (fictional), `start_date` |
| `BusinessProcess` | `name`, `code`, `category` (core, support, control) |
| `ProcessStep` | `name`, `code`, `seq`, `sla_hours`, `automatable`, `description` |
| `SOP` | `name`, `code`, `version`, `summary`, `instructions` (list of strings, in order) |
| `System` | `name`, `kind` (ERP, CRM, MES...), `vendor`, `criticality` |
| `Dataset` | `name`, `record_labels` (list of the labels it holds), `classification`, `contains_pii`, `retention_years` |
| `Regulation` | `name`, `authority`, `jurisdiction`, `kind` (regulation, standard, internal) |
| `Requirement` | `name`, `text` |
| `Policy` | `name`, `version` |
| `Control` | `name`, `kind` (preventive, detective, corrective), `frequency`, `automated`, `effectiveness` |
| `Risk` | `name`, `category`, `likelihood` 1-5, `impact` 1-5, `rating` |
| `KPI` | `name`, `unit`, `target`, `actual`, `direction` |
| `Audit`, `AuditFinding`, `RemediationAction` | `date`, `auditor` / `severity`, `status`, `text` / `due`, `status` |
| `WorkItem` | `status` (done, open, plus blocked, queued or in_progress in some graphs), `opened_at`, `closed_at`, `hours_taken`, `sla_breached` |

## Where agents come in

The graphs ship with no agents in them. That is the starting point: a company where people do every step, and a record of how that work went. Places to look:

- `ProcessStep.automatable` marks steps the company thinks could be done by software. Join it to `WorkItem.hours_taken` and `sla_breached` to see what that would be worth.
- Open `WorkItem` nodes are the live backlog, each linked to its step, its record, its SOP and the person holding it.
- `SOP.instructions` lists each step's procedure in order, which an agent can follow.
- `Control`, `Requirement` and `Regulation` say what an agent must respect when it does that work.

When your agent starts writing into the graph, give it a node of its own and link it to the same layer. [Building agents](building-agents.md) has the suggested shapes.
