# graph-database-connection

Connects Python chart scripts and exploration notebooks to the selected graph database, Neo4j or Relate.
Kept in one place because many domains need it.

## Configuration

| Environment variable | Description |
| -------------------- | ----------- |
| `GRAPH_DATABASE` | `Neo4j` (default) or `Relate` |
| `NEO4J_INITIAL_PASSWORD` | Required for Neo4j |
| `RELATE_DATABASE` | Required for Relate. Its `<database>.auth-token` file holds the credentials |
| `RELATE_BOLT_URI` | Optional for Relate. Default: `bolt://127.0.0.1:7692` |

## Usage

Exploration notebooks load [graphDatabaseConnection.py](./graphDatabaseConnection.py) by file path.
The notebook check runs all `import` statements from the repository root, where a local module is not found.

```python
import runpy
connect_to_graph_database = runpy.run_path("../../graph-database-connection/graphDatabaseConnection.py")["connect_to_graph_database"]
driver = connect_to_graph_database()
```

Python scripts add this directory to `sys.path` and import the module.

## Tests

The tests cover the connection settings. No running database is needed.

```bash
pytest domains/graph-database-connection
```
