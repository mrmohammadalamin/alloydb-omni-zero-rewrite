"""Pure PostgreSQL data-access layer using standard psycopg2.

Zero cloud-proprietary SDKs or environment-specific SQL branches:
the exact same queries run against Local AlloyDB Omni and Cloud AlloyDB.
"""

from __future__ import annotations

import os
from contextlib import contextmanager
from typing import Any, Iterator

import psycopg2
from psycopg2.extras import RealDictCursor


def get_database_url() -> str:
    """Return the PostgreSQL connection string from DATABASE_URL."""
    return os.getenv(
        "DATABASE_URL",
        "postgresql://postgres:alloydb_local_pass@localhost:5432/knowledge_hub",
    )


@contextmanager
def get_conn() -> Iterator[Any]:
    """Open a short-lived psycopg2 connection configured for dict rows."""
    conn = psycopg2.connect(get_database_url(), cursor_factory=RealDictCursor)
    try:
        yield conn
    finally:
        conn.close()


def fetch_environment_status() -> dict[str, Any]:
    """Inspect Postgres version, extensions, ScaNN index, and row counts."""
    with get_conn() as conn, conn.cursor() as cur:
        cur.execute("SELECT version() AS pg_version;")
        pg_version = cur.fetchone()["pg_version"]

        cur.execute(
            """
            SELECT extname, extversion
            FROM pg_extension
            WHERE extname IN ('vector', 'alloydb_scann', 'google_ml_integration')
            ORDER BY extname;
            """
        )
        extensions = cur.fetchall()

        cur.execute(
            """
            SELECT COALESCE(current_setting('google_columnar_engine.enabled', true), 'off') AS columnar_enabled;
            """
        )
        columnar_enabled = cur.fetchone()["columnar_enabled"]

        cur.execute(
            """
            SELECT indexname, indexdef
            FROM pg_indexes
            WHERE tablename = 'knowledge_articles'
              AND indexname = 'idx_knowledge_articles_scann';
            """
        )
        scann_index = cur.fetchone()

        cur.execute(
            """
            SELECT
                COUNT(*)::INT AS total_articles,
                COUNT(embedding)::INT AS embedded_articles
            FROM knowledge_articles;
            """
        )
        counts = cur.fetchone()

    return {
        "env_label": os.getenv("ENV_LABEL", "AlloyDB (Unspecified)"),
        "pg_version": pg_version,
        "extensions": extensions,
        "columnar_enabled": columnar_enabled,
        "scann_index": scann_index,
        "total_articles": counts["total_articles"],
        "embedded_articles": counts["embedded_articles"],
    }


def search_articles(
    query: str,
    category: str | None = None,
    region: str | None = None,
    limit: int = 5,
) -> list[dict[str, Any]]:
    """Run hybrid relational + ScaNN cosine similarity search via SQL."""
    sql = """
        WITH q AS (
            SELECT public.generate_embedding(%s) AS query_vec
        )
        SELECT
            ka.id,
            ka.slug,
            ka.title,
            ka.category,
            ka.region,
            ka.priority_score,
            ka.view_count,
            ka.resolution_mins::FLOAT AS resolution_mins,
            ka.content,
            ROUND((1 - (ka.embedding <=> q.query_vec))::NUMERIC, 4)::FLOAT AS similarity
        FROM knowledge_articles ka, q
        WHERE ka.embedding IS NOT NULL
          AND (%s::TEXT IS NULL OR ka.category = %s)
          AND (%s::TEXT IS NULL OR ka.region = %s)
        ORDER BY ka.embedding <=> q.query_vec
        LIMIT %s;
    """
    cat = category or None
    reg = region or None
    with get_conn() as conn, conn.cursor() as cur:
        cur.execute(sql, (query, cat, cat, reg, reg, limit))
        return cur.fetchall()


def explain_vector_search(query: str, limit: int = 5) -> list[str]:
    """Return the PostgreSQL EXPLAIN plan for the vector search query."""
    sql = """
        EXPLAIN (FORMAT TEXT)
        SELECT id, title
        FROM knowledge_articles
        WHERE embedding IS NOT NULL
        ORDER BY embedding <=> public.generate_embedding(%s)
        LIMIT %s;
    """
    with get_conn() as conn, conn.cursor() as cur:
        cur.execute(sql, (query, limit))
        rows = cur.fetchall()
    return [row["QUERY PLAN"] for row in rows]


def upsert_article(
    slug: str,
    title: str,
    category: str,
    region: str,
    priority_score: int,
    content: str,
) -> dict[str, Any]:
    """Insert or update an article and compute its 768-dim embedding in SQL."""
    sql = """
        INSERT INTO knowledge_articles (
            slug, title, category, region, priority_score, content, embedding
        )
        VALUES (
            %s, %s, %s, %s, %s, %s,
            public.generate_embedding(%s || E'\n\n' || %s)
        )
        ON CONFLICT (slug) DO UPDATE SET
            title = EXCLUDED.title,
            category = EXCLUDED.category,
            region = EXCLUDED.region,
            priority_score = EXCLUDED.priority_score,
            content = EXCLUDED.content,
            embedding = EXCLUDED.embedding,
            updated_at = NOW()
        RETURNING id, slug, title, category, region, priority_score,
                  (embedding IS NOT NULL) AS has_embedding, updated_at;
    """
    with get_conn() as conn, conn.cursor() as cur:
        cur.execute(
            sql,
            (slug, title, category, region, priority_score, content, title, content),
        )
        row = cur.fetchone()
        conn.commit()
    return row


def fetch_analytics() -> dict[str, Any]:
    """Run HTAP analytical aggregation queries across knowledge_articles."""
    agg_sql = """
        SELECT
            category,
            COUNT(*)::INT AS article_count,
            COALESCE(SUM(view_count), 0)::INT AS total_views,
            ROUND(AVG(priority_score)::NUMERIC, 1)::FLOAT AS avg_priority,
            ROUND(AVG(resolution_mins)::NUMERIC, 2)::FLOAT AS avg_resolution_mins
        FROM knowledge_articles
        GROUP BY category
        ORDER BY total_views DESC, category ASC;
    """
    explain_sql = f"EXPLAIN (FORMAT TEXT) {agg_sql}"
    with get_conn() as conn, conn.cursor() as cur:
        cur.execute(agg_sql)
        breakdown = cur.fetchall()
        cur.execute(explain_sql)
        plan = [row["QUERY PLAN"] for row in cur.fetchall()]
    return {"breakdown": breakdown, "plan": plan}
