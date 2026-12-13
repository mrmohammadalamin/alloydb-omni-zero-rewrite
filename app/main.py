"""FastAPI service demonstrating zero-rewrite portability from AlloyDB Omni to Cloud AlloyDB."""

from __future__ import annotations

from pathlib import Path
from typing import Optional

from dotenv import load_dotenv
from fastapi import FastAPI, HTTPException, Query
from fastapi.responses import FileResponse
from pydantic import BaseModel, Field

import db

load_dotenv()

app = FastAPI(
    title="AlloyDB Portable AI Hub",
    description="Identical SQL, extensions, ScaNN index, and app code across AlloyDB Omni & Cloud AlloyDB.",
    version="1.0.0",
)

STATIC_INDEX = Path(__file__).parent / "static" / "index.html"


class ArticleIn(BaseModel):
    slug: str = Field(..., min_length=2, max_length=120)
    title: str = Field(..., min_length=3, max_length=240)
    category: str = Field(..., min_length=2, max_length=60)
    region: str = Field(default="global", min_length=2, max_length=40)
    priority_score: int = Field(default=80, ge=1, le=100)
    content: str = Field(..., min_length=10)


@app.get("/", include_in_schema=False)
def serve_ui() -> FileResponse:
    """Serve the interactive single-page demo UI."""
    return FileResponse(STATIC_INDEX)


@app.get("/api/health")
def health() -> dict:
    """Return database parity diagnostics (extensions, ScaNN, columnar, counts)."""
    try:
        return {"status": "ok", **db.fetch_environment_status()}
    except Exception as exc:
        raise HTTPException(status_code=503, detail=f"Database error: {exc}") from exc


@app.get("/api/search")
def search(
    q: str = Query(..., min_length=2, description="Natural-language search query"),
    category: Optional[str] = Query(default=None),
    region: Optional[str] = Query(default=None),
    limit: int = Query(default=5, ge=1, le=20),
) -> dict:
    """Semantic vector search + optional relational filters."""
    try:
        results = db.search_articles(query=q, category=category, region=region, limit=limit)
        return {"query": q, "count": len(results), "results": results}
    except Exception as exc:
        raise HTTPException(status_code=500, detail=f"Search failed: {exc}") from exc


@app.get("/api/explain")
def explain(
    q: str = Query(default="offline vector search with scann", min_length=2),
    limit: int = Query(default=5, ge=1, le=20),
) -> dict:
    """Inspect the PostgreSQL execution plan for vector search."""
    try:
        return {"query": q, "plan": db.explain_vector_search(query=q, limit=limit)}
    except Exception as exc:
        raise HTTPException(status_code=500, detail=f"EXPLAIN failed: {exc}") from exc


@app.post("/api/articles", status_code=201)
def create_article(payload: ArticleIn) -> dict:
    """Create or update an article with in-database embedding generation."""
    try:
        article = db.upsert_article(
            slug=payload.slug,
            title=payload.title,
            category=payload.category,
            region=payload.region,
            priority_score=payload.priority_score,
            content=payload.content,
        )
        return {"status": "saved", "article": article}
    except Exception as exc:
        raise HTTPException(status_code=500, detail=f"Upsert failed: {exc}") from exc


@app.get("/api/analytics")
def analytics() -> dict:
    """Run HTAP category rollups and return the query plan."""
    try:
        return db.fetch_analytics()
    except Exception as exc:
        raise HTTPException(status_code=500, detail=f"Analytics failed: {exc}") from exc
