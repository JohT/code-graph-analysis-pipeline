# Relate Management Domain

Owns the installation and execution of the local Relate Graph Database: download, install, and start/stop.

## When to use

**Normally you don't need this.** [`analyze.sh`](./../../scripts/analysis/analyze.sh) handles setup automatically. 

Use this domain directly only for on-demand tasks outside a full analysis run:

- **Install** Relate for experimentation or integration
- **Check** whether and where Relate is installed
- **Start** HTTP and Bolt servers for a Relate database (runs in background)
- **Stop** a running Relate server

> ℹ️ **About Relate vs Neo4j**: Unlike Neo4j, Relate is a **single-process database engine**. Relate databases are file-based stores accessed via CLI, embedded API, or optional HTTP/Bolt servers. The start script runs the server in the background (backgroundable, unlike older designs), and the stop script finds and terminates it cleanly.

## Workflow: Analyzing Code with Relate

### Experimental End-to-End Automation (Recommended)

The **experimental** `analyzeWithRelateExperimental.sh` script automates all steps of the SCIP-to-Relate workflow in one command:

```bash
# From your analysis workspace (temp/MyProject)
# Prerequisites: Create indices/ subdirectory with *.scip.json files

# Run the full workflow (setup, CSV convert, import, start server)
../../domains/relate-management/analyzeWithRelateExperimental.sh

# Or keep the server running for interactive exploration
../../domains/relate-management/analyzeWithRelateExperimental.sh --keep-running

# View logs in another terminal
tail -f runtime/logs/relate.log

# Stop the server when done
./stopRelate.sh
```

The script will:
1. Validate SCIP indices are present
2. Install Relate if needed
3. Convert SCIP indices to CSV
4. Import CSV into Relate
5. **Enrich the database** with structural nodes and relationships (Files, Modules, Artifacts)
6. Start HTTP and Bolt servers
7. Display connection credentials

**Idempotent**: Running the script multiple times is fast—it skips conversion and import if the files/database already exist. Second runs typically complete in <0.2 seconds.

### Manual Step-by-Step (Advanced)

If you have SCIP indices and want explicit control over each step:

```bash
# From your analysis workspace (temp/MyProject)

# Step 1: Install Relate (if not already done)
../../domains/relate-management/setupRelate.sh

# Step 2: Generate admin-format CSV files (if not already done)
INDICES_DIRECTORY=indices IMPORT_DIRECTORY=import \
  ../../domains/scip-index-import/convertScipIndexToCsvForNeo4jAdminCrossFileImport.sh

# Step 3: Import CSV into Relate (creates data/relate-scip.db)
../../domains/relate-scip-import/importScipIndexToRelate.sh

# Step 4: Enrich the database with structural nodes and relationships
../../domains/relate-scip-import/enrichScipDataInRelate.sh

# Step 5: Query or explore via CLI
./tools/relate-1.7.0/relate --database data/relate-scip.db \
  "MATCH (n) RETURN count(n) AS nodes"

# Step 6 (optional): Start HTTP and Bolt servers in background
./startRelate.sh
# Then open http://127.0.0.1:7687 (HTTP) or use bolt://127.0.0.1:7688 (Bolt clients)

# Step 7 (optional): Stop the server
./stopRelate.sh
```

See [domains/relate-scip-import/README.md](../relate-scip-import/README.md) for details.

### Connecting with Neo4j Browser

