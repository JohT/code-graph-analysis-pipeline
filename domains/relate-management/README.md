# relate-management

Owns installation, startup, and shutdown of a local [Relate](https://relatedb.ai) graph database.

Relate is a lightweight, file-based graph database with Cypher compatibility.
Unlike Neo4j, Relate runs as a single binary — no JVM required.
Most Cypher queries run unchanged on both Neo4j and Relate.
Queries requiring Neo4j Graph Data Science (GDS) or APOC plugins are not available on Relate.

## When to use

**Normally you do not need this.** [`analyze.sh`](../../scripts/analysis/analyze.sh)
handles setup automatically when `--graph-database Relate` is passed.

Use this domain directly for on-demand tasks outside a full analysis run:

- **Install** Relate for experimentation or integration: `setupRelate.sh`
- **Start** HTTP and Bolt servers for a Relate database: `startRelate.sh`
- **Stop** a running Relate server: `stopRelate.sh`

## Scripts

| Script | Purpose |
| ------ | ------- |
| [setupRelate.sh](./setupRelate.sh) | Download and install Relate binary into `tools/relate-<version>/` |
| [startRelate.sh](./startRelate.sh) | Start HTTP and Bolt servers in background (used by analysis, `--explore` mode and manual use) |
| [stopRelate.sh](./stopRelate.sh) | Stop the running Relate server gracefully |
| [convertRelateQueryResponse.sh](./convertRelateQueryResponse.sh) | Convert HTTP Query API responses into Neo4j's format for [executeQuery.sh](../../scripts/executeQuery.sh) |

## Running Analysis with Relate

```bash
# From an analysis workspace (e.g. temp/my-project)
# Prerequisites: Create indices/ subdirectory with *.scip.json files

# Full analysis with Relate
../../scripts/analysis/analyze.sh --graph-database Relate

# Single domain with Relate
../../scripts/analysis/analyze.sh --graph-database Relate --domain cyclic-dependencies --report Csv --keep-running

# Explore mode — keeps Relate server running after analysis
../../scripts/analysis/analyze.sh --graph-database Relate --explore
```

## Server Lifecycle

Relate is used like Neo4j. [`analyze.sh`](../../scripts/analysis/analyze.sh) imports the data with the Relate CLI,
then starts the server. All analysis and report queries use HTTP, Python reports use Bolt.
The server is stopped at the end unless `--keep-running` or `--explore` is set.

A running server locks the database. If an analysis fails, the server keeps running
and the next analysis in the same workspace stops it before importing.

## Manual Step-by-Step

For explicit control over each step:

```bash
# From an analysis workspace (e.g. temp/my-project)

# Step 1: Install Relate
../../domains/relate-management/setupRelate.sh

# Step 2: Convert SCIP indices to admin CSV format
INDICES_DIRECTORY=indices IMPORT_DIRECTORY=import \
  ../../domains/scip-index-import/convertScipIndexToCsvForNeo4jAdminCrossFileImport.sh

# Step 3: Import CSV into Relate (creates data/relate-scip.db)
../../domains/scip-index-import/importScipIndexToRelate.sh

# Step 4 (optional): Import git history
../../domains/git-history/import/importGitToRelate.sh

# Step 5 (optional): Start HTTP and Bolt servers for interactive exploration
../../domains/relate-management/startRelate.sh
# HTTP: http://127.0.0.1:7691 (browser)
# Bolt: bolt://127.0.0.1:7692 (Neo4j Desktop / Neo4j Browser)

# Step 6 (optional): Stop the server
../../domains/relate-management/stopRelate.sh
```

## Connecting with Neo4j Browser

Use the hosted [Neo4j Browser](https://browser.neo4j.io) or Neo4j Desktop to explore a
running Relate database:

1. Navigate to <https://browser.neo4j.io>
2. Use Bolt protocol: `bolt://127.0.0.1:7692`
3. Username: `relate`
4. Password: contents of `data/relate-scip.db.auth-token` (format: `username:password`)

## Environment Variables

| Variable | Default | Description |
| -------- | ------- | ----------- |
| `RELATE_VERSION` | `1.7.0` | Relate version to install |
| `RELATE_SHA256` | _(pinned in `setupRelate.sh`)_ | Expected SHA-256 of the downloaded binary. Needed when `RELATE_VERSION` differs from the pinned version |
| `TOOLS_DIRECTORY` | `tools` | Directory for database installations |
| `SHARED_DOWNLOADS_DIRECTORY` | `../downloads` | Shared download cache directory |
| `RELATE_BIN` | _(exported by setupRelate.sh)_ | Path to the Relate binary |
| `RELATE_DATABASE` | `data/relate-scip.db` | Path to the Relate database directory |
| `RELATE_HTTP_HOST` | `127.0.0.1` | HTTP server bind address |
| `RELATE_HTTP_PORT` | `7691` | HTTP server port (differs from Neo4j's ports 7474 and 7687, so both can run side by side) |
| `RELATE_BOLT_PORT` | `7692` | Bolt protocol port |
| `RELATE_QUERY_INTERFACE` | `CLI` | How shell scripts query Relate: `CLI` or `HTTP`. Set by `startRelate.sh` and `stopRelate.sh` |
| `DATA_DIRECTORY` | `./data` | Base directory for database files |
| `RUNTIME_DIRECTORY` | `./runtime` | Base directory for runtime files (logs, PID) |

## Known Limitations

- **GDS unavailable:** Graph Data Science algorithms (SCC, WCC, Leiden) are not available.
  Domains using GDS are skipped when running with Relate.
- **APOC unavailable:** APOC procedure calls fail on Relate. Queries using APOC are skipped.
- **jQAssistant unsupported:** Java artifact scanning requires Neo4j. The `java` domain
  is automatically excluded when running with Relate.
- **LOAD CSV file size limit:** Relate enforces an 8 MiB per-file limit on LOAD CSV.
  Git history import uses the `git-to-graph` Relate extension instead of LOAD CSV.
- **Merge commits excluded from git import:** The `git-to-graph` extension excludes merge
  commits by design.

## References

- [Relate documentation](https://relatedb.ai/docs)
- [git-to-graph extension](https://relatedb.ai/docs/guides/extensions/git-to-graph)
- [Migrate from Neo4j](https://relatedb.ai/docs/guides/migrate/from-neo4j)
