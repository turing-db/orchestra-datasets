# Building agents on these graphs

Each graph is the operating data of one company. It holds the company's records (lots, claims, transfers, outages, voyages) and, around them, the enterprise layer of processes, steps, SOPs, controls, regulations and people described in [the enterprise layer](enterprise-layer.md).

All five companies are run by people. Every step is performed by a role, every work item is assigned to an employee, and each one records how long it took and whether it met its SLA. There are no agents in the data. Your agent is the first one, and the question is which work it should take on and how much better the operation runs once it does.

Use any model, framework or platform: Claude, OpenAI, open-source models, Modal or your own setup. The graph is a TuringDB server you query with Cypher from the Python or JavaScript SDK. Wrap two functions as tools, one that runs a read-only query and one that writes a result back, and any model with tool calling can work on it.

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

TuringDB writes go through a change, which works like a git branch. Open a change, write, then `CHANGE SUBMIT` to merge it into main. Every node needs a unique `sid`. Property types are fixed per property name across the graph, so keep to the types below (`confidence` is a float, dates are ISO strings).

These are suggested shapes. Nothing in the data uses them yet, so you are free to change them, but following them keeps your writes queryable next to the enterprise layer.

```
(:Agent {sid, code, name, purpose, autonomy: "propose" | "act"})
    -[:CAN_PERFORM]->(:ProcessStep)  -[:CAN_READ]->(:Dataset)  -[:SUPERVISED_BY]->(:Role)

(:AgentAction {sid, name, kind, summary, outcome, at, confidence, review_status: "pending_review"})
    -[:TAKEN_BY]->(:Agent)  -[:FOR_STEP]->(:ProcessStep)  -[:ON]->(record)  -[:CITES]->(anything relied on)

(:WorkItem {sid, name, code, status: "open", opened_at})
    -[:INSTANCE_OF]->(:ProcessStep)  -[:ABOUT]->(record)  -[:ASSIGNED_TO]->(:Employee | :Agent)
```

### Keep the history small

TuringDB keeps every commit, so the way an agent writes decides how fast the graph grows. One change submitted with no `COMMIT` inside it adds one commit, however many statements it holds. Each `COMMIT` inside a change adds another. An agent that opens a change per action, or commits after every statement, leaves thousands of tiny commits behind it.

- **One change per run.** Collect what the agent decides during a run, then write it all in one change and one `CHANGE SUBMIT` at the end.
- **Node and edges in one statement.** A node created in a change cannot be matched until a `COMMIT`. So create it together with its edges: `MATCH` the existing nodes it links to, then `CREATE` the new node and its edges in the same statement. That needs no `COMMIT` at all.
- **`COMMIT` only when a later statement must match something new.** Registering the agent is the usual case, and it happens once.
- **Record decisions, not reads.** Write an action when the agent concludes something a person should see, not for every query it runs.
- **Use an unsubmitted change for what-ifs.** Write the scenario, query it, then `checkout("main")` without submitting. Nothing is added to main.

```python
from turingdb import TuringDB

db = TuringDB(host="localhost", port=6666)
db.set_graph("petrochem_ops")

# once: register the agent, linked to its step and to the role that reviews it
db.new_change()
db.query('MATCH (s:ProcessStep {code: "cc_trace"})-[:PERFORMED_BY]->(r:Role) '
         'CREATE (g:Agent {sid: "agent:complaint_tracer", code: "complaint_tracer", name: "Complaint tracer", '
         'purpose: "Traces a complaint back to the lots and process conditions behind it", autonomy: "propose"})'
         '-[:CAN_PERFORM]->(s), (g)-[:SUPERVISED_BY]->(r)')
db.query("CHANGE SUBMIT")
db.checkout("main")

# every run: all of the run's actions in one change, each one a single MATCH ... CREATE
actions = [  # gathered while the agent worked
    {"sid": "act:complaint_tracer-0001", "record": "CP-2601", "control": "lot_release",
     "summary": "CP-2601 traces to two lots made during the C-425 vacuum loss", "outcome": "investigation drafted"},
]
db.new_change()
for a in actions:
    db.query("""MATCH (g:Agent {code: "complaint_tracer"}), (s:ProcessStep {code: "cc_trace"}),
                      (c:Complaint {code: $record}), (k:Control {code: $control})
                CREATE (x:AgentAction {sid: $sid, name: $summary, kind: "trace", summary: $summary, outcome: $outcome,
                        at: "2026-12-12T10:00:00", confidence: 0.9, review_status: "pending_review"})-[:TAKEN_BY]->(g),
                       (x)-[:FOR_STEP]->(s), (x)-[:ON]->(c), (x)-[:CITES]->(k)""", a)
db.query("CHANGE SUBMIT")  # one commit for the whole run
db.checkout("main")
```

If a `MATCH` finds nothing (a wrong code, for example), that statement creates nothing, so check that the nodes exist before writing. Run `CALL db.history()` to see how many commits your agent has added.

An agent with `autonomy: "propose"` should leave `review_status: "pending_review"` and open a `WorkItem` assigned to an employee in its supervising role, in the same change. A reviewer can then set `review_status` to `approved` or `rejected`, again batching a session of reviews into one change.

A change is also a safe place to measure an agent before letting it near main, for example by replaying a month of work items in an unsubmitted change and comparing hours and SLA breaches.

## Example agent

[examples/graph_agent.py](../examples/graph_agent.py) is one small example, written with Claude. Its tools are plain Python functions, so they carry over to any other model or framework. It has three: `describe_schema`, `run_cypher` (read-only) and `record_agent_action` (the write-back above). It queues the actions it records and writes them in one change when the run ends, so each run adds one commit. The first time it writes, it registers itself as an `Agent` node under the name you give it. It uses the Anthropic Python SDK's tool runner, so the loop runs on your machine next to the database.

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
