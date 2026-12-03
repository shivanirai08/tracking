#!/usr/bin/env python3
"""Usage: python3 -I tools/build_rail_graph.py <nodes.json> <edges.json> [assets/geo/rail_graph_v1.json]"""
import json
import sys
from collections import defaultdict


def clean_name(name):
    return " ".join((name or "").replace("_", " ").split())


def load_json(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    nodes = load_json(sys.argv[1])
    edges = load_json(sys.argv[2])
    out = sys.argv[3] if len(sys.argv) > 3 else "assets/geo/rail_graph_v1.json"

    by_code = {n["code"]: n for n in nodes}

    def coord(code):
        n = by_code[code]
        return [round(float(n["latitude"]), 6), round(float(n["longitude"]), 6)]

    def is_station(n):
        return bool((n.get("nameBn") or "").strip())

    adj = defaultdict(list)
    for i, e in enumerate(edges):
        a, b = e["startCode"], e["endCode"]
        if a not in by_code or b not in by_code or a == b:
            continue
        adj[a].append((i, b))
        adj[b].append((i, a))

    deg = {c: len(v) for c, v in adj.items()}

    # Vertices: stations, junctions and termini. Other degree-2 nodes are waypoints.
    def is_vertex(code):
        n = by_code[code]
        return is_station(n) or deg.get(code, 0) != 2

    vertices = {c for c in by_code if c in deg and is_vertex(c)}

    used = set()
    out_edges = []
    for v in sorted(vertices, key=lambda c: by_code[c]["id"]):  # stable output across runs
        for eid, nxt in adj[v]:
            if eid in used:
                continue
            used.add(eid)
            pts = [coord(v), coord(nxt)]
            cur, prev_eid = nxt, eid
            while cur not in vertices:
                cont = [(e2, o) for (e2, o) in adj[cur] if e2 not in used]
                if not cont:
                    break
                prev_eid, cur = cont[0]
                used.add(prev_eid)
                pts.append(coord(cur))
            out_edges.append({"a": by_code[v]["id"], "b": by_code[cur]["id"], "p": pts})

    out_nodes = []
    for c in sorted(vertices, key=lambda c: by_code[c]["id"]):
        n = by_code[c]
        out_nodes.append({
            "id": n["id"],
            "code": n["code"],
            "en": clean_name(n.get("name")),
            "bn": (n.get("nameBn") or "").strip(),
            "lat": round(float(n["latitude"]), 6),
            "lng": round(float(n["longitude"]), 6),
            "st": 1 if is_station(n) else 0,
        })

    doc = {"version": 1, "source": "OpenStreetMap",
           "nodes": out_nodes, "edges": out_edges}
    with open(out, "w") as f:
        json.dump(doc, f, ensure_ascii=False, separators=(",", ":"))

    stations = sum(1 for n in out_nodes if n["st"])
    print(f"wrote {out}")
    print(f"  vertices={len(out_nodes)} (stations={stations}, junction/termini={len(out_nodes)-stations})")
    print(f"  edges={len(out_edges)} (from {len(edges)} raw)")
    print(f"  raw edges consumed={len(used)}/{len(edges)}")


if __name__ == "__main__":
    main()
