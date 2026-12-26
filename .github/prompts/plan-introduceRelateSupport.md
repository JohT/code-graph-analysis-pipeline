# Plan: Relate Graph Database Integration

## Problem

Add Relate Graph Database support to the existing pipeline. Neo4j remains the default. Users
opt into Relate via `--graph-database Relate` on `analyze.sh`. Existing Neo4j workflows
must remain unchanged.

## Approach

- `GRAPH_DATABASE` env var (default: `Neo4j`) gates all Relate-specific branches
- Modify `scripts/executeQueryFunctions.sh` directly — all domain scripts get Relate routing
  transparently via the same `source` they already have
- Create `domains/relate-management/` as a new domain (like `neo4j-management/`)
- Extend existing domains with conditional `GRAPH_DATABASE=Relate` branches; no domain
  duplicates
- No auto-detection: `GRAPH_DATABASE` is set only by `--graph-database` CLI option
- Relate requires SCIP indices — error out clearly if `GRAPH_DATABASE=Relate` and no
  `indices/*.scip.json` exist

## Key Design Decisions

| Decision | Choice |
|----------|--------|
| `executeQueryFunctions.sh` strategy | Modify `scripts/executeQueryFunctions.sh` directly (Option A) |
| Relate + no SCIP indices | Error out with clear message (Option B) |
| GDS/APOC graceful degradation | Check `GRAPH_DATABASE=Relate` directly (Option A) |
| Auto-detection | None — explicit `GRAPH_DATABASE` only |
| `detectRelateConfiguration.sh` | Not needed — env vars propagated explicitly |

## Phases and Todos

### Phase 1: `domains/relate-management/` (new domain)

Port from PoC with minor cleanup. No behavior changes to existing code.

| Todo | File | Action |
|------|------|--------|
| `relate-management-setup` | `domains/relate-management/setupRelate.sh` | Port from PoC; download/install Relate binary; export `RELATE_BIN` |
| `relate-management-start` | `domains/relate-management/startRelate.sh` | Port from PoC; start HTTP+Bolt server; write PID file (--explore mode only) |
| `relate-management-stop` | `domains/relate-management/stopRelate.sh` | Port from PoC; graceful stop by PID |
| `relate-management-readme` | `domains/relate-management/README.md` | Adapt from PoC README |

### Phase 2: Core Query Execution

| Todo | File | Action |
|------|------|--------|
| `executeQueryFunctions-relate` | `scripts/executeQueryFunctions.sh` | Add Relate execution functions from PoC. Route `execute_cypher*` via `GRAPH_DATABASE`. No auto-detection. |

Relate functions to add:
- `_execute_cypher_relate` — runs `relate query -d $RELATE_DATABASE --csv --max-rows 0`
- `_execute_cypher_relate_summarized`
- `_execute_cypher_relate_expect_results`
- `_execute_cypher_relate_number_of_lines_in_result`
- `_execute_cypher_relate_queries_until_results`
- Route `execute_cypher`, `execute_cypher_summarized`, `execute_cypher_expect_results`,
  `execute_cypher_queries_until_results`, `execute_cypher_number_of_lines_in_result`

### Phase 3: `scripts/analysis/analyze.sh` Integration

| Todo | File | Action |
|------|------|--------|
| `analyze-graph-database-option` | `scripts/analysis/analyze.sh` | Add `--graph-database` option |
| `prepareAnalysis-relate` | `scripts/prepareAnalysis.sh` | Skip `NEO4J_INITIAL_PASSWORD` check when `GRAPH_DATABASE=Relate` |
| `checkCompatibility-relate` | `scripts/checkCompatibility.sh` | Add optional `relate` binary check |

`analyze.sh` changes when `GRAPH_DATABASE=Relate`:
- Skip Neo4j setup/prestart admin import/start/stop
- Run `setupRelate.sh` instead
- Skip jQAssistant setup with warning; set `SKIP_JQASSISTANT=true`
- Auto-set `IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT=relate-git-to-graph` unless overridden
- Auto-add to `ANALYSIS_DOMAINS_TO_SKIP`: `java`, `anomaly-detection`, `archetypes`,
  `graph-algorithms`, `node-embeddings`
