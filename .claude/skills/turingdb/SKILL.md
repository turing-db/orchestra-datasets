---
name: turingdb
description: >
  Query, explore, build agents on and write back to the five Orchestra datasets (petrochem_ops,
  insurance_claims, retail_banking, energy_grid, global_shipping) with TuringDB 3.1 and its Cypher dialect.
  TRIGGER when: the user asks about any of these graphs or their companies (Norvane Chemicals, Harbourline
  Mutual, Calder Bank, Severn Vale Power Networks, Meridian Line); code imports `turingdb`; the user mentions
  TuringDB, Cypher or the visualizer; the user wants to start the server, run or write a query, build an
  agent on a graph, or write records back. SKIP: questions unrelated to these graphs or to TuringDB.
---

# TuringDB 3.1 for the Orchestra datasets

Every rule below was tested on TuringDB 3.1 against these graphs. When something here disagrees with
older TuringDB docs or blog posts, trust this file.

## 1. Make sure the server is up

```bash
./start.sh     # safe to re-run: starts TuringDB on :6666 (visualizer :8080) and loads all five graphs
./stop.sh
```

If `./start.sh` fails with "no wheel for this platform" (macOS 14 or older, an Intel Mac, Windows), use
`docker compose up -d` (same ports).

## 2. Connect and query from Python

```python
from turingdb import TuringDB
c = TuringDB(host="localhost", port=6666)   # host name + port, not "http://..."
c.set_graph("energy_grid")                  # petrochem_ops | insurance_claims | retail_banking | energy_grid | global_shipping
df = c.query("MATCH (o:Outage) RETURN o.cause, count(o) AS n ORDER BY n DESC")  # -> pandas DataFrame
df = c.query("MATCH (c:Claim {claim_id: $id}) RETURN c.claim_status", {"id": "CM005080"})   # parameters work
```

- After a server restart the graphs are on disk but not in memory. `./start.sh` loads them. In your own
  code, call `c.load_graph(name)` and catch `TuringDBException` if it is already loaded.
- Example queries: `python scripts/queries.py <graph> [numbers]`, or `--check` to run all of them.

## 3. Before writing a query

1. Read `datasets/<graph>/README.md`. It has the schema, property names, edge directions and conventions.
   The shared enterprise layer is in `docs/enterprise-layer.md`.
2. Check names live if unsure: `CALL db.labels()`, `CALL db.edgeTypes()`, `CALL db.propertyTypes()`.
3. **An unknown label, edge type or property returns 0 rows or nulls, not an error.** If a query returns
   nothing, check spelling and arrow direction first.
4. Every node has a unique `sid` and a `name`; most have a `code`. Dates and timestamps are ISO strings:
   compare them as strings.
5. Edge directions that trip people up:
   - `energy_grid`: supply edges point **upstream**: `Customer -SUPPLIED_VIA-> ServicePoint -FED_FROM-> LVFeeder -FED_FROM-> ...`
     up to the grid supply point. A blast radius walks `FED_FROM` backwards: `<-[:FED_FROM*1..8]-`.
     Ownership is `Company -OWNS {share}-> Company|GenerationSite`.
   - `petrochem_ops`: genealogy points to inputs: `Lot -CONSUMED-> IntermediateLot -CONSUMED-> RawMaterialLot`.
     Supplier tiers: `SupplierSite -SOURCES_FROM-> SupplierSite`. `IntermediateLot` is a second label on `Lot`.
   - `retail_banking`: `Account -TRANSFER {amount, timestamp, tx_id}-> Account`, from payer to payee.
     Customers are `Person:Customer` or `Business:Customer`.
   - `insurance_claims`: `Claimant -FILED-> Claim -REPAIRED_BY|TREATED_BY|REPRESENTED_BY-> Provider`.
     The insurance contract is `InsurancePolicy`; `Policy` is an internal policy document.
   - `global_shipping`: a shipment's route is `Shipment <-OF_SHIPMENT- ShipmentTransport -VIA_TRANSPORT-> Transport -LOAD_AT|DISCHARGE_AT-> TransportCall`.
   - Enterprise layer, every graph: `WorkItem -INSTANCE_OF-> ProcessStep <-HAS_STEP- BusinessProcess`,
     `WorkItem -ABOUT-> record`, `WorkItem -ASSIGNED_TO-> Employee`, `Employee -HAS_ROLE-> Role`, `Requirement -SATISFIED_BY-> Control -APPLIES_TO-> ProcessStep`.

## 4. Cypher that works on 3.1

