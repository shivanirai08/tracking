#!/usr/bin/env python3
"""Build the bundled graph from an Overpass JSON export.

Usage: python3 tools/build_rail_graph.py overpass.json [output.json]
The input must include railway=rail ways with geometry and railway=station/halt
nodes. Output is an OSM-derived, simplified graph in the app's v1 atlas format.
"""
import json
import math
import sys
from collections import defaultdict

EARTH_M = 6371008.8


def dist(a, b):
    p1, p2 = math.radians(a[0]), math.radians(b[0])
    dp, dl = p2 - p1, math.radians(b[1] - a[1])
    h = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * EARTH_M * math.asin(math.sqrt(h))


def project(p, a, b):
    scale = 111320 * math.cos(math.radians(p[0]))
    ax, ay = (a[1] - p[1]) * scale, (a[0] - p[0]) * 111320
    bx, by = (b[1] - p[1]) * scale, (b[0] - p[0]) * 111320
    den = (bx - ax) ** 2 + (by - ay) ** 2
    t = 0 if den == 0 else max(0, min(1, -(ax * (bx - ax) + ay * (by - ay)) / den))
    q = (a[0] + t * (b[0] - a[0]), a[1] + t * (b[1] - a[1]))
    return q, dist(p, q), t


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    doc = json.load(open(sys.argv[1], encoding='utf-8'))
    out = sys.argv[2] if len(sys.argv) > 2 else 'assets/geo/rail_graph_v1.json'
    elements = doc['elements']
    nodes = {e['id']: (e['lat'], e['lon']) for e in elements if e['type'] == 'node' and 'lat' in e}
    raw_ways = [e for e in elements if e['type'] == 'way' and e.get('tags', {}).get('railway') == 'rail']
    excluded = {'siding', 'yard', 'crossover', 'spur', 'industrial'}
    segments = []
    for way in raw_ways:
        tags = way.get('tags', {})
        if tags.get('service') in excluded or tags.get('usage') == 'industrial':
            continue
        refs = way.get('nodes', [])
        for a, b in zip(refs, refs[1:]):
            if a in nodes and b in nodes and a != b:
                segments.append((a, b))

    st = []
    for e in elements:
        if e['type'] != 'node' or e.get('tags', {}).get('railway') not in ('station', 'halt'):
            continue
        tags = e.get('tags', {})
        if tags.get('subway') == 'yes' or tags.get('station') == 'subway' or tags.get('network') == 'Delhi Metro':
            continue
        if not (tags.get('train') == 'yes' or tags.get('network') in ('IR', 'Indian Railways') or 'Indian Railways' in tags.get('operator', '')):
            continue
        code = tags.get('ref') or tags.get('railway:ref')
        if not code:
            continue
        st.append((e, code))

    # Split each OSM track segment where an eligible station lies nearby.
    inserts = defaultdict(list)
    station_connectors = []
    for e, code in st:
        p = nodes[e['id']]
        best = None
        for i, (a, b) in enumerate(segments):
            q, d, t = project(p, nodes[a], nodes[b])
            if best is None or d < best[0]:
                best = (d, i, q, t)
        if best is None or best[0] > 400:
            continue
        d, i, q, t = best
        a, b = segments[i]
        # Insert the real station object into the track chain. Its published OSM
        # coordinate is retained; the short join to the rail segment is derived.
        sid = int(e['id'])
        inserts[i].append((t, sid, p))
        station_connectors.append((e, code, sid, q))

    # Raw graph nodes use real OSM IDs; negative IDs are snap points at stations.
    coords = dict(nodes)
    edges = []
    for i, (a, b) in enumerate(segments):
        chain = [(0.0, a, nodes[a]), *inserts.get(i, []), (1.0, b, nodes[b])]
        chain.sort(key=lambda x: x[0])
        for (_, x, px), (_, y, py) in zip(chain, chain[1:]):
            if x != y:
                coords[x], coords[y] = px, py
                edges.append((x, y, [px, py]))
    station_meta = {}
    for e, code, sid, q in station_connectors:
        p = nodes[e['id']]
        coords[e['id']] = p
        station_meta[e['id']] = (code, e.get('tags', {}).get('name', ''), e.get('tags', {}).get('name:hi', ''))

    adj = defaultdict(list)
    for i, (a, b, _) in enumerate(edges):
        adj[a].append(i); adj[b].append(i)
    vertices = {n for n, es in adj.items() if len(es) != 2 or n in station_meta}
    consumed, out_edges = set(), []
    for start in sorted(vertices):
        for ei in adj[start]:
            if ei in consumed:
                continue
            consumed.add(ei)
            a, b, pts = edges[ei]
            nxt = b if a == start else a
            line = pts if a == start else list(reversed(pts))
            prev, cur = ei, nxt
            while cur not in vertices:
                following = [j for j in adj[cur] if j != prev]
                if not following:
                    break
                j = following[0]; consumed.add(j)
                x, y, p = edges[j]
                forward = x == cur
                line.extend(p[1:] if forward else list(reversed(p))[1:])
                prev, cur = j, y if forward else x
            out_edges.append({'a': start, 'b': cur, 'p': [[round(x, 6), round(y, 6)] for x, y in line]})

    out_nodes = []
    for n in sorted(vertices):
        if n in station_meta:
            code, en, hi = station_meta[n]
            out_nodes.append({'id': n, 'code': code, 'en': ' '.join(en.replace('_', ' ').split()), 'hi': hi,
                              'lat': round(coords[n][0], 6), 'lng': round(coords[n][1], 6), 'st': 1})
        else:
            out_nodes.append({'id': n, 'code': '', 'en': '', 'hi': '', 'lat': round(coords[n][0], 6),
                              'lng': round(coords[n][1], 6), 'st': 0})
    source_date = doc.get('osm3s', {}).get('timestamp_osm_base', '')
    result = {'version': 1, 'source': 'OpenStreetMap', 'source_date': source_date,
              'nodes': out_nodes, 'edges': out_edges}
    with open(out, 'w', encoding='utf-8') as f:
        json.dump(result, f, ensure_ascii=False, separators=(',', ':'))
    print(f"wrote {out}: vertices={len(out_nodes)}, stations={sum(n['st'] for n in out_nodes)}, edges={len(out_edges)}; consumed {len(consumed)}/{len(edges)} raw edges")


if __name__ == '__main__':
    main()