- Error if no `indices/*.scip.json` (Relate requires SCIP indices)
- For `--explore`: start Relate server via `startRelate.sh`; stop via `stopRelate.sh`

Export `GRAPH_DATABASE` for all downstream scripts.

### Phase 4: SCIP Import for Relate

| Todo | File | Action |
|------|------|--------|
| `scip-import-relate-script` | `domains/scip-index-import/importScipIndexToRelate.sh` | Port from PoC; run `relate import --nodes/--edges`; create `RELATE_DATABASE`; export it |
| `scip-enrichment-relate-queries` | `domains/scip-index-import/queries/enrichment/relate/` | 3 Relate-specific enrichment Cypher queries from PoC |
| `scip-import-relate-route` | `domains/scip-index-import/importScipIndexData.sh` | When `GRAPH_DATABASE=Relate`: validate `SCIP_IMPORT_MODE=cross-file`, then source `importScipIndexToRelate.sh` |

**Important:** Relate only supports `SCIP_IMPORT_MODE=cross-file`. The deprecated kind-based mode
is not available for Relate. `importScipIndexToRelate.sh` and the routing in `importScipIndexData.sh`
must both fail fast with a clear error if `SCIP_IMPORT_MODE` is not `cross-file`.

Relate-specific enrichment queries (in `queries/enrichment/relate/`):
- `Create_SCIP_Artifact_Nodes.cypher` — Relate variant (matches by `packageId+packageManager`)
- `Link_SCIP_Artifact_CONTAINS_SCIP_Module.cypher` — Relate variant
- `Set_SCIP_File_Name_Properties.cypher` — set `fileName` on File nodes

Enrichment flow for Relate (in `importScipIndexToRelate.sh`):
1. Guard: fail if `SCIP_IMPORT_MODE != cross-file`
2. Run `relate import` to create database
3. Apply kind-specific labels (reuse shared cross-file enrichment queries)
4. Create structural nodes: File, Module (shared), Artifact (Relate variant)
5. Create structural relationships (mostly shared, Artifact link uses Relate variant)
6. Enrich nodes with computed properties (shared queries)

### Phase 5: Git History Import for Relate

| Todo | File | Action |
|------|------|--------|
| `git-import-relate-script` | `domains/git-history/import/importGitToRelate.sh` | Port from PoC; install git-to-graph extension; run per repo; apply enrichment queries |
| `git-enrichment-relate-queries` | `domains/git-history/queries/enrichment/relate/` | 11 enrichment queries from PoC |
| `git-import-relate-value` | `domains/git-history/import/importGit.sh` + `importGitIfChanged.sh` | Add `relate-git-to-graph` as valid value; error if used without Relate; route to `importGitToRelate.sh` |

New query directories for Relate:
- `domains/git-history/queries/enrichment/relate/` — 11 enrichment queries from PoC
- `domains/git-history/queries/indexing/` — 3 index creation queries from PoC

Enrichment steps in `importGitToRelate.sh`:
1. Add `:Git:Log:Commit` label + `hash`=`sha` alias
2. Add `:Git:Log:Author` label to `:Person`
3. Add `:Git:Log:File` label + `fileName`=`path` alias
4. Create `CHANGED_TOGETHER_WITH` from `CO_CHANGED`
5. Add `extension` property to files
6. Add `author` property to commits (from `:Person`)
7. Add `date` property to commits (from `authored_at`)
8. Add `createdAtDate`/`lastModificationAtDate`/`maxCommitSha` to files
9. Create `CONTAINS_CHANGED` from `TOUCHED`
10. Count `updateCommitCount` per file
11. Create `Repository` nodes + `HAS_FILE` relationships per repository (parametrized)
12. Create performance indexes

