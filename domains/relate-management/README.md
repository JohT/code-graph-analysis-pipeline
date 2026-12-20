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
6. Import git history (if `source/` directory present)
7. **Run analysis reports**: cyclic dependencies CSV, git history CSV, git history Python charts
8. Start HTTP and Bolt servers
9. Display connection credentials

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

## Architectural Decisions & Learnings (POC)

This section documents key decisions and findings from the POC that should inform the "real" implementation.

### Why Separate Domain (relate-management vs relate-scip-import)

**Decision:** Split responsibilities into two domains:
- `relate-management`: Installation, server lifecycle (start/stop), network protocols
- `relate-scip-import`: CSV import, enrichment, graph queries

**Rationale:**
- Mirrors the existing Neo4j split (neo4j-management vs scip-index-import)
- Enables independent evolution (e.g., adding new analyzers to relate-scip-import without touching server management)
- Clearer separation of concerns for future multi-database support

**Implication for "Real" Implementation:**
This pattern should scale to supporting N graph databases:
```
Database A Management ─┐
Database B Management ├─→ Shared SCIP Import Logic (or abstracted)
Database C Management ┘
```

### Query Execution Framework: The Core Abstraction Gap

**Problem:** The existing query execution framework (`scripts/executeQuery.sh`, `scripts/executeQueryFunctions.sh`) is tightly coupled to Neo4j's HTTP API:

```bash
execute_cypher "${query_file}" # → Neo4j HTTP API only
```

**What It Does (Neo4j-specific):**
1. Reads Cypher query file
2. Encodes as JSON for Neo4j HTTP API
3. POSTs to `http://localhost:${NEO4J_HTTP_PORT}/${NEO4J_HTTP_TRANSACTION_ENDPOINT}`
4. Authenticates with `NEO4J_INITIAL_PASSWORD`
5. Parses Neo4j's response JSON (`.results[0].data`)
6. Converts to CSV for shell scripting

**Why It Doesn't Work for Relate:**
- Relate's HTTP endpoint `/db/neo4j/query/v2/tx` exists but:
  - Response structure differs from Neo4j's (bookmarks, transaction metadata)
  - No direct `.results[0].data` equivalent
  - Different authentication flow (token-based vs password-based)
  
- Relate CLI (`relate query`) works but:
  - Requires database to be not locked by HTTP server
  - Different output format (not JSON by default)
  - Requires Relate binary in tools directory

**Current Workaround:** 
Created `enrichScipDataInRelate.sh` that:
- Uses Relate CLI directly for enrichment queries
- Stops the server before enrichment, starts after
- Parses CLI output manually

**Implication for "Real" Implementation:**

The core abstraction needed is a **Query Executor Framework**:

```bash
# Instead of:
execute_cypher query.cypher  # Neo4j only

# Should support:
execute_cypher --backend neo4j query.cypher
execute_cypher --backend relate query.cypher
execute_cypher --backend bolt query.cypher
```

**Proposed interface:**

```bash
# QueryExecutor interface (pseudo-code)
execute_cypher_on_backend() {
  local backend="${GRAPH_DATABASE_BACKEND:-neo4j}"  # neo4j, relate, bolt, etc.
  local query_file="${1}"
  
  case "${backend}" in
    neo4j)
      # Use existing executeQuery.sh (HTTP API)
      execute_cypher_neo4j_http "${query_file}"
      ;;
    relate)
      # Use Relate CLI
      execute_cypher_relate_cli "${query_file}"
      ;;
    bolt)
      # Use cypher-shell or driver (if available)
      execute_cypher_bolt "${query_file}"
      ;;
    *)
      echo "Unknown backend: ${backend}" >&2
      return 1
      ;;
  esac
}
```

**Implementation challenges:**
1. Response format varies (CSV vs JSON vs nested objects)
2. Authentication mechanisms differ (password vs token vs mTLS)
3. Some backends require server startup, others don't (CLI)
4. Error messages and exit codes vary
5. Query language may differ slightly (Cypher 25 vs 24 compatibility)

### Database Lifecycle: CLI vs Server Mode

**Finding:** Relate supports two fundamentally different access patterns:

| Pattern | Method | Pros | Cons | Use Case |
|---------|--------|------|------|----------|
| **CLI (embedded)** | `relate --database <path> <cypher>` | Direct, no server needed, transactional | Cannot run concurrent queries, slow for many small queries | Batch operations, scripts |
| **Server (HTTP/Bolt)** | `relate serve --database <path>` → HTTP:7687/Bolt:7688 | Concurrent clients, fast for interactive work | Server process overhead, must manage lifecycle | Web UI, dashboard, driver libraries |

**Current Implementation:**
- **Enrichment** uses CLI (pragmatic choice for POC)
- **Exploration** uses Server mode (via neo4j-browser)

