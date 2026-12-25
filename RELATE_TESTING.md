# Relate Testing

Documents test results, known schema differences, unsupported features, and workarounds
when running this pipeline against a [Relate](https://relatedb.ai) graph database.

## Overview

Relate is a lightweight, file-based graph database with Cypher compatibility. Most queries
run unchanged on both Neo4j and Relate. Features requiring Neo4j Graph Data Science (GDS)
or APOC plugins are not available on Relate and are skipped with a warning.

## Running with Relate

```bash
# From an analysis workspace (e.g. temp/my-project)
# Prerequisite: indices/*.scip.json files must exist

# Full analysis
../../scripts/analysis/analyze.sh --graph-database Relate

# Single domain
../../scripts/analysis/analyze.sh --graph-database Relate --domain cyclic-dependencies --report Csv --keep-running
```

## Domains: Support Matrix

| Domain | Support | Notes |
| ------ | ------- | ----- |
| `cyclic-dependencies` | Partial | Basic cyclic dependency queries run. SCC (Strongly Connected Components) skipped (requires GDS). |
| `git-history` | Partial | Most queries run after enrichment. Directory stats skipped (requires APOC). |
| `external-dependencies` | Partial | Most queries run. Some APOC-dependent queries skipped (second-level, combinations, top-N). |
| `overview` | Partial | Most queries run. `Dependency_node_labels` skipped (requires APOC). |
| `internal-dependencies` | Partial | GDS-dependent sections (projections, SCC, topological sort) skipped. Basic dependency queries may run. |
| `scip-index-import` | Full (cross-file only) | Admin CSV import via `relate import`. Kind-based mode is not supported. |
| `java` | Skipped | Requires jQAssistant (not supported by Relate). Auto-excluded. |
| `anomaly-detection` | Skipped | Requires GDS. Auto-excluded. |
| `archetypes` | Skipped | Requires GDS. Auto-excluded. |
| `graph-algorithms` | Skipped | Requires GDS. Auto-excluded. |
| `node-embeddings` | Skipped | Requires GDS. Auto-excluded. |
| `relate-management` | Full | Management domain for Relate binary and server lifecycle. |

## Git History: Known Data Gaps

The `git-to-graph` Relate extension imports git history natively. Its schema differs from
the CSV-based import used by Neo4j. Enrichment queries bridge most differences, but some
properties remain unavailable.

### Properties NOT Available from git-to-graph

| Scope | Missing Properties |
| ----- | ------------------ |
| `:Commit` | `parent`, `message`, `timestamp_unix`, `isManualCommit`, `isMergeCommit` |
| `:File` | `deletedAt`, `createdAtEpoch` (note: `createdAtDate` IS available) |
| `TOUCHED`/`CONTAINS_CHANGED` | `changeType` (Added/Modified/Deleted/Renamed/Copied) |
| `CHANGED_TOGETHER_WITH` | `updateCommitMinConfidence`, `updateCommitSupport`, `updateCommitLift`, `updateCommitJaccardSimilarity` |

### Behavioral Differences

- **Merge commits excluded**: `git-to-graph` excludes merge commits by design. Commit counts
  differ from the full CSV import. Queries that filter by `NOT git_commit.isMergeCommit`
  implicitly assume merge commits are present in the data.
- **Date properties**: `createdAtDate` and `lastModificationAtDate` are set correctly from
  commit dates. The epoch-based properties (`createdAtEpoch`, `lastModificationAtEpoch`) are
  not available; queries relying on epoch math may show incorrect values (1970-01-01).
- **LOAD CSV file size limit**: Relate enforces an 8 MiB per-file limit on LOAD CSV. Direct
  import of large git log CSV files is not viable. The `git-to-graph` extension avoids this
  limitation by importing directly from the git repository.

## SCIP Import: Known Differences

- **cross-file mode only**: Relate only supports `SCIP_IMPORT_MODE=cross-file`. The deprecated
  kind-based mode fails fast with an error.
- **Artifact node matching**: Relate uses `packageId` + `packageManager` to match artifacts
  (instead of the Neo4j fqn/module+version approach). This results in identical data
  for typical analyses.
- **fileName property**: The `fileName` property is set by an enrichment query after import
  (Relate variant of `Set_SCIP_File_Name_Properties.cypher`).

## Unsupported Features

| Feature | Reason | Workaround |
| ------- | ------ | ---------- |
| GDS algorithms (SCC, WCC, Leiden) | Not available in Relate | Sections skipped automatically |
| APOC functions | Not available in Relate | Affected queries skipped with warning |
| jQAssistant scanning | Requires Neo4j | Use SCIP-based analysis instead |
| Neo4j admin import (pre-start) | Neo4j-specific | Relate uses its own admin import |
| `cypher-shell` | Neo4j-specific | Relate uses `relate query` CLI |
| Bolt/HTTP query API | Only needed for --explore mode | Server started via `startRelate.sh` |

## Test Verification

Verification uses the `react-router` TypeScript project as a reference test case
(same project used in `internal-scip-index-code-example` CI workflow).

Expected Relate analysis output (reference: PoC branch `experiment/try-out-relate`):
- SCIP import: 400+ File nodes, 30+ Module nodes, 30+ Artifact nodes
- Git import: 200+ Commit nodes, 100+ File:Git nodes, CO_CHANGED relationships
- Cyclic dependencies: Module, Directory, Artifact cyclic dependency CSVs generated
- Git history: Commit statistics, pairwise changed files, co-change CSVs generated

## CI Workflow

Relate is tested in the `internal-scip-relate-code-example` workflow. It runs the same
`react-router` SCIP + git example as the Neo4j workflow but with `--graph-database Relate`.

Compare output with the Neo4j workflow (`internal-scip-index-code-example`) to verify
data schema equivalence.