Use the hosted [Neo4j Browser](https://browser.neo4j.io) to explore your local Relate database:

1. Navigate to https://browser.neo4j.io
2. Use **Bolt protocol**: paste `bolt://127.0.0.1:7688` (or the address shown when you ran `./startRelate.sh`)
3. **Username**: `relate`
4. **Password**: the auth token from `data/relate-scip.db.auth-token`

The auth token file contains the credentials in format `username:password`. You can view it with:

```bash
cat data/relate-scip.db.auth-token
```

**Alternative UI options:**

- **Neo4j Desktop**: Install the local [Neo4j Desktop](https://neo4j.com/download) application and connect via Bolt
- **Build Neo4j Browser locally**: Clone [github.com/neo4j/neo4j-browser](https://github.com/neo4j/neo4j-browser) and run it locally for custom development

## Scripts

### Entry points

| Script | Purpose |
| ------ | ------- |
| [setupRelate.sh](./setupRelate.sh) | Install Relate binary — **called by `analyze.sh` automatically** |
| [startRelate.sh](./startRelate.sh) | Start HTTP and Bolt servers in background (with telemetry disabled) |
| [stopRelate.sh](./stopRelate.sh) | Stop a running Relate server gracefully |
| [analyzeWithRelateExperimental.sh](./analyzeWithRelateExperimental.sh) | **EXPERIMENTAL**: End-to-end SCIP analysis workflow (setup, CSV convert, import, start server) |

### Tests

Tests for this domain are not yet implemented.

## On-demand examples

Run from an analysis workspace (e.g. `temp/MyProject`) using the workspace forwarding scripts, or from the repo root using the full path.

```shell
# Install Relate:
./domains/relate-management/setupRelate.sh

# Start servers in background (database must exist in data/relate-scip.db):
./startRelate.sh
# HTTP: http://127.0.0.1:7687
# Bolt: bolt://127.0.0.1:7688

# Stop the running server:
./stopRelate.sh

# Or set variables explicitly:
DATA_DIRECTORY=./mydata RELATE_DATABASE=./mydata/my-graph.db \
  ./domains/relate-management/startRelate.sh

# Custom ports:
RELATE_HTTP_PORT=8000 RELATE_BOLT_PORT=8001 ./startRelate.sh

# Check if running:
ps -p $(cat data/.relate.pid)
```

## Environment variables

| Variable | Default | Description |
| -------- | ------- | ----------- |
| `RELATE_VERSION` | `1.7.0` | Relate version to download/use |
| `TOOLS_DIRECTORY` | `tools` | Directory where Relate is installed |
| `DATA_DIRECTORY` | `./data` | Directory containing database files |
| `RUNTIME_DIRECTORY` | `./runtime` | Directory for logs and runtime state |
| `RELATE_DATABASE` | `${DATA_DIRECTORY}/relate-scip.db` | Path to Relate database directory |
| `RELATE_HTTP_HOST` | `127.0.0.1` | HTTP server bind host |
| `RELATE_HTTP_PORT` | `7687` | HTTP server port |
| `RELATE_BOLT_PORT` | `7688` | Bolt protocol port |
| `SHARED_DOWNLOADS_DIRECTORY` | `../downloads` (parent of workspace) | Cache directory for downloaded binaries (setup only) |
| `RELATE_MANAGEMENT_DIR` | _(auto-resolved)_ | Absolute path to this domain directory |
| `SCRIPTS_DIR` | _(auto-resolved)_ | Absolute path to the shared `scripts/` directory |

## Telemetry and Privacy

**Telemetry is disabled by default.** The `startRelate.sh` script sets `DO_NOT_TRACK=1` to disable Mixpanel usage metrics collection.

This follows the standard [DO_NOT_TRACK](https://consoledonottrack.com/) specification. See [Privacy and telemetry](https://relatedb.ai/docs/reference/privacy-and-telemetry) in the Relate documentation for details.

## Background Process Management

`startRelate.sh` starts the Relate server (HTTP and Bolt) in the background and stores the process ID in `${DATA_DIRECTORY}/.relate.pid`. Logs are written to `${RUNTIME_DIRECTORY}/logs/relate.log`:

- **Starting**: `./startRelate.sh` returns immediately after backgrounding the process
- **Stopping**: `./stopRelate.sh` reads the PID file, sends SIGTERM, waits up to 5 seconds, then SIGKILL if needed
- **Status**: Check with `ps -p $(cat data/.relate.pid)` or `kill -0 $(cat data/.relate.pid)`
- **Logs**: `tail -f runtime/logs/relate.log`

## Network Protocols

The server exposes two network protocols:

| Protocol | URL | Use Case |
|----------|-----|----------|
| **HTTP (Query API v2)** | `http://127.0.0.1:7687` | Web browsers, REST clients, dashboard tools |
| **Bolt** | `bolt://127.0.0.1:7688` | Cypher clients (Python, JavaScript, .NET, Java), Neo4j drivers |

Both protocols run on the same process, communicating with the same database instance. Use HTTP for browser-based exploration and Bolt for programmatic queries and driver integrations.

## Architecture notes

Relate is downloaded as a **native binary** specific to your OS/architecture:

- **macOS ARM64** (`arm64`): `relate-darwin-arm64`
- **macOS Intel** (`x86_64`): `relate-darwin-amd64`
- **Linux ARM64** (`aarch64`): `relate-linux-arm64`
- **Linux Intel** (`x86_64`): `relate-linux-amd64`
- **Windows Intel** (`x86_64`): `relate-{version}-windows-x86_64.exe`

The installation directory structure:

```text
tools/
└── relate-{version}/
    └── relate              (or relate.exe on Windows)
```

The database and runtime directory structure:

```text
data/
├── relate-scip.db/         (created by import)
│   ├── manifest.json
│   ├── nodes/
│   ├── relationships/
│   └── wal/
├── .relate.pid             (created by startRelate.sh, removed by stopRelate.sh)
└── relate-*.db.auth-token  (created by import; contains username:password)

runtime/
└── logs/
    └── relate.log          (created by startRelate.sh; console output redirected here)
```

## Next steps

- Relate is in active development. New versions can be pulled via `RELATE_VERSION` environment variable.
- This domain currently handles installation, start/stop, and HTTP/Bolt server management. Future enhancements could include:
  - Configuration templates for database creation
  - Helper scripts for common operations (import, export, schema validation)
  - Integration examples with the analysis pipeline