**Tradeoff:**
- Enrichment runs with server stopped (avoid write conflicts)
- Exploration requires server running

**Implication for "Real" Implementation:**
1. **If enrichment should run with server online** (e.g., live pipeline):
   - Consider locking/serialization (Relate may support transactions)
   - Or batch queries into single session
   
2. **If enrichment should run with server offline** (current approach):
   - Document this limitation clearly
   - Consider compound operation: stop → enrich → start
   - Or use CLI-only for enrichment, deprecate server mode for it

3. **Future: Embedded API**:
   - Relate mentions an embedded API for in-process usage
   - If available, could eliminate server startup overhead for enrichment

### Telemetry Handling

**Decision:** Disable telemetry by default via `DO_NOT_TRACK=1` environment variable.

**Verification:** Checked against [Relate Privacy & Telemetry docs](https://relatedb.ai/docs/reference/privacy-and-telemetry) — confirmed this is the correct approach.

**Implication for "Real" Implementation:**
- Document telemetry defaults for other backends (Neo4j, etc.)
- Provide opt-out mechanism (environment variables or config file)
- Ensure CI/CD environments always disable telemetry

### File-Based Databases vs Server Model

**Key Difference from Neo4j:**
- **Neo4j**: Server-based (single process manages all databases)
- **Relate**: File-based (database = directory; server optional)

**Implications:**

| Aspect | Neo4j | Relate |
|--------|-------|--------|
| **Multiple Databases** | Shared server instance | Separate directories |
| **Isolation** | Server manages access control | Filesystem permissions |
| **Persistence** | Server state → disk | Direct file writes |
| **Backup** | Server backup API | Copy directory |
| **Versioning** | Schema versioning in server | Manifest.json per database |

**Directory Structure:**

```
# Neo4j (server model)
~/.neo4j/data/
├── databases/
│   ├── neo4j/
│   ├── analysis/
│   └── test/
└── transactions/

# Relate (file-based model)
./data/
├── relate-scip.db/        # First database
│   ├── manifest.json
│   ├── nodes/
│   └── relationships/
├── relate-compare.db/     # Second database (different directory)
│   ├── manifest.json
│   ├── nodes/
│   └── relationships/
```

**Implication for "Real" Implementation:**
- Adapt workspace assumptions from "single Neo4j instance" to "multiple file-based databases"
- Provide helpers for database management (copy, delete, merge)
- Consider workspace switching (similar to Neo4j role switching)

### Version Compatibility

**Testing:** POC developed against Relate 1.6.0 and verified with 1.7.0.

**Known compatibility:**
- ✅ Cypher 25 syntax (similar to Neo4j 5.x)
- ✅ Admin CSV import format (using Neo4j bulk loader conventions)
- ✅ Bolt protocol (compatible with neo4j-browser and neo4j drivers)
- ✅ HTTP API (basic queries, different response format)

**Potential issues for future versions:**
- Cypher syntax evolution (functions, operators)
- Admin CSV format changes
- Bolt protocol updates

**Implication for "Real" Implementation:**
- Pin Relate version in CI/CD (like Neo4j)
- Test enrichment queries against version changes
- Document minimum supported version

### Logging and Observability

**Current approach:**
- Logs redirected to `runtime/logs/relate.log` (file)
- No structured logging yet
- PID file for process management (`data/.relate.pid`)

**Challenges discovered:**
- Server startup log timing unpredictable
- No readiness probe (HTTP not ready until after server fully initialized)
- Logs mixed with stderr (make ordering unclear)

**Implication for "Real" Implementation:**
- Add health check endpoint (`GET /health` or similar)
- Implement structured logging (JSON events)
- Coordinate with existing logging framework (if any)

### Analysis Query Compatibility with Relate

**How queries were evaluated:** The existing analysis domains (`git-history`, `cyclic-dependencies`) execute Cypher queries via `scripts/executeQueryFunctions.sh` → Neo4j HTTP API. The same queries can run against Relate via the `domains/relate-management/executeQueryFunctions.sh` Relate-aware wrapper.

**git-to-graph schema vs CSV-imported schema (the gap):**

The existing git history queries were written for the CSV-imported git log schema (or the jQAssistant plugin schema), not for the [git-to-graph](https://github.com/relatiedb/git-to-graph) extension that imports into Relate. Key differences:

| Existing query expects | git-to-graph provides | Bridge |
|---|---|---|
| `:Git:Log:Commit` label | `:Commit` node | Added by existing `Add_Git_Log_Commit_Labels.cypher` |
| `:Git:Log:File` label | `:File` node | Added by existing `Add_Git_Log_File_Labels.cypher` |
| `:Git:Log:Author` label | `:Person` node | Added by existing `Add_Git_Log_Author_Labels.cypher` |
| `commit.hash` property | `commit.sha` | Added by existing `Add_Git_Log_Commit_Labels.cypher` |
| `commit.author` property | `(Person)-[:AUTHORED]->(Commit)` | Added by new `Add_Author_Property_to_Commits.cypher` |
| `commit.date` property | `commit.authored_at` (ISO 8601) | Added by new `Add_Date_Property_to_Commits.cypher` |
| `file.extension` property | derived from `file.name` | Added by new `Add_Extension_Property_to_Files.cypher` |
| `file.relativePath` property | requires `repoPath` parameter | Added by new `Add_Repository_And_Has_File_Relationships.cypher` |
| `file.updateCommitCount` | count of TOUCHED relationships | Added by new `Add_Update_Commit_Count_to_Files.cypher` |
| `CONTAINS_CHANGED` relationship | `TOUCHED` relationship | Added by new `Add_Contains_Changed_Relationships.cypher` |
| `CHANGED_TOGETHER_WITH` | `CO_CHANGED` pre-computed | Added by existing `Add_CHANGED_TOGETHER_WITH_Relationships.cypher` |
| `HAS_FILE` + `:Git:Repository` | not in git-to-graph | Added by new `Add_Repository_And_Has_File_Relationships.cypher` |
| `HAS_NEW_NAME` for renames | not in git-to-graph | Skipped (0-hop `*0..3` traversal returns self; transparent) |

**Analysis query compatibility matrix (after all enrichments):**

| Query file | Status | Notes |
|---|---|---|
| `List_git_files_with_commit_statistics_by_author_csv.cypher` | ✅ Works | `createdAt`/`lastModification` = 1970 (not in git-to-graph) |
| `List_git_files_that_were_changed_together_with_another_file_csv.cypher` | ✅ Works | `coChangeRate` accurate after `updateCommitCount` enrichment |
| `List_git_files_per_commit_distribution_csv.cypher` | ✅ Works | Full accuracy |
| `List_pairwise_changed_files.cypher` | ✅ Works | Requires `extension` enrichment |
| `List_pairwise_changed_files_with_dependencies.cypher` | ✅ Works | Returns empty if no File-level `DEPENDS_ON` exists |
| `List_pairwise_changed_files_top_selected_metric.cypher` | ✅ Works | Requires `extension` enrichment |
| `List_git_files_by_resolved_label_and_extension.cypher` | ✅ Works | `resolved` = always false (no `RESOLVES_TO` bridged) |
| `Words_for_git_author_Wordcloud_with_frequency_csv.cypher` | ✅ Works | Full accuracy |
| `List_git_file_directories_with_commit_statistics_csv.cypher` | ❌ Skipped | Uses `apoc.coll.toSet`, `apoc.coll.flatten`, `apoc.text.join` |
| `List_ambiguous_git_files.cypher` | ❌ Skipped | Requires `RESOLVES_TO` relationships (not bridged) |
| `List_unresolved_git_files.cypher` | ❌ Skipped | Requires `RESOLVES_TO` relationships (not bridged) |
| `Cyclic_Dependencies_for_SCIP_Module.cypher` | ✅ Works | No APOC/GDS; pure pattern matching |
| `Cyclic_Dependencies_Breakdown_for_SCIP_Module.cypher` | ✅ Works | No APOC/GDS |
| `Cyclic_Dependencies_Breakdown_Backward_Only_for_SCIP_Module.cypher` | ✅ Works | No APOC/GDS |
| `Cyclic_Dependencies_for_SCIP_Directory.cypher` | ✅ Works | No APOC/GDS |
| `Cyclic_Dependencies_Breakdown_for_SCIP_Directory.cypher` | ✅ Works | No APOC/GDS |
| `Cyclic_Dependencies_Breakdown_Backward_Only_for_SCIP_Directory.cypher` | ✅ Works | No APOC/GDS |
| `Cyclic_Dependencies_between_SCIP_Artifacts_as_unwinded_List.cypher` | ✅ Works | No APOC/GDS |
| SCC (Strongly Connected Components) | ❌ Skipped | Requires GDS (`gds.scc`) — not in Relate |

### Enrichment-First Design for Query Compatibility

**Key insight:** When a query uses a property or relationship that isn't available from the import tool (here: git-to-graph), **the right fix is an enrichment query that adds the missing data**, not a rewritten analysis query. Benefits:

1. **Analysis queries stay unchanged** — no forks to maintain
2. **Enrichments are explicit documentation** — the gap between schemas is captured as named Cypher files
3. **Incremental bridging** — each enrichment can be added independently as needed

**How this was applied:** The 6 new enrichment queries in `domains/relate-git-import/queries/enrichment/` bridge the gap between git-to-graph's native schema and the CSV-imported schema expected by the existing analysis queries. Zero new Cypher query files were needed in the analysis domains.

### SCRIPTS_DIR Conflict: Why Existing Domain Scripts Can't Be Sourced Directly

**Problem:** The existing `gitHistoryCsv.sh` and similar domain scripts source both their query execution functions AND utility functions through `SCRIPTS_DIR`:

```bash
# In gitHistoryCsv.sh
SCRIPTS_DIR=${SCRIPTS_DIR:-"${GIT_HISTORY_SCRIPT_DIR}/../../scripts"}
source "${SCRIPTS_DIR}/executeQueryFunctions.sh"       # query execution
source "${SCRIPTS_DIR}/cleanupAfterReportGeneration.sh"  # utility
```

**To use Relate**, `executeQueryFunctions.sh` must be sourced from `domains/relate-management/` (not `scripts/`). But overriding `SCRIPTS_DIR` to `domains/relate-management/` breaks the cleanup function lookup (`cleanupAfterReportGeneration.sh` only exists in `scripts/`).

**Solution:** New thin Relate-specific domain scripts that:
1. Source `domains/relate-management/executeQueryFunctions.sh` **directly** (not via `SCRIPTS_DIR`)
2. Source `scripts/cleanupAfterReportGeneration.sh` **directly** using `REPOSITORY_ROOT`

This avoids the `SCRIPTS_DIR` conflict entirely. The `domains/relate-management/executeQueryFunctions.sh` auto-detects its own `SCRIPTS_DIR = domains/relate-management` via `${BASH_SOURCE[0]}`, so it correctly finds `detectRelateConfiguration.sh`.

### Known Data Quality Gaps (Documented Limitations)

These gaps are known and accepted for the PoC. They should be addressed in a production implementation:

| Property/relationship | Gap | Impact |
|---|---|---|
| `file.createdAtEpoch` | Not in git-to-graph | `lastCreationDate` and `daysSinceLastCreation` default to 1970-01-01 |
| `file.lastModificationAtEpoch` | Not in git-to-graph | `lastModificationDate` and `daysSinceLastModification` default to 1970-01-01 |
| `file.deletedAt` | Not in git-to-graph | All files treated as active (not deleted) |
| `RESOLVES_TO` relationship | Not bridged to SCIP | `resolved` always `false` in resolved-label query; ambiguous/unresolved queries return empty |
| `CHANGED_TOGETHER_WITH` metrics | Only `updateCommitCount` bridged | `confidence`, `support`, `lift`, `Jaccard` are null in pairwise queries |
| `changeType` on TOUCHED/CONTAINS_CHANGED | Not in git-to-graph | Cannot distinguish add/modify/delete/rename |

## Bridging to Real Implementation

### Quick Reference: POC-to-Production Checklist

- [ ] **Abstract Query Executor**: Support `execute_cypher --backend <name>`
- [ ] **Idempotency Tracking**: Record which enrichment stages completed
- [ ] **Error Handling**: Better diagnostics (which query failed, why)
- [ ] **Testing**: Unit tests for enrichment queries
- [ ] **Documentation**: Graph schema documentation per backend
- [ ] **Performance**: Baseline query times, optimization targets
- [ ] **Multi-database Support**: Enable N concurrent databases
- [ ] **Cypher Compatibility Matrix**: Document version compatibility per backend
- [ ] **Enrichment completeness**: Bridge remaining gaps (`createdAtEpoch`, `lastModificationAtEpoch`, `RESOLVES_TO`, `changeType`)

### Key Decisions Needed Before Production

1. **CLI vs HTTP for queries:** Keep CLI-based CLI for Relate or add HTTP support?
2. **Server lifecycle:** Always-on server, or on-demand startup for each operation?
3. **Query versioning:** How to manage Cypher query evolution across versions?
4. **Multi-backend:** Support Neo4j + Relate in parallel, or fork implementations?
5. **Enrichment scope:** Which enrichment queries are truly backend-agnostic?
6. **APOC replacements:** Replace APOC functions in directory stats query with Cypher 25 equivalents?
7. **RESOLVES_TO bridging:** Automatically match git files to SCIP files by path for resolved/unresolved reporting?

## See Also

- [domains/relate-scip-import/README.md](../relate-scip-import/README.md) — Import and enrichment architecture
- [domains/relate-scip-import/enrichScipDataInRelate.sh](../relate-scip-import/enrichScipDataInRelate.sh) — Implementation reference (CLI-based)
- [scripts/executeQueryFunctions.sh](../../scripts/executeQueryFunctions.sh) — Existing Neo4j query executor (to abstract)
- [domains/relate-cyclic-dependencies/relateCyclicDependenciesCsv.sh](../relate-cyclic-dependencies/relateCyclicDependenciesCsv.sh) — PoC cyclic dependency analysis
- [domains/relate-git-history/relateGitHistoryCsv.sh](../relate-git-history/relateGitHistoryCsv.sh) — PoC git history analysis
