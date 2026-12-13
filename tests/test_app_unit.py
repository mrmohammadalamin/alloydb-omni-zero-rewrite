"""Unit and structural validation tests (no live AlloyDB instance required)."""

from __future__ import annotations

import sys
import unittest
from pathlib import Path
from unittest.mock import patch

import yaml

ROOT_DIR = Path(__file__).resolve().parents[1]
APP_DIR = ROOT_DIR / "app"
SCRIPTS_DIR = ROOT_DIR / "scripts"
sys.path.insert(0, str(APP_DIR))
sys.path.insert(0, str(SCRIPTS_DIR))

import db  # noqa: E402
import verify_parity  # noqa: E402
from fastapi.testclient import TestClient  # noqa: E402
import main  # noqa: E402


class TestProjectStructureAndConfig(unittest.TestCase):
    def test_docker_compose_valid_yaml(self) -> None:
        compose = yaml.safe_load((ROOT_DIR / "docker-compose.yml").read_text(encoding="utf-8"))
        self.assertIn("services", compose)
        self.assertEqual(set(compose["services"].keys()), {"alloydb-omni", "alloydb-ml-agent", "ollama", "app"})
        self.assertEqual(compose["services"]["alloydb-omni"]["image"], "google/alloydbomni:16")

    def test_required_sql_files_present_and_consistent(self) -> None:
        sql_paths = [
            ROOT_DIR / "db" / "01_extensions.sql",
            ROOT_DIR / "db" / "02_schema.sql",
            ROOT_DIR / "db" / "03_indexes.sql",
            ROOT_DIR / "db" / "seed.sql",
            ROOT_DIR / "db" / "env" / "bootstrap_local.sql",
            ROOT_DIR / "db" / "env" / "bootstrap_cloud.sql",
        ]
        for path in sql_paths:
            self.assertTrue(path.exists(), f"Missing SQL file: {path}")

        schema_sql = (ROOT_DIR / "db" / "02_schema.sql").read_text(encoding="utf-8")
        index_sql = (ROOT_DIR / "db" / "03_indexes.sql").read_text(encoding="utf-8")
        local_sql = (ROOT_DIR / "db" / "env" / "bootstrap_local.sql").read_text(encoding="utf-8")
        cloud_sql = (ROOT_DIR / "db" / "env" / "bootstrap_cloud.sql").read_text(encoding="utf-8")

        self.assertIn("vector(768)", schema_sql)
        self.assertIn("USING scann", index_sql)
        self.assertIn("public.generate_embedding(input_text TEXT)", local_sql)
        self.assertIn("public.generate_embedding(input_text TEXT)", cloud_sql)
        self.assertIn("nomic-embed-text", local_sql)
        self.assertIn("text-embedding-004", cloud_sql)

    def test_default_database_url(self) -> None:
        with patch.dict("os.environ", {}, clear=True):
            url = db.get_database_url()
        self.assertTrue(url.startswith("postgresql://"))
        self.assertIn("knowledge_hub", url)

    def test_required_extensions_set(self) -> None:
        self.assertEqual(
            verify_parity.REQUIRED_EXTENSIONS,
            {"vector", "alloydb_scann", "google_ml_integration"},
        )


class TestApiEndpoints(unittest.TestCase):
    def setUp(self) -> None:
        self.client = TestClient(main.app)

    def test_ui_served(self) -> None:
        resp = self.client.get("/")
        self.assertEqual(resp.status_code, 200)
        self.assertIn("AlloyDB Portable AI Hub", resp.text)

    def test_health_endpoint(self) -> None:
        mock_status = {
            "env_label": "Local AlloyDB Omni (Offline)",
            "pg_version": "PostgreSQL 16.4",
            "extensions": [{"extname": "alloydb_scann", "extversion": "1.0"}],
            "columnar_enabled": "on",
            "scann_index": {"indexname": "idx_knowledge_articles_scann"},
            "total_articles": 10,
            "embedded_articles": 10,
        }
        with patch.object(db, "fetch_environment_status", return_value=mock_status):
            resp = self.client.get("/api/health")
        self.assertEqual(resp.status_code, 200)
        body = resp.json()
        self.assertEqual(body["status"], "ok")
        self.assertEqual(body["total_articles"], 10)

    def test_search_endpoint(self) -> None:
        mock_hits = [
            {
                "id": 1,
                "slug": "alloydb-omni-offline-dev",
                "title": "Running AlloyDB Omni Offline in Docker Compose",
                "category": "architecture",
                "region": "global",
                "priority_score": 95,
                "view_count": 1420,
                "resolution_mins": 8.5,
                "content": "Demo content",
                "similarity": 0.9123,
            }
        ]
        with patch.object(db, "search_articles", return_value=mock_hits) as mocked:
            resp = self.client.get("/api/search?q=offline%20docker&category=architecture&limit=3")
        self.assertEqual(resp.status_code, 200)
        mocked.assert_called_once_with(
            query="offline docker",
            category="architecture",
            region=None,
            limit=3,
        )
        self.assertEqual(resp.json()["count"], 1)

    def test_explain_endpoint(self) -> None:
        with patch.object(db, "explain_vector_search", return_value=["Limit  (...)"]):
            resp = self.client.get("/api/explain?q=scann")
        self.assertEqual(resp.status_code, 200)
        self.assertEqual(resp.json()["plan"], ["Limit  (...)"])

    def test_create_article_endpoint(self) -> None:
        mock_saved = {
            "id": 11,
            "slug": "test-article",
            "title": "Test Article",
            "category": "ai-search",
            "region": "global",
            "priority_score": 90,
            "has_embedding": True,
            "updated_at": "2026-12-12T00:00:00Z",
        }
        with patch.object(db, "upsert_article", return_value=mock_saved):
            resp = self.client.post(
                "/api/articles",
                json={
                    "slug": "test-article",
                    "title": "Test Article",
                    "category": "ai-search",
                    "region": "global",
                    "priority_score": 90,
                    "content": "This is a test article for AlloyDB Omni parity.",
                },
            )
        self.assertEqual(resp.status_code, 201)
        self.assertTrue(resp.json()["article"]["has_embedding"])

    def test_analytics_endpoint(self) -> None:
        mock_analytics = {
            "breakdown": [
                {
                    "category": "ai-search",
                    "article_count": 4,
                    "total_views": 6640,
                    "avg_priority": 89.0,
                    "avg_resolution_mins": 12.63,
                }
            ],
            "plan": ["HashAggregate ..."],
        }
        with patch.object(db, "fetch_analytics", return_value=mock_analytics):
            resp = self.client.get("/api/analytics")
        self.assertEqual(resp.status_code, 200)
        self.assertEqual(len(resp.json()["breakdown"]), 1)


if __name__ == "__main__":
    unittest.main()
