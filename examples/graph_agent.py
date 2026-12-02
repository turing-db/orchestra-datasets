"""A small Claude agent that works on one of the graphs in this repo.

It has three tools:
  describe_schema      labels, edge types and the documented schema of the graph
  run_cypher           read-only Cypher against the graph (writes are refused)
  record_agent_action  writes one AgentAction node back, linked to the agent, the step,
                       the record and anything it cites, in its own change

The graphs ship with no agents in them. On its first write this agent registers itself as an
Agent node (code from --agent), linked to the process step given with --step (CAN_PERFORM)
and to the role that performs that step today (SUPERVISED_BY).

    uv run --group agent python examples/graph_agent.py --graph petrochem_ops \
        --agent complaint_tracer --step cc_trace \
        "Complaint CP-2601: which lots are involved, what went wrong upstream, and who should act?"

The TuringDB server must be running (./start.sh) and ANTHROPIC_API_KEY set (or `ant auth login`).
"""
from __future__ import annotations

import argparse
import re
import time
from pathlib import Path

import anthropic
from anthropic import beta_tool
from turingdb import TuringDB

ROOT = Path(__file__).resolve().parent.parent
MAX_ROWS = 200
WRITE_WORDS = re.compile(r"\b(CREATE|MERGE|SET|DELETE|DETACH|REMOVE|LOAD|COMMIT|CHANGE|DROP)\b", re.I)

db: TuringDB
GRAPH = ""
AGENT_CODE = ""
AGENT_STEP = ""
AGENT_PURPOSE = ""


def table(df) -> str:
    """Render a query result as a compact pipe table, capped at MAX_ROWS."""
    if df is None or len(df) == 0:
        return "(0 rows)"
    head = df.head(MAX_ROWS)
    lines = [" | ".join(map(str, head.columns))]
    lines += [" | ".join("" if v is None else str(v) for v in row) for row in head.itertuples(index=False)]
    more = f"\n... {len(df) - MAX_ROWS} more rows, add LIMIT or aggregate" if len(df) > MAX_ROWS else ""
    return "\n".join(lines) + more + f"\n({len(df)} rows)"


@beta_tool
def describe_schema() -> str:
    """Describe the graph: node labels, edge types and the documented schema with property names,
    example values and which labels each edge type connects. Call this before writing queries."""
    labels = db.query("CALL db.labels() YIELD label RETURN label")["label"].tolist()
    edges = db.query("CALL db.edgeTypes() YIELD edgeType RETURN edgeType")["edgeType"].tolist()
    out = [f"Graph {GRAPH}: {len(labels)} labels, {len(edges)} edge types."]
    doc = ROOT / "datasets" / GRAPH / "README.md"
    if doc.exists():
        out.append(doc.read_text())  # schema sketch, conventions and full node and edge tables
    else:
        out += ["Labels: " + ", ".join(sorted(labels)), "Edge types: " + ", ".join(sorted(edges))]
    out.append((ROOT / "docs" / "enterprise-layer.md").read_text())
    return "\n\n".join(out)


@beta_tool
def run_cypher(query: str) -> str:
    """Run one read-only Cypher query and return the rows (at most 200 are shown).

    TuringDB rules: bound every variable-length path (for example -[:CONSUMED*1..4]->),
    use count(DISTINCT x), compare dates as ISO strings. An unknown label or property
    returns 0 rows rather than an error, so check names against describe_schema.

    Args:
        query: A single MATCH ... RETURN query. Writes are refused here; use record_agent_action.
    """
    if WRITE_WORDS.search(query):
        return "Refused: run_cypher is read-only. Use record_agent_action to write."
    try:
        df = db.query(query)
    except Exception as e:  # engine errors go back to the model so it can fix the query
        return f"Query error: {e}"
    return table(df)


def ensure_agent() -> None:
    """Create this agent's Agent node the first time it writes, in its own change."""
    found = db.query("MATCH (a:Agent {code: $c}) RETURN count(a) AS n", {"c": AGENT_CODE})
    if len(found) and int(found["n"].iloc[0]) > 0:
        return
    db.new_change()
    try:
        db.query("CREATE (:Agent {sid: $sid, code: $code, name: $name, purpose: $purpose, autonomy: $autonomy})",
                 {"sid": f"agent:{AGENT_CODE}", "code": AGENT_CODE, "name": AGENT_CODE.replace("_", " ").capitalize(),
                  "purpose": AGENT_PURPOSE, "autonomy": "propose"})
        db.query("COMMIT")
        if AGENT_STEP:
            db.query("MATCH (a:Agent {code: $c}), (s:ProcessStep {code: $s}) CREATE (a)-[:CAN_PERFORM]->(s)",
                     {"c": AGENT_CODE, "s": AGENT_STEP})
            db.query("MATCH (a:Agent {code: $c}), (:ProcessStep {code: $s})-[:PERFORMED_BY]->(r:Role) "
                     "CREATE (a)-[:SUPERVISED_BY]->(r)", {"c": AGENT_CODE, "s": AGENT_STEP})
        db.query("CHANGE SUBMIT")
    finally:
        db.checkout("main")


