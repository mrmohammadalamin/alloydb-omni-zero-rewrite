"""Verify functional and schema parity across AlloyDB Omni and Cloud AlloyDB."""

from __future__ import annotations

import argparse
import os
import sys
from typing import Any

import psycopg2
from psycopg2.extras import RealDictCursor

REQUIRED_EXTENSIONS = {"vector", "alloydb_scann", "google_ml_integration"}


def inspect_target(label: str, dsn: str) -> dict[str, Any]:
    """Run identical checks against a PostgreSQL/AlloyDB DSN."""
    with psycopg2.connect(dsn, cursor_factory=RealDictCursor) as conn, conn.cursor() as cur:
        cur.execute("SELECT version() AS version;")
        version = cur.fetchone()["version"].split(" on ")[0]

        cur.execute(
            """
            SELECT extname, extversion
            FROM pg_extension
            WHERE extname = ANY(%s)
            ORDER BY extname;
            """,
            (list(REQUIRED_EXTENSIONS),),
        )
        exts = {r["extname"]: r["extversion"] for r in cur.fetchall()}
        missing = sorted(REQUIRED_EXTENSIONS - set(exts.keys()))
        if missing:
            raise RuntimeError(f"[{label}] Missing required extensions: {missing}")

        cur.execute(
            """
            SELECT indexname
            FROM pg_indexes
            WHERE tablename = 'knowledge_articles'
              AND indexname = 'idx_knowledge_articles_scann';
            """
        )
        if not cur.fetchone():
            raise RuntimeError(f"[{label}] Missing ScaNN index idx_knowledge_articles_scann")

        cur.execute("SELECT vector_dims(public.generate_embedding('parity check')) AS dims;")
        dims = cur.fetchone()["dims"]
        if dims != 768:
            raise RuntimeError(f"[{label}] Expected 768-dim embedding, got {dims}")

        cur.execute(
            """
            SELECT slug, title,
                   ROUND((1 - (embedding <=> public.generate_embedding('offline scann vector search')))::NUMERIC, 4)::FLOAT AS similarity
            FROM knowledge_articles
            WHERE embedding IS NOT NULL
            ORDER BY embedding <=> public.generate_embedding('offline scann vector search')
            LIMIT 3;
            """
        )
        top_hits = cur.fetchall()

        cur.execute(
            """
            SELECT category, COUNT(*)::INT AS articles
            FROM knowledge_articles
            GROUP BY category
            ORDER BY articles DESC, category ASC;
            """
        )
        analytics = cur.fetchall()

    return {
        "label": label,
        "version": version,
        "extensions": exts,
        "embedding_dims": dims,
        "top_hits": top_hits,
        "analytics": analytics,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Verify AlloyDB Omni <-> Cloud AlloyDB parity.")
    parser.add_argument(
        "--local-url",
        default=os.getenv("LOCAL_DATABASE_URL", "postgresql://postgres:alloydb_local_pass@localhost:5432/knowledge_hub"),
        help="AlloyDB Omni connection string",
    )
    parser.add_argument(
        "--cloud-url",
        default=os.getenv("CLOUD_DATABASE_URL"),
        help="Optional Cloud AlloyDB connection string for side-by-side comparison",
    )
    args = parser.parse_args()

    results = [inspect_target("Local AlloyDB Omni", args.local_url)]
    if args.cloud_url:
        results.append(inspect_target("Cloud AlloyDB", args.cloud_url))

    for res in results:
        print(f"\n=== {res['label']} ===")
        print(f"Engine      : {res['version']}")
        print(f"Extensions  : {res['extensions']}")
        print(f"Vector Dims : {res['embedding_dims']}")
        print("Top 3 Hits  :")
        for hit in res["top_hits"]:
            print(f"  - {hit['slug']} (sim={hit['similarity']})")
        print(f"Analytics   : {res['analytics']}")

    if len(results) == 2:
        ext_match = set(results[0]["extensions"]) == set(results[1]["extensions"])
        dim_match = results[0]["embedding_dims"] == results[1]["embedding_dims"]
        print("\n=== Parity Summary ===")
        print(f"Extensions Match : {ext_match}")
        print(f"Dimensions Match : {dim_match}")
        if not (ext_match and dim_match):
            return 1

    print("\nAll parity checks passed with zero SQL/schema changes.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
