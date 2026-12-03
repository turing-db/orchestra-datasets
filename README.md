![Operational datasets for your agents](assets/banner.jpg)

# Orchestra datasets

Five fictional companies, each stored as a [TuringDB](https://turingdb.ai) graph of how it operates. Each graph maps the company's processes step by step and links every step to the role that performs it, the systems and data it uses, the procedure it follows and the rules it must meet. Each piece of work is tied to the record it was about, such as a claim, a shipment or an outage, and to the person who did it, with how long it took and whether it was late. Your job is to find where an agent would help, and build it.

## The datasets

| Dataset | Company | What's in it | Nodes | Edges |
|---|---|---|---:|---:|
| [petrochem_ops](datasets/petrochem_ops/) | Norvane Chemicals | Plants, suppliers, production lots, maintenance, orders and complaints | 110k | 451k |
| [insurance_claims](datasets/insurance_claims/) | Harbourline Mutual | Auto claims, fraud rings, payments, investigations and regulators | 109k | 404k |
| [retail_banking](datasets/retail_banking/) | Calder Bank | 100k accounts, 900k transfers, anti-money-laundering, KYC, sanctions and scams | 290k | 1.8M |
| [energy_grid](datasets/energy_grid/) | Severn Vale Power Networks | Grid assets, outages, vulnerable customers, owners and new connections | 100k | 284k |
| [global_shipping](datasets/global_shipping/) | Meridian Line | Vessels, voyages, containers, customs, sanctions and disruptions | 112k | 460k |

Every graph also has the same company layer: departments, people, processes, procedures, systems, rules and audits ([docs/enterprise-layer.md](docs/enterprise-layer.md)). Each dataset folder has a README with the full schema and the questions it can answer, plus 20 example queries.

The data also hides a few scenarios with known answers, such as a contaminated supplier lot or a fraud ring paid while under investigation. Use them to check that your agent finds the right answer.

These datasets are a starting point, not a requirement. If you want to build around a specific use case, turn an open-source dataset into a graph, or generate synthetic data that fits it.

## Quickstart

Works on macOS 15+ with Apple silicon, and on Linux.

```bash
pip install turingdb
git clone https://github.com/turing-db/orchestra-datasets && cd orchestra-datasets
./start.sh
```

This starts TuringDB and loads all five graphs. Then:

- **Explore:** open http://localhost:8080
- **Run the example queries:** `python scripts/queries.py petrochem_ops`
- **Query from Python:**

  ```python
  from turingdb import TuringDB
  c = TuringDB(host="localhost", port=6666)
  c.set_graph("insurance_claims")
  c.query("MATCH (c:Claim)-[:PART_OF_RING]->(r:FraudRing) RETURN r.fraud_ring_id, count(c) AS claims")
  ```

- **Stop:** `./stop.sh`

If you use uv, prefix the Python commands with `uv run`. On older macOS, an Intel Mac or Windows, run `docker compose up -d` instead.

## Building an agent

1. **Pick the work.** Run the example query "Where the hours go" in any graph to see which steps take the most staff time, run late or have work waiting.
2. **Build the agent.** Each step links to its procedure, its data, its rules and the people doing it today.
3. **Save what it does.** Write each run's actions back into the graph in one change, so the history stays small.

[docs/building-agents.md](docs/building-agents.md) walks through it, and [examples/graph_agent.py](examples/graph_agent.py) is a working Claude agent to start from. With Claude Code, open the folder and ask in plain English: it uses the TuringDB skill in [.claude/skills/turingdb/](.claude/skills/turingdb/SKILL.md).

## Links

- TuringDB docs: https://docs.turingdb.ai
- TuringDB: https://github.com/turing-db/turingdb
- TuringDB skills for Claude Code and other agents: https://github.com/turing-db/turingdb-skills

All companies, people, accounts and transactions are fictional. Places, ports, products, substances and regulations are real.

## The visualizer

TuringDB ships with a graph visualizer built in, and `./start.sh` serves it at http://localhost:8080. The [visualizer](https://github.com/turing-db/turingdb-visualizer) is open source, so you can change it to fit your use case: add a map overlay, highlight paths, add a chat interface to talk to the graph, and much more.

<p align="center">
  <img src="https://raw.githubusercontent.com/turing-db/turingdb/main/img/visualizer2.gif" width="820" alt="The TuringDB visualizer exploring a power grid graph">
</p>

Three examples of what people have built on it:

**A digital twin of a plant building.** The graph holds every floor, room and piece of equipment, and the power, cooling water and fire water lines that connect them. The 3D view is drawn from those records. An agent can use it to answer what stops if a pump or a panel fails, what has to be isolated before maintenance, and which drawings and parts belong to the equipment it is looking at.

<p align="center">
  <img src="assets/visualizer-plant-3d.gif" width="820" alt="A 3D view of a plant built from the graph, tracing the supplies into a selected piece of equipment">
</p>

**A web of interconnected dependencies.** This graph links submarine cables to the companies that own them, the company that built them, the repair ships, the ship managers and the maintenance agreements that cover each cable. When a cable is cut, an agent can follow those links to find who is affected, which ship can repair it and under which agreement. The bar at the bottom reads the graph as it was at earlier commits, so the agent can compare each past incident.

<p align="center">
  <img src="assets/visualizer-cable-lanes.png" width="820" alt="A lanes view of submarine cables: owners, cables, the builder, its ships and their managers, with a time travel bar of commits">
</p>

**One graph across every part of the operation.** Chemistry, recipes, manufacturing, sales, supply and the plant sit in one graph of a chemical company, so the links between them are there to follow. Asked for a path from a customer to a compound, the assistant walks from the customer's order to the lot that filled it, to the recipe and the plant that made it, to the compound itself, and highlights that path. Agents reason the same way: they find connections between parts of the business that usually sit in separate systems.

<p align="center">
  <img src="assets/visualizer-chat.gif" width="820" alt="A chat assistant next to the graph: asked for a path from a customer to a compound, it answers and highlights the path">
</p>