@beta_tool
def record_agent_action(record_sid: str, step_code: str, kind: str, summary: str, outcome: str,
                        cites: list[str], confidence: float) -> str:
    """Write what you did back to the graph as an AgentAction for a person to review.

    Args:
        record_sid: sid of the record the action is about, as returned by RETURN n.sid (for example "complaint:1").
        step_code: code of the ProcessStep this action belongs to, for example "cc_trace".
        kind: one word, for example trace, check, propose, flag, draft.
        summary: one or two sentences on what you found or did.
        outcome: what should happen next, for example "investigation drafted".
        cites: sids of nodes the action relies on (controls, requirements, SOPs, lots, results).
        confidence: 0 to 1.
    """
    ensure_agent()
    sid = f"act:{AGENT_CODE}-{int(time.time() * 1000)}"
    props = {"sid": sid, "name": summary[:80], "kind": kind, "summary": summary, "outcome": outcome,
             "at": time.strftime("%Y-%m-%dT%H:%M:%S"), "confidence": float(confidence),
             "review_status": "pending_review"}
    links = [("TAKEN_BY", "Agent", "code", AGENT_CODE), ("FOR_STEP", "ProcessStep", "code", step_code),
             ("ON", None, "sid", record_sid)] + [("CITES", None, "sid", c) for c in cites]
    db.new_change()
    try:
        db.query("CREATE (:AgentAction {sid: $sid, name: $name, kind: $kind, summary: $summary, "
                 "outcome: $outcome, at: $at, confidence: $confidence, review_status: $review_status})", props)
        db.query("COMMIT")  # the new node is only visible to MATCH after a commit
        missing = []
        for edge, label, key, value in links:
            target = f"(t:{label} {{{key}: $v}})" if label else f"(t {{{key}: $v}})"
            found = db.query(f"MATCH (a:AgentAction {{sid: $sid}}), {target} CREATE (a)-[:{edge}]->(t) RETURN count(t) AS n",
                             {"sid": sid, "v": value})
            if len(found) == 0 or int(found["n"].iloc[0]) == 0:
                missing.append(f"{edge} -> {value}")
        db.query("CHANGE SUBMIT")
    finally:
        db.checkout("main")
    note = f" Not found, so not linked: {', '.join(missing)}." if missing else ""
    return f"Recorded {sid} (pending_review).{note}"


SYSTEM = """You are the {agent} agent working on the {graph} graph in TuringDB, the operating data of a company.
The company is run by people: every process step is performed by a role and every WorkItem is assigned to an
employee, with the hours it took and whether it met its SLA. You are new here, helping that operation run better.

Work from the graph, not from memory. Start with describe_schema, then answer with run_cypher queries,
following relationships as many hops as the question needs (lots to raw materials to suppliers, records to
process steps to controls to regulations to the people accountable). Name the nodes you relied on by sid or code.

When you have concluded something a person should act on, call record_agent_action once with the record,
the process step, and the controls, requirements or records you relied on. Then give a short answer:
what you found, the path through the graph that shows it, and what you recorded."""


def main() -> None:
    global db, GRAPH, AGENT_CODE
    ap = argparse.ArgumentParser()
    ap.add_argument("question")
    ap.add_argument("--graph", default="petrochem_ops")
    ap.add_argument("--agent", default="complaint_tracer", help="your agent's code; registered in the graph on its first write")
    ap.add_argument("--step", default="", help="code of the ProcessStep this agent works on (optional)")
    ap.add_argument("--purpose", default="", help="one line on what the agent does (optional)")
    ap.add_argument("--host", default="localhost")
    ap.add_argument("--port", type=int, default=6666)
    ap.add_argument("--model", default="claude-opus-5-5")
    a = ap.parse_args()

    if not re.fullmatch(r"[a-z][a-z0-9_]*", a.agent):
        ap.error("--agent must be lowercase letters, digits and underscores")
    GRAPH, AGENT_CODE, AGENT_STEP, AGENT_PURPOSE = a.graph, a.agent, a.step, a.purpose or a.question[:200]
    db = TuringDB(host=a.host, port=a.port)
    db.set_graph(GRAPH)

    client = anthropic.Anthropic()
    runner = client.beta.messages.tool_runner(
        model=a.model,
        max_tokens=16000,
        output_config={"effort": "high"},
        # if the model declines a request, the API retries it on a fallback model in the same call
        betas=["server-side-fallback-2026-07-01"],
        fallbacks="default",
        system=SYSTEM.format(agent=AGENT_CODE, graph=GRAPH),
        tools=[describe_schema, run_cypher, record_agent_action],
        messages=[{"role": "user", "content": a.question}],
    )
    for message in runner:
        for block in message.content:
            if block.type == "tool_use":
                arg = block.input.get("query") or block.input.get("summary") or ""
                print(f"\n> {block.name} {arg}".rstrip())
            elif block.type == "text" and message.stop_reason != "tool_use":
                print("\n" + block.text)
        if message.stop_reason == "refusal":
            print("\n(the model declined this request)")


if __name__ == "__main__":
    main()
