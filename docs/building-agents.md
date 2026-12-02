# Building agents on these graphs

Each graph is the operating data of one company. It holds the company's records (lots, claims, transfers, outages, voyages) and, around them, the enterprise layer of processes, steps, SOPs, controls, regulations and people described in [the enterprise layer](enterprise-layer.md).

All five companies are run by people. Every step is performed by a role, every work item is assigned to an employee, and each one records how long it took and whether it met its SLA. There are no agents in the data. Your agent is the first one, and the question is which work it should take on and how much better the operation runs once it does.

## Finding work worth automating

Start with where the time goes:

```cypher
// staff hours, SLA breaches and open work per step, with the company's own automatable flag
MATCH (p:BusinessProcess)-[:HAS_STEP]->(s:ProcessStep)<-[:INSTANCE_OF]-(w:WorkItem)-[:ASSIGNED_TO]->(e:Employee)
RETURN p.name AS process, s.code AS step, s.automatable AS automatable, count(w) AS items,
       round(sum(w.hours_taken)) AS hours, sum(CASE WHEN w.sla_breached THEN 1 ELSE 0 END) AS breached,
       sum(CASE WHEN w.status <> "done" THEN 1 ELSE 0 END) AS open, count(DISTINCT e) AS people
ORDER BY hours DESC LIMIT 20;
```

Then look at one step in depth: what it reads and writes, the SOP to follow, the controls on it, and the backlog.

```cypher
MATCH (s:ProcessStep {code: "o2c_credit"})-[:PERFORMED_BY]->(r:Role)
OPTIONAL MATCH (s)-[:FOLLOWS]->(sop:SOP)
OPTIONAL MATCH (s)-[:READS]->(d:Dataset)
OPTIONAL MATCH (c:Control)-[:APPLIES_TO]->(s)
RETURN s.name, r.name, sop.instructions, collect(DISTINCT d.name) AS reads, collect(DISTINCT c.name) AS controls;

MATCH (s:ProcessStep {code: "o2c_credit"})<-[:INSTANCE_OF]-(w:WorkItem)-[:ABOUT]->(rec), (w)-[:ASSIGNED_TO]->(e:Employee)
WHERE w.status <> "done"
RETURN w.code, w.opened_at, rec.code, e.name ORDER BY w.opened_at LIMIT 50;
```

Other places to look: work items that bounce between steps (`WorkItem -NEXT-> WorkItem`), steps whose controls failed an audit, people who hold far more open work than their team, and processes where one role is on most steps.

## The loop

1. **Find the record.** Look it up by `code` or `sid` (`MATCH (c:Complaint {code: "CP-2601"})`).
2. **Follow it out.** Walk as many hops as the question needs: record to upstream records, record to the process step it sits in, step to its controls, controls to the requirements and regulations they meet, and on to the people accountable.
3. **Decide.** Answer, flag, propose or draft.
4. **Write back.** Record what it did, linked to the record, the step and what it relied on. Hand anything a person must decide back as an open `WorkItem`.
5. **Read its own history.** The next run sees earlier actions, so agents can hand work to each other and to people through the graph.

## Writing back

TuringDB writes go through a change, like a branch. Create the nodes, `COMMIT` so later statements can see them, create the edges, then `CHANGE SUBMIT` to merge into main. Every node needs a unique `sid`. Property types are fixed per property name across the graph, so keep to the types below (`confidence` is a float, dates are ISO strings).

These are suggested shapes. Nothing in the data uses them yet, so you are free to change them, but following them keeps your writes queryable next to the enterprise layer.

```
(:Agent {sid, code, name, purpose, autonomy: "propose" | "act"})
    -[:CAN_PERFORM]->(:ProcessStep)  -[:CAN_READ]->(:Dataset)  -[:SUPERVISED_BY]->(:Role)

(:AgentAction {sid, name, kind, summary, outcome, at, confidence, review_status: "pending_review"})
    -[:TAKEN_BY]->(:Agent)  -[:FOR_STEP]->(:ProcessStep)  -[:ON]->(record)  -[:CITES]->(anything relied on)

(:WorkItem {sid, name, code, status: "open", opened_at})
    -[:INSTANCE_OF]->(:ProcessStep)  -[:ABOUT]->(record)  -[:ASSIGNED_TO]->(:Employee | :Agent)
```

Register the agent once, then record each action:

