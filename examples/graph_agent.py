"""A small Claude agent that works on one of the graphs in this repo.

It has three tools:
  describe_schema      labels, edge types and the documented schema of the graph
  run_cypher           read-only Cypher against the graph (writes are refused)
  record_agent_action  queues an AgentAction, linked to the agent, the step, the record and
                       anything it cites; all queued actions are written in one change at the end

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


PENDING: list[dict] = []  # actions queued during the run, written together at the end


def exists(label: str | None, key: str, value: str) -> bool:
    target = f"(t:{label} {{{key}: $v}})" if label else f"(t {{{key}: $v}})"
    found = db.query(f"MATCH {target} RETURN count(t) AS n", {"v": value})
    return len(found) > 0 and int(found["n"].iloc[0]) > 0


@beta_tool
def record_agent_action(record_sid: str, step_code: str, kind: str, summary: str, outcome: str,
                        cites: list[str], confidence: float) -> str:
    """Record what you did, for a person to review. Actions are queued and written to the graph together,
    in one change, when the run ends.

    Args:
        record_sid: sid of the record the action is about, as returned by RETURN n.sid (for example "complaint:1").
        step_code: code of the ProcessStep this action belongs to, for example "cc_trace".
        kind: one word, for example trace, check, propose, flag, draft.
        summary: one or two sentences on what you found or did.
        outcome: what should happen next, for example "investigation drafted".
        cites: sids of nodes the action relies on (controls, requirements, SOPs, lots, results).
        confidence: 0 to 1.
    """
    if not exists(None, "sid", record_sid):
        return f"Not queued: no node has sid {record_sid!r}. Look it up with run_cypher first."
    if not exists("ProcessStep", "code", step_code):
        return f"Not queued: no ProcessStep has code {step_code!r}."
    kept = [c for c in dict.fromkeys(cites) if exists(None, "sid", c)]
    dropped = [c for c in cites if c not in kept]
    sid = f"act:{AGENT_CODE}-{int(time.time() * 1000)}-{len(PENDING)}"
    PENDING.append({"sid": sid, "step": step_code, "record": record_sid, "cites": kept,
                    "props": {"sid": sid, "name": summary[:80], "kind": kind, "summary": summary, "outcome": outcome,
                              "at": time.strftime("%Y-%m-%dT%H:%M:%S"), "confidence": float(confidence),
                              "review_status": "pending_review"}})
    note = f" Not found, so not cited: {', '.join(dropped)}." if dropped else ""
    return f"Queued {sid}; it is written with the rest of this run's actions when the run ends.{note}"


def write_pending() -> None:
    """Write every queued action in one change and one CHANGE SUBMIT, so a run adds one commit to the graph.

    Each action is a single MATCH ... CREATE that makes the node and all its edges at once. A node created
    earlier in the same change is not visible to MATCH until a COMMIT, so creating node and edges together
    avoids a COMMIT per action. The only extra commit is the first time the agent registers itself.
    """
    if not PENDING:
        return
    db.checkout("main")
    new_agent = not exists("Agent", "code", AGENT_CODE)
    db.new_change()
    try:
        if new_agent:
            agent = {"sid": f"agent:{AGENT_CODE}", "code": AGENT_CODE, "name": AGENT_CODE.replace("_", " ").capitalize(),
                     "purpose": AGENT_PURPOSE, "autonomy": "propose", "step": AGENT_STEP}
            props = "{sid: $sid, code: $code, name: $name, purpose: $purpose, autonomy: $autonomy}"
            if AGENT_STEP and exists("ProcessStep", "code", AGENT_STEP):
                db.query(f"MATCH (s:ProcessStep {{code: $step}})-[:PERFORMED_BY]->(r:Role) "
                         f"CREATE (g:Agent {props})-[:CAN_PERFORM]->(s), (g)-[:SUPERVISED_BY]->(r)", agent)
            else:
                db.query(f"CREATE (:Agent {props})", agent)
            db.query("COMMIT")  # the actions below MATCH the agent, so it has to be committed first
        for act in PENDING:
            params = {**act["props"], "agent": AGENT_CODE, "step": act["step"], "record": act["record"]}
            match = ["(g:Agent {code: $agent})", "(s:ProcessStep {code: $step})", "(r {sid: $record})"]
            create = ["(a:AgentAction {sid: $sid, name: $name, kind: $kind, summary: $summary, outcome: $outcome, "
                      "at: $at, confidence: $confidence, review_status: $review_status})-[:TAKEN_BY]->(g)",
                      "(a)-[:FOR_STEP]->(s)", "(a)-[:ON]->(r)"]
            for i, c in enumerate(act["cites"]):
                params[f"c{i}"] = c
                match.append(f"(c{i} {{sid: $c{i}}})")
                create.append(f"(a)-[:CITES]->(c{i})")
            db.query(f"MATCH {', '.join(match)} CREATE {', '.join(create)}", params)
        db.query("CHANGE SUBMIT")
        print(f"\nWrote {len(PENDING)} action(s) to {GRAPH} in one change.")
    finally:
        db.checkout("main")
    PENDING.clear()


SYSTEM = """You are the {agent} agent working on the {graph} graph in TuringDB, the operating data of a company.
The company is run by people: every process step is performed by a role and every WorkItem is assigned to an
employee, with the hours it took and whether it met its SLA. You are new here, helping that operation run better.

Work from the graph, not from memory. Start with describe_schema, then answer with run_cypher queries,
following relationships as many hops as the question needs (lots to raw materials to suppliers, records to
process steps to controls to regulations to the people accountable). Name the nodes you relied on by sid or code.

When you have concluded something a person should act on, call record_agent_action with the record,
the process step, and the controls, requirements or records you relied on. Record conclusions, not every
query: one action per decision. Then give a short answer: what you found, the path through the graph that
shows it, and what you recorded."""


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
    try:
        for message in runner:
            for block in message.content:
                if block.type == "tool_use":
                    arg = block.input.get("query") or block.input.get("summary") or ""
                    print(f"\n> {block.name} {arg}".rstrip())
                elif block.type == "text" and message.stop_reason != "tool_use":
                    print("\n" + block.text)
            if message.stop_reason == "refusal":
                print("\n(the model declined this request)")
    finally:
        write_pending()  # one change, one commit, for everything this run recorded


if __name__ == "__main__":
    main()
