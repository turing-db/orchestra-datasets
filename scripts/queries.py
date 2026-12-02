"""Run the example queries that come with each dataset.

    python scripts/queries.py petrochem_ops          # every query for one graph, with the first rows
    python scripts/queries.py petrochem_ops 5 7      # only queries 5 and 7
    python scripts/queries.py --check                # every query of every graph: does each return rows?
    PORT=6700 python scripts/queries.py energy_grid

Queries live in datasets/<graph>/queries.cypher as blocks of `// N. title` comments followed by
one query ending with `;`.
"""
from __future__ import annotations

import os
import re
import sys
from pathlib import Path

import pandas as pd
from turingdb import TuringDB, TuringDBException

DATASETS = Path(__file__).resolve().parent.parent / "datasets"


def parse(path: Path) -> list[tuple[int, str, str]]:
    """-> [(number, title, cypher)]"""
    out = []
    for block in re.split(r";\s*\n", path.read_text()):
        lines = [l for l in block.strip().splitlines() if l.strip()]
        notes = [l.strip()[2:].strip() for l in lines if l.lstrip().startswith("//")]
        cypher = "\n".join(l for l in lines if not l.lstrip().startswith("//")).strip().rstrip(";")
        if not cypher:
            continue
        m = re.match(r"(\d+)\.\s*(.*)", notes[0] if notes else "")
        num, title = (int(m.group(1)), m.group(2)) if m else (len(out) + 1, notes[0] if notes else "")
        out.append((num, " ".join([title] + notes[1:]), cypher))
    return out


def use(c: TuringDB, graph: str) -> None:
    try:
        c.load_graph(graph)
    except TuringDBException:
        pass  # already in memory
    c.set_graph(graph)


def main() -> None:
    graphs = sorted(p.name for p in DATASETS.iterdir() if (p / "queries.cypher").exists())
    args = sys.argv[1:]
    if not args:
        sys.exit(__doc__ + f"\ngraphs: {', '.join(graphs)}")
    c = TuringDB(host="localhost", port=int(os.environ.get("PORT", 6666)))

    if args[0] == "--check":
        bad = 0
        for g in graphs:
            use(c, g)
            print(f"\n{g}")
            for num, title, q in parse(DATASETS / g / "queries.cypher"):
                try:
                    n, err = len(c.query(q)), ""
                except Exception as e:  # report and keep going
                    n, err = 0, str(e).splitlines()[0][:80]
                bad += n == 0 or bool(err)
                print(f"  {'ok  ' if n and not err else 'FAIL'} {num:>2}. {n:>5} rows  {title[:80]}{'  ' + err if err else ''}")
        print(f"\n{'every query returned rows' if not bad else f'{bad} queries failed or returned nothing'}")
        sys.exit(1 if bad else 0)

    graph, only = args[0], {int(x) for x in args[1:]}
    if graph not in graphs:
        sys.exit(f"unknown graph {graph!r}; choose from {', '.join(graphs)}")
    use(c, graph)
    pd.set_option("display.width", 160)
    pd.set_option("display.max_colwidth", 60)
    for num, title, q in parse(DATASETS / graph / "queries.cypher"):
        if only and num not in only:
            continue
        df = c.query(q)
        print(f"\n{num}. {title}\n   {len(df)} rows")
        print(df.head(10).to_string(index=False))
        if len(df) > 10:
            print(f"   ... {len(df) - 10} more rows")


if __name__ == "__main__":
    main()