```python
from turingdb import TuringDB

db = TuringDB(host="localhost", port=6666)
db.set_graph("petrochem_ops")

# 1. the agent itself, the step it works on and the role that reviews it
db.new_change()
db.query('CREATE (:Agent {sid: "agent:complaint_tracer", code: "complaint_tracer", name: "Complaint tracer", '
         'purpose: "Traces a complaint back to the lots and process conditions behind it", autonomy: "propose"})')
db.query("COMMIT")  # a MATCH cannot see nodes created in the same change until this commit
db.query('MATCH (a:Agent {code: "complaint_tracer"}), (s:ProcessStep {code: "cc_trace"}) CREATE (a)-[:CAN_PERFORM]->(s)')
db.query('MATCH (a:Agent {code: "complaint_tracer"}), (s:ProcessStep {code: "cc_trace"})-[:PERFORMED_BY]->(r:Role) '
         'CREATE (a)-[:SUPERVISED_BY]->(r)')
db.query("CHANGE SUBMIT")
db.checkout("main")

# 2. one action, linked to the agent, the step, the record and the control it relied on
sid = "act:complaint_tracer-0001"
db.new_change()
db.query("""CREATE (:AgentAction {sid: $sid, name: $summary, kind: "trace", summary: $summary,
            outcome: "investigation drafted", at: "2026-12-12T10:00:00", confidence: 0.9,
            review_status: "pending_review"})""",
         {"sid": sid, "summary": "CP-2601 traces to two lots made during the C-425 vacuum loss"})
db.query("COMMIT")
db.query('MATCH (a:AgentAction {sid: $sid}), (g:Agent {code: "complaint_tracer"}) CREATE (a)-[:TAKEN_BY]->(g)', {"sid": sid})
db.query('MATCH (a:AgentAction {sid: $sid}), (s:ProcessStep {code: "cc_trace"}) CREATE (a)-[:FOR_STEP]->(s)', {"sid": sid})
db.query('MATCH (a:AgentAction {sid: $sid}), (c:Complaint {code: "CP-2601"}) CREATE (a)-[:ON]->(c)', {"sid": sid})
db.query('MATCH (a:AgentAction {sid: $sid}), (k:Control {code: "lot_release"}) CREATE (a)-[:CITES]->(k)', {"sid": sid})
db.query("CHANGE SUBMIT")
db.checkout("main")
```

An agent with `autonomy: "propose"` should leave `review_status: "pending_review"` and open a `WorkItem` assigned to an employee in its supervising role. A reviewer can then set `review_status` to `approved` or `rejected` in a change of its own.

A change is also a safe place to try things: run a what-if inside a change, query the result, and drop it by checking out main without submitting. That is a good way to measure an agent before letting it near main, for example by replaying a month of work items and comparing hours and SLA breaches.

## Example agent

[examples/graph_agent.py](../examples/graph_agent.py) is a Claude agent with three tools: `describe_schema`, `run_cypher` (read-only) and `record_agent_action` (the write-back above). On its first write it registers itself as an `Agent` node under the name you give it. It uses the Anthropic Python SDK's tool runner, so the loop runs on your machine next to the database.

```bash
export ANTHROPIC_API_KEY=...
uv run --group agent python examples/graph_agent.py --graph petrochem_ops --agent complaint_tracer --step cc_trace \
  "Complaint CP-2601: which lots are involved, what went wrong upstream, and who should act?"
```

Point it at any graph with `--graph`, name your agent with `--agent`, and optionally tie it to the process step it works on with `--step`. Ideas to take it further:

- pick the step with the most hours and breaches, and build an agent that clears its backlog
- give each agent its own tool set, limited to the datasets its step reads
- a supervisor agent that reviews `pending_review` actions against the controls they cite
- several agents that pass work through open `WorkItem` nodes rather than through prompts
- turn the questions in each graph's README into an eval: the stories in the data have known answers

## Query tips for TuringDB 3.1

- Bound every variable-length path: `-[:CONSUMED*1..4]->`, never a bare `*`.
- Use `count(DISTINCT x)` when paths can reach the same node twice.
- An unknown label, edge type or property returns 0 rows, not an error. If a query is empty, check the names with `CALL db.labels()`, `CALL db.edgeTypes()` and `CALL db.propertyTypes()`.
- Dates and timestamps are ISO strings; compare them as strings.
- Pass values as parameters (`$sid`) rather than formatting them into the query.
