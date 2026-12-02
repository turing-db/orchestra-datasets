![Operational datasets for your agents](assets/banner.jpg)

# Orchestra datasets

Five graph datasets, each the operating data of one fictional company, ready to load into [TuringDB](https://turingdb.ai). Each company is run entirely by people: every process step is done by a role, every piece of work is assigned to an employee, and the graph records how long it took and whether it met its SLA. The challenge is to find where agents make that operation faster, cheaper or safer, and build them. Agents traverse the graph, query it, reason over it and write their own records back.

Each graph holds two layers:
- **The company's records:** lots and shipments, claims and payments, accounts and transfers, assets and outages, voyages and containers.
- **The enterprise layer around them:** departments, people and roles, processes and their steps, SOPs, systems, regulations, controls, risks, audits, and the work queue of every step with the hours it took. It is the same in all five graphs ([docs/enterprise-layer.md](docs/enterprise-layer.md)).

Because both layers are linked, questions can run deep. A typical one goes from a single record, through the process step it sat in and the control on that step, to the regulation behind it and the person accountable.

## The datasets

| Dataset | Company | Nodes | Edges | Node types | Edge types |
|---|---|---:|---:|---:|---:|
| [petrochem_ops](datasets/petrochem_ops/) | Norvane Chemicals, chemical manufacturer | 109,727 | 451,416 | 72 | 127 |
| [insurance_claims](datasets/insurance_claims/) | Harbourline Mutual, US auto insurer | 108,931 | 404,452 | 59 | 108 |
| [retail_banking](datasets/retail_banking/) | Calder Bank, UK retail bank | 289,804 | 1,787,846 | 50 | 95 |
| [energy_grid](datasets/energy_grid/) | Severn Vale Power Networks, electricity distribution | 100,370 | 283,840 | 64 | 106 |
| [global_shipping](datasets/global_shipping/) | Meridian Line, container carrier | 112,298 | 460,023 | 137 | 194 |

Each dataset folder has a README with the full schema (every node and edge type, with properties and examples), the questions the graph can answer, and 20 example queries in `queries.cypher`.

### petrochem_ops

Five products made at two plants, January 2025 to November 2026. It covers:
- the substances and their hazards
- suppliers down to tier 4, including palm plantations
- raw material lots, production lots with full genealogy, and lab results
- equipment, sensors, alarms and maintenance
- incidents, permits and emissions
- 420 customers with their orders, deliveries, invoices and complaints

Ideas:
- An order to cash agent. Invoicing, lot allocation and restricted party screening are marked automatable and take thousands of staff hours, with SLA breaches on each.
- A complaint agent that traces a delivery back through lots, alarms and raw materials to a root cause and drafts the investigation.
- A recall agent that finds every customer exposed to a contaminated supplier lot.
- A compliance agent for deforestation rules, export controls and safety data sheet updates.
- A maintenance planner that weighs a deferred work order against the orders it would delay.

### insurance_claims

4,000 policyholders and 8,924 auto claims (2023 to 2025), including 22 labelled fraud rings. It covers:
- vehicles, and the repair shops, clinics and law firms on each claim
- shared addresses, phones and bank accounts
- policies and premiums
- claim documents, reserves and payments
- fraud scores and special investigations
- complaints to state regulators and state deadlines

Ideas:
- An SIU assistant. Recorded statements and records requests are the two biggest consumers of investigator hours, and both breach their SLA often.
- A fraud agent that finds rings through shared identities and providers, then follows the money to who approved it.
- A claims agent that checks each decision against the state deadline.
- A supervisor agent that reviews adjusters' overrides.
- A model-risk agent that spots where the fraud model misses a ring.

### retail_banking

100,000 accounts and 900,000 transfers in 2024. It covers:
- 100 transfer cycles hidden among the transfers
- the customers and businesses behind the accounts, with devices, addresses and ownership chains
- monitoring rules and their versions, alerts, AML cases and suspicious activity reports
- KYC reviews, sanctions screening, scam claims, complaints and credit

Ideas:
- A KYC refresh agent. Document and source of wealth refreshes take more staff hours than any step outside complaints, with hundreds of items open.
- An AML agent that finds transfer cycles no case covers.
- A mule-network agent that starts from a shared device.
- A KYC agent that walks ownership chains to a sanctioned or politically exposed owner.
- A rule-health agent that notices a monitoring rule has gone silent and traces it to the change that broke it.

### energy_grid

An electricity distribution network, from four grid supply points down to 11,355 customers' meters. It covers:
- substations, feeders, cables, switchgear, relays and control systems
- asset health and inspections
- faults, outages and restoration
- vulnerable customers and the compensation owed to them
- generation sites and their owners
- connection applications and network reinforcement

Ideas:
- A connections queue agent. Managing queue positions is marked automatable, is the most time-consuming step in the graph and has the largest open backlog.
- An outage agent that finds who is off supply, who depends on medical equipment, and which back-feed route restores most customers.
- An ownership agent that finds conflicts of interest several companies up.
- A connections agent that explains why an application is stuck.
- A cyber agent that maps a firmware advisory to the relays and substations it affects.

### global_shipping

One year of a container carrier's operations: 167 vessels, 75 real ports and chokepoints, voyages, bookings, containers and their events. It covers:
- shipping documents, customs and charges
- sanctions screening
- disruptions: weather, conflict, congestion and tariff changes
- service agreements with customers and their penalties

The schema follows [turingdb-shipping](https://github.com/turing-db/turingdb-shipping). Ideas:
- A billing agent. Recording freight payments is marked automatable and has the most SLA breaches of any step.
- A disruption agent that follows a closure or reroute to every affected customer, document and penalty.
- A tariff agent that finds exposed cargo already at sea.
- A sanctions agent that screens consignees through ownership.
- A reefer agent that connects a controller fault to an insurance claim and to other containers at risk.

### Stories in the data

Each dataset contains a few connected scenarios with known answers, hidden among thousands of ordinary records. Examples:
- a supplier contamination that ends in customer complaints
- a fraud ring paid while under investigation
- a monitoring rule set to the wrong threshold
- a cable failure that cascades to vulnerable customers
- a sanctioned owner behind a consignee

The dataset READMEs describe them. You can use them to test whether an agent finds the right answer.

## Finding the work and writing back

The graphs ship with no agents in them. Start from the work: every graph's example query "Where the hours go" ranks process steps by staff hours, SLA breaches and open items, and shows which steps the company marks as `automatable`. Each step links to its SOP, the data it reads, the controls on it and the people doing it today.

When an agent acts, it records what it did in the graph, linked to the record, the process step and what it relied on, and opens `WorkItem` nodes for people to pick up. Writes go through TuringDB changes, so an agent's work is versioned and can be reviewed before it is merged, and a what-if can be tried and thrown away.

- [docs/building-agents.md](docs/building-agents.md): finding work to automate, the agent loop, suggested shapes for writing back, query tips
- [examples/graph_agent.py](examples/graph_agent.py): a working Claude agent with three tools (read the schema, run read-only Cypher, record an action) that registers itself in the graph and works on any of the five

## Repo layout

```
datasets/<name>/README.md          what the graph holds, its schema, stories and questions
datasets/<name>/queries.cypher     20 example queries
datasets/<name>/<name>.jsonl.gz    the graph
docs/enterprise-layer.md           the layer shared by all five graphs
docs/building-agents.md            how agents read and write
examples/graph_agent.py            example agent
scripts/                           load the graphs, run the example queries
.claude/skills/turingdb/           TuringDB skill for Claude Code
```

## TuringDB quickstart

Works on macOS 15+ with Apple silicon, and on Linux.

```bash
pip install turingdb
git clone https://github.com/turing-db/orchestra-datasets && cd orchestra-datasets
./start.sh
```

`./start.sh` starts TuringDB with its visualizer and loads all five graphs. The first run imports them, and later runs load them from disk. Then:

- **Visualizer:** open http://localhost:8080, pick a graph and explore it.
- **Example queries:** `python scripts/queries.py petrochem_ops` runs one dataset's queries. `python scripts/queries.py --check` runs them all.
- **Python:**

  ```python
  from turingdb import TuringDB
  c = TuringDB(host="localhost", port=6666)
  c.set_graph("insurance_claims")
  df = c.query("""
      MATCH (r:FraudRing)<-[:PART_OF_RING]-(c:Claim)-[:REPAIRED_BY]->(p:Provider)
      RETURN r.fraud_ring_id, p.name, count(DISTINCT c) AS claims ORDER BY claims DESC LIMIT 5
  """)  # a pandas DataFrame
  ```

- **Stop:** `./stop.sh`. The graphs stay on disk.

If uv is installed, `./start.sh` uses it, so run the Python commands with `uv run`.

**On macOS 14 or older, an Intel Mac, or Windows**, use Docker. It uses the same ports:

```bash
docker compose up -d
docker compose exec turingdb uv run python scripts/queries.py petrochem_ops
```

**TuringDB in brief**
- Queries are Cypher: `MATCH (a)-[:REL]->(b) WHERE ... RETURN ...`, and `-[:REL*1..3]->` follows a relationship 1 to 3 times.
- Results come back as pandas DataFrames.
- `CALL db.labels()`, `CALL db.edgeTypes()` and `CALL db.propertyTypes()` list a graph's schema.
- An unknown label or property returns no rows rather than an error.
- Writes are versioned, like git: open a change, write, then submit it.

**With Claude Code:** open the folder with `claude` and ask in plain English, for example "start the graphs and show me which steps in petrochem_ops take the most staff hours". Claude reads [CLAUDE.md](CLAUDE.md) and the TuringDB skill in [.claude/skills/turingdb/](.claude/skills/turingdb/SKILL.md), which holds tested Cypher rules for TuringDB 3.1 and the shape of each graph.

**Links**
- TuringDB documentation: https://docs.turingdb.ai
- TuringDB: https://github.com/turing-db/turingdb
- TuringDB skills for Claude Code and other agents: https://github.com/turing-db/turingdb-skills
- The skill tuned for these five graphs: [.claude/skills/turingdb/SKILL.md](.claude/skills/turingdb/SKILL.md)

## About the data

Every company, person, account and transaction is fictional. Places, ports, chokepoints, product codes, substances and regulations are real. Each dataset README says which parts are real, derived or synthetic.
