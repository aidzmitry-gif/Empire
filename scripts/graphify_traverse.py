"""Bounded, read-only traversal of an existing Graphify graph.json."""

from __future__ import annotations

import argparse
import json
import re
import sys
from collections import defaultdict, deque
from pathlib import Path


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--graph-root", required=True)
    parser.add_argument("--terms", nargs="+", required=True)
    parser.add_argument("--budget", type=int, default=1500)
    parser.add_argument("--mode", choices=("bfs", "dfs"), default="bfs")
    args = parser.parse_args()

    graph_path = Path(args.graph_root).resolve() / "graphify-out" / "graph.json"
    if not graph_path.is_file():
        print(f"Existing graph not found: {graph_path}", file=sys.stderr)
        return 2

    data = json.loads(graph_path.read_text(encoding="utf-8"))
    raw_nodes = data.get("nodes", [])
    raw_edges = data.get("links", data.get("edges", []))
    nodes = {str(node.get("id")): node for node in raw_nodes if node.get("id") is not None}

    vocab: set[str] = set()
    for node in nodes.values():
        label = str(node.get("label", ""))
        vocab.update(token.lower() for token in re.findall(r"[^\W\d_]+", label, re.UNICODE) if 3 <= len(token) <= 30)

    requested = list(dict.fromkeys(term.casefold() for term in args.terms))
    invalid = [term for term in requested if term not in vocab]
    if invalid:
        print(f"Terms absent from graph vocabulary: {invalid}", file=sys.stderr)
        return 3

    print(f"Query expanded to (from graph vocab, {len(requested)} tokens): {requested}")

    adjacency: dict[str, list[tuple[str, dict]]] = defaultdict(list)
    for edge in raw_edges:
        source, target = str(edge.get("source")), str(edge.get("target"))
        if source in nodes and target in nodes:
            adjacency[source].append((target, edge))
            adjacency[target].append((source, edge))

    def relevance(node_id: str) -> int:
        label = str(nodes[node_id].get("label", "")).casefold()
        return sum(term in label for term in requested)

    candidates = [(relevance(node_id), len(adjacency[node_id]), node_id) for node_id in nodes]
    candidates = [item for item in candidates if item[0] > 0]
    candidates.sort(reverse=True)
    starts = [node_id for _, _, node_id in candidates[:3]]
    if not starts:
        print("No matching nodes found.")
        return 0

    visited: set[str] = set()
    traversed_edges: list[tuple[str, str, dict]] = []
    max_nodes = 2000
    if args.mode == "dfs":
        work = [(node_id, 0) for node_id in reversed(starts)]
        while work and len(visited) < max_nodes:
            node_id, depth = work.pop()
            if node_id in visited or depth > 6:
                continue
            visited.add(node_id)
            for neighbor, edge in adjacency[node_id]:
                if neighbor not in visited:
                    traversed_edges.append((node_id, neighbor, edge))
                    work.append((neighbor, depth + 1))
    else:
        work = deque((node_id, 0) for node_id in starts)
        while work and len(visited) < max_nodes:
            node_id, depth = work.popleft()
            if node_id in visited or depth > 3:
                continue
            visited.add(node_id)
            if depth == 3:
                continue
            for neighbor, edge in adjacency[node_id]:
                if neighbor not in visited:
                    traversed_edges.append((node_id, neighbor, edge))
                    work.append((neighbor, depth + 1))

    ranked = sorted(visited, key=lambda node_id: (relevance(node_id), len(adjacency[node_id])), reverse=True)
    start_labels = [nodes[node_id].get("label", node_id) for node_id in starts]
    lines = [f"Traversal: {args.mode.upper()} | Start: {start_labels} | {len(visited)} nodes"]
    for node_id in ranked:
        node = nodes[node_id]
        lines.append(
            "  NODE {label} [src={src} loc={loc}]".format(
                label=node.get("label", node_id),
                src=node.get("source_file", ""),
                loc=node.get("source_location", ""),
            )
        )
    for source, target, edge in traversed_edges:
        if source in visited and target in visited:
            lines.append(
                "  EDGE {source} --{relation} [{confidence}]--> {target}".format(
                    source=nodes[source].get("label", source),
                    relation=edge.get("relation", ""),
                    confidence=edge.get("confidence", ""),
                    target=nodes[target].get("label", target),
                )
            )

    output = "\n".join(lines)
    char_budget = max(200, args.budget) * 4
    if len(output) > char_budget:
        output = output[:char_budget] + f"\n... (truncated at ~{args.budget} token budget)"
    print(output)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