`importGitIfChanged.sh` routing (preserves full change detection for Relate too):
```bash
# ... existing: skip if none, skip if no source/, change detection ...
if ! is_source_change_detected; then
    echo "importGitIfChanged: Source directory unchanged. Git import skipped."
    return 0
fi
if ${dry_run}; then ...
fi

# Route to database-specific import
if [ "${GRAPH_DATABASE:-Neo4j}" = "Relate" ]; then
    source "${GIT_HISTORY_IMPORT_DIR}/importGitToRelate.sh"
else
    source "${GIT_HISTORY_IMPORT_DIR}/importGit.sh"
fi

write_git_import_change_detection_hash
```

Both Neo4j and Relate use the same SHA-based change detection — the import is skipped when
`source/` has not changed since the last successful import.

`importGit.sh` guard:
```bash
if [ "${IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT}" = "relate-git-to-graph" ]; then
    logError "relate-git-to-graph requires GRAPH_DATABASE=Relate"
    exit 1
fi
```

### Phase 6: Analysis Domain Graceful Degradation

| Todo | File | Action |
|------|------|--------|
| `cyclic-dependencies-relate` | `domains/cyclic-dependencies/cyclicDependenciesCsv.sh` | Skip GDS sections (projection + SCC) when `GRAPH_DATABASE=Relate` |
| `git-history-relate` | `domains/git-history/gitHistoryCsv.sh` | Add `relate-git-to-graph` as valid mode; skip APOC-dependent queries (directory stats) when Relate |
| `other-domains-relate` | `internal-dependencies`, `external-dependencies`, `overview` | Review and add `GRAPH_DATABASE=Relate` guards where GDS projections are used |

Pattern for all domains:
```bash
if [ "${GRAPH_DATABASE:-Neo4j}" = "Relate" ]; then
    echo "<domain>: Skipping GDS projection (not supported with Relate)"
else
    createDirectedDependencyProjection ...
    runStronglyConnectedComponents ...
fi
```

### Phase 7: Documentation

| Todo | File | Action |
|------|------|--------|
| `relate-testing-doc` | `RELATE_TESTING.md` | Test results, schema differences, unsupported features, workarounds |
| `readme-relate` | `README.md` | Add Relate to tools list |

### Phase 8: CI/CD

| Todo | File | Action |
|------|------|--------|
| `relate-ci-workflow` | `.github/workflows/internal-scip-relate-code-example.yml` | New workflow; reuse react-router SCIP+git example; run with `--graph-database Relate` |

## Environment Variables

New variables exported by this integration:

| Variable | Set By | Description |
|----------|--------|-------------|
| `GRAPH_DATABASE` | `analyze.sh` (`--graph-database`) | `Neo4j` (default) or `Relate` |
| `RELATE_BIN` | `setupRelate.sh` | Path to Relate binary |
| `RELATE_DATABASE` | `importScipIndexToRelate.sh` | Path to Relate database directory |
| `RELATE_VERSION` | `setupRelate.sh` | Relate version (default: `1.7.0`) |
| `RELATE_HTTP_HOST` | `startRelate.sh` | HTTP host (default: `127.0.0.1`) |
| `RELATE_HTTP_PORT` | `startRelate.sh` | HTTP port (default: `7687`) |
| `RELATE_BOLT_PORT` | `startRelate.sh` | Bolt port (default: `7688`) |

## Known Gaps (Not Blocking, Document in RELATE_TESTING.md)

- `createdAtDate`/`lastModificationAtDate` on files will default to `1970-01-01` (epoch 0 from missing `createdAtEpoch`/`lastModificationAtEpoch`)
- Merge commits excluded by git-to-graph (by design)
- `changeType` (A/M/D/R/C) not bridged on `CONTAINS_CHANGED`/`TOUCHED`
- `CHANGED_TOGETHER_WITH` statistical metrics not bridged (confidence, support, Jaccard)
- Directory stats Cypher queries using APOC skipped
- SCC/GDS projections skipped (all SCC-based reports unavailable)
- `RESOLVES_TO` relationship not bridged (resolved/unresolved file queries always return empty)
- jQAssistant not supported with Relate (warning + skip)

## Non-Goals (Out of Scope)

- Domains `anomaly-detection`, `archetypes`, `graph-algorithms`, `node-embeddings` (GDS only)
- Any git import method other than `relate-git-to-graph` for Relate
- Relate without SCIP indices (git-only mode)
