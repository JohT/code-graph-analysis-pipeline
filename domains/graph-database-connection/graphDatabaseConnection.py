"""Connect Python reports and exploration notebooks to the selected graph database.

The database is selected by the GRAPH_DATABASE environment variable:
  GRAPH_DATABASE=Neo4j (default): requires NEO4J_INITIAL_PASSWORD.
  GRAPH_DATABASE=Relate: requires RELATE_DATABASE, whose generated "<database>.auth-token" file holds the
                         credentials. RELATE_BOLT_URI overrides the default Bolt URI.
"""

import os
from dataclasses import dataclass, field
from pathlib import Path
from typing import TYPE_CHECKING, Any

if TYPE_CHECKING:
    from neo4j import Driver

NEO4J_DEFAULT_BOLT_URI = "bolt://localhost:7687"
RELATE_DEFAULT_BOLT_URI = "bolt://127.0.0.1:7692"


@dataclass(frozen=True)
class GraphDatabaseConnection:
    """Settings needed to connect to a graph database. The password is left out of the text representation."""

    graph_database: str
    uri: str
    user: str
    password: str = field(repr=False)


def _read_relate_credentials(relate_database: str) -> tuple[str, str]:
    token_file = Path(f"{relate_database}.auth-token")
    if not token_file.is_file():
        raise ValueError(f"Relate auth token file not found: {token_file} (check RELATE_DATABASE)")
    user, separator, password = token_file.read_text(encoding="utf-8").strip().partition(":")
    if not (user and separator and password):
        raise ValueError(f"Relate auth token file {token_file} must contain 'user:password'")
    return user, password


def read_connection_settings(neo4j_uri: str = NEO4J_DEFAULT_BOLT_URI) -> GraphDatabaseConnection:
    """Read the connection settings of the selected graph database from the environment.

    Args:
        neo4j_uri: Bolt URI used for Neo4j. Ignored for Relate.

    Raises:
        ValueError: If a required environment variable or the Relate auth token file is missing or invalid.
    """
    if os.environ.get("GRAPH_DATABASE", "Neo4j") == "Relate":
        relate_database = os.environ.get("RELATE_DATABASE")
        if not relate_database:
            raise ValueError("RELATE_DATABASE environment variable must be set when GRAPH_DATABASE=Relate")
        user, password = _read_relate_credentials(relate_database)
        uri = os.environ.get("RELATE_BOLT_URI", RELATE_DEFAULT_BOLT_URI)
        return GraphDatabaseConnection("Relate", uri, user, password)

    password = os.environ.get("NEO4J_INITIAL_PASSWORD")
    if not password:
        raise ValueError("NEO4J_INITIAL_PASSWORD environment variable must be set to connect to Neo4j")
    return GraphDatabaseConnection("Neo4j", neo4j_uri, "neo4j", password)


def connect_to_graph_database(neo4j_uri: str = NEO4J_DEFAULT_BOLT_URI, **driver_options: Any) -> "Driver":
    """Connect to the selected graph database and return a verified driver.

    Args:
        neo4j_uri: Bolt URI used for Neo4j. Ignored for Relate.
        driver_options: Additional options passed on to the Neo4j Python driver.

    Raises:
        ValueError: If the connection settings are missing or invalid.
    """
    # Imported lazily so that the connection settings can be read and tested without the Neo4j driver installed.
    from neo4j import GraphDatabase

    connection = read_connection_settings(neo4j_uri)
    driver = GraphDatabase.driver(connection.uri, auth=(connection.user, connection.password), **driver_options)
    driver.verify_connectivity()
    print(f"Connected to {connection.graph_database} at {connection.uri}")
    return driver