`MATCH`, `WHERE`, `RETURN`, `ORDER BY`, `SKIP`, `LIMIT`, `DISTINCT`, `count/sum/avg/min/max/collect`,
`WITH ... WHERE`, `WITH DISTINCT`, `OPTIONAL MATCH`, `UNWIND`, `IN [...]`, `CASE WHEN`,
`EXISTS { MATCH ... }`, `NOT EXISTS { ... }`, `STARTS WITH`, `CONTAINS`, `IS NULL`, `labels(n)`,
`labels(n)[0]`, `type(r)`, `size()`, `toLower()`, `round()`, `abs()`, `substring()`, list slicing,
`nodes(p)`, `relationships(p)`, `length(p)`, `all(r IN relationships(p) WHERE ...)`,
`reduce(x = 1.0, r IN relationships(p) | x * r.share)`, alternation `[:A|B]`, and variable-length paths
`-[:T*1..4]->`, `-[*1..3]-`.

```cypher
// every customer that received a lot made from a contaminated raw material (petrochem_ops)
MATCH (r:RawMaterialLot {contaminated: true})<-[:CONSUMED*1..2]-(l:Lot)<-[:CARRIES_LOT]-(s:Shipment)
      -[:DELIVERED_TO]->(:CustomerSite)<-[:HAS_SITE]-(c:Customer)
RETURN c.name, count(DISTINCT l) AS lots ORDER BY lots DESC

// transfer cycles of 4 to 7 hops through one account, all legs above 5,000 (retail_banking)
MATCH p = (a:Account {account_idx: 37356})-[:TRANSFER*4..7]->(a)
WHERE all(r IN relationships(p) WHERE r.amount > 5000.0)
RETURN [n IN nodes(p) | n.account_idx] AS ring
```

- **Always bound variable-length paths** (`*1..8`, never a bare `*`). Use `count(DISTINCT x)` to count
  entities rather than paths, and `WITH DISTINCT` before summing when a pattern fans out.
- **The same relationship can match twice in one pattern.** `(f)<-[:CONNECTS]-(n)-[:CONNECTS]->(f2)` can
  return `f2 = f`. Add `WHERE f2 <> f`.
- **Not supported:** `=~` regex, `keys()`, `properties()`, `split`, `rand()`, percentiles and stdev, map
  projection, `DROP GRAPH`, `FOREACH`, `SET n:Label`. Do these in pandas after the query.
- `=` between two doubles is an error: compare doubles with `<` and `>`.
- Words like `graph`, `from`, `load`, `index`, `search`, `vector` can break property names in `CREATE` or
  `{...}` maps. Wrap them in backticks if a parse error points at one.
- `RETURN n` returns an internal id, not the node. Return properties by name.
- Each property name has one type across the whole graph. Writing a string to a property that holds
  numbers fails.

## 5. Writing back

The data has no agents in it: every `WorkItem` is assigned to an `Employee`. An agent registers itself once
as an `Agent` node, then records its work as `AgentAction` and `WorkItem` nodes (suggested shapes in
`docs/building-agents.md`). Writes happen inside a change and reach `main` on `CHANGE SUBMIT`.

**Keep the commit history small.** TuringDB keeps every commit. A change with no `COMMIT` inside it adds one
commit on submit, however many statements it holds; each `COMMIT` adds another. So:
- write everything one run produces in **one change**, submitted once at the end, never a change per action;
- create each new node **together with its edges** in one `MATCH ... CREATE` statement. A node created in a
  change is invisible to `MATCH` until `COMMIT`, so separate edge statements would force a `COMMIT` each time;
- `COMMIT` only when a later statement must match a node created earlier in the change (registering the agent);
- record decisions, not every read.

```python
c.set_graph("petrochem_ops")
c.new_change()
for a in actions:                       # everything this run decided
    c.query('MATCH (g:Agent {code: "my_agent"}), (s:ProcessStep {code: $step}), (cp:Complaint {code: $record}) '
            'CREATE (x:AgentAction {sid: $sid, name: $s, kind: "trace", summary: $s, outcome: "drafted", '
            'at: "2026-12-12T10:00:00", confidence: 0.9, review_status: "pending_review"})-[:TAKEN_BY]->(g), '
            '(x)-[:FOR_STEP]->(s), (x)-[:ON]->(cp)', a)
c.query("CHANGE SUBMIT")                # one commit for the whole run
c.checkout("main")
```

- If any node in the `MATCH` is missing, the statement creates nothing. Check the codes first.
- `CALL db.history()` lists the commits, to check how much an agent has added.
- Give every new node a unique `sid`, and keep property types as the graph has them (`confidence` is a
  float, dates are ISO strings).
- A change you never submit is a sandbox: write a what-if, query it, then `c.checkout("main")` to leave it.
  Nothing reaches main, so use this for experiments rather than submitting and undoing.
- Every commit is kept. `CALL db.history()` lists them, and `c.set_commit(hash)` reads the graph as it was.

## 6. Answering a question well

1. Restate the question as a path through the schema, for example "which control failed on this claim"
   becomes `Claim <-ABOUT- WorkItem -INSTANCE_OF-> ProcessStep <-APPLIES_TO- Control`.
2. Write the query, run it, and show the rows.
3. Follow the question as many hops as it needs: record, process step, control, requirement, regulation,
   accountable person.
4. Name the nodes the answer relies on by `code` or `sid`, and mention the caveats in the dataset README.
