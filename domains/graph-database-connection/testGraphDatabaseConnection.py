"""Unit tests for graphDatabaseConnection.py."""

import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parent))

from graphDatabaseConnection import read_connection_settings  # noqa: E402


@pytest.fixture
def relate_database(monkeypatch: pytest.MonkeyPatch, tmp_path: Path) -> Path:
    database = tmp_path / "relate.db"
    monkeypatch.setenv("GRAPH_DATABASE", "Relate")
    monkeypatch.setenv("RELATE_DATABASE", str(database))
    monkeypatch.delenv("RELATE_BOLT_URI", raising=False)
    return database


def test_relate_credentials_are_read_from_the_auth_token_file(relate_database: Path) -> None:
    Path(f"{relate_database}.auth-token").write_text("relate:secret:with-colon\n", encoding="utf-8")

    connection = read_connection_settings()

    assert (connection.uri, connection.user, connection.password) == ("bolt://127.0.0.1:7692", "relate", "secret:with-colon")
    assert "secret" not in repr(connection)


def test_missing_auth_token_file_is_reported(relate_database: Path) -> None:
    with pytest.raises(ValueError, match="auth token file not found"):
        read_connection_settings()


@pytest.mark.parametrize("content", ["", "relate", "relate:", ":secret"])
def test_malformed_auth_token_file_is_reported(relate_database: Path, content: str) -> None:
    Path(f"{relate_database}.auth-token").write_text(content, encoding="utf-8")

    with pytest.raises(ValueError, match="must contain 'user:password'"):
        read_connection_settings()


def test_missing_relate_database_is_reported(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("GRAPH_DATABASE", "Relate")
    monkeypatch.delenv("RELATE_DATABASE", raising=False)

    with pytest.raises(ValueError, match="RELATE_DATABASE"):
        read_connection_settings()


def test_neo4j_uses_the_given_uri(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.delenv("GRAPH_DATABASE", raising=False)
    monkeypatch.setenv("NEO4J_INITIAL_PASSWORD", "secret")

    connection = read_connection_settings("bolt://example:1234")

    assert (connection.graph_database, connection.uri, connection.user) == ("Neo4j", "bolt://example:1234", "neo4j")


def test_missing_neo4j_password_is_reported(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.delenv("GRAPH_DATABASE", raising=False)
    monkeypatch.delenv("NEO4J_INITIAL_PASSWORD", raising=False)

    with pytest.raises(ValueError, match="NEO4J_INITIAL_PASSWORD"):
        read_connection_settings()
