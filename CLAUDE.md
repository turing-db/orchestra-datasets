# Orchestra datasets: notes for Claude

This repo gives hackathon teams five TuringDB graphs, each the operating data of one fictional company plus a
shared enterprise layer (processes, controls, regulations, people, work items). Every company is run by
people and the data holds no agents. Teams find work worth automating, then build agents that read these
graphs and write their work back.

## Start here

1. `./start.sh` starts TuringDB 3.1 on :6666 (visualizer :8080) and loads every graph in `datasets/`. It is
   safe to run again. Without a TuringDB wheel (macOS 14, an Intel Mac, Windows) use `docker compose up -d`.
2. Use the `turingdb` skill in `.claude/skills/turingdb/` for every query. It holds the tested 3.1 rules.
3. Read `datasets/<graph>/README.md` for the schema before writing a query, and `docs/enterprise-layer.md`
   for the shared layer.

## The graphs

| Graph | Company | Docs and queries |
|---|---|---|
| `petrochem_ops` | Norvane Chemicals: plants, suppliers, lots, maintenance, sales, compliance | `datasets/petrochem_ops/` |
| `insurance_claims` | Harbourline Mutual: auto claims, fraud rings, payments, investigations, regulators | `datasets/insurance_claims/` |
| `retail_banking` | Calder Bank: 100k accounts, 900k transfers, AML, KYC, sanctions, scams | `datasets/retail_banking/` |
| `energy_grid` | Severn Vale Power Networks: network, outages, assets, owners, connections | `datasets/energy_grid/` |
| `global_shipping` | Meridian Line: vessels, voyages, containers, documents, customs, disruptions | `datasets/global_shipping/` |

Run a graph's examples with `python scripts/queries.py <graph> [numbers]` (prefix `uv run` if uv is installed).
`python scripts/queries.py --check` runs every example query.

## Building agents

`docs/building-agents.md` shows how to find work worth automating (query "Where the hours go" in each graph),
the agent loop and the suggested write-back shapes. `examples/graph_agent.py` is a working Claude agent that
registers itself as an `Agent` node on its first write
(`uv run --group agent python examples/graph_agent.py --graph <graph> --agent <name> [--step <step code>] "question"`).

## Rules

- Never stop or delete another TuringDB server, and never delete `.turing/` unless the user asks.
- Do not edit `datasets/*/*.jsonl.gz`. To add data, write it through a change (see the skill, section 5).
- Batch writes: one change per agent run, each new node created with its edges in one `MATCH ... CREATE`,
  and no `COMMIT` unless a later statement must match a node made earlier in the change. Every commit is kept,
  so per-action changes or commits grow the graph for nothing.
- Bound every variable-length path. Use `count(DISTINCT ...)` when counting entities reached by paths.
- When a result is empty, check label, property and edge names and the arrow direction first: unknown names
  return 0 rows, not an error.
- The data is fictional. Do not present it as real companies or people.
