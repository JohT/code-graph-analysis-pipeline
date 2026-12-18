# relate-git-import

Imports git history into a [Relate](https://relatedb.ai) database using the first-party
[`git-to-graph`](https://relatedb.ai/docs/guides/extensions/git-to-graph.md) extension.
Adds compatibility labels and properties so existing git-history analysis Cypher queries
can be partially reused.

Part of the Relate proof-of-concept (PoC). See [`domains/relate-management/`](../relate-management/).

## Overview

The main script `importGitToRelate.sh` does the following:

1. Installs the `git-to-graph` Relate extension (once per machine, stored globally in
   `~/.config/relate/extensions/`).
2. Runs `relate run git-to-graph <repository> -d <database>` for each git repository
   found under `source/`.
3. Adds compatibility labels and property aliases via Cypher queries.
4. Creates `CHANGED_TOGETHER_WITH` relationships from the pre-computed `CO_CHANGED`
   relationships that `git-to-graph` already provides.

## Usage

Run from the analysis workspace directory (for example `temp/react-router-relate-latest/`).
Called automatically by [`analyzeWithRelateExperimental.sh`](../relate-management/analyzeWithRelateExperimental.sh)
when a `source/` directory is present.

Manual invocation (requires Relate setup done first via `setupRelate.sh`):

```bash
RELATE_BIN="./tools/relate-1.7.0/relate" \
RELATE_DATABASE="./data/relate-scip.db" \
  ../../domains/relate-git-import/importGitToRelate.sh
```

To skip git import:

```bash
IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT=none \
  ../../domains/relate-git-import/importGitToRelate.sh
```

## Environment Variables

| Variable | Default | Description |
| -------- | ------- | ----------- |
| `RELATE_BIN` | (required) | Path to the `relate` binary |
| `RELATE_DATABASE` | (required) | Path to the Relate database directory |
| `SOURCE_DIRECTORY` | `source` | Directory containing git repositories |
| `IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT` | `full` | Set to `none` to skip import |

## Native Graph Schema (git-to-graph)

The `git-to-graph` extension creates the following graph:

```
(:Person {email, name}) -[:AUTHORED]-> (:Commit {sha, subject, authored_at, files_changed})
(:Commit)               -[:TOUCHED]->  (:File {path, name})
(:File)                 -[:CO_CHANGED {count}]-> (:File)
```

Properties:

| Node | Properties |
| ---- | ---------- |
| `:Person` | `email` (unique key, lowercased), `name` (from most recent imported commit) |
| `:Commit` | `sha` (unique key), `subject`, `authored_at` (datetime), `files_changed` |
| `:File` | `path` (unique key, includes repository directory prefix), `name` (filename only) |

Relationship `CO_CHANGED {count}`: directional (alphabetically smaller `path` to larger),
`count` is the number of commits that changed both files.

Merge commits are excluded by `git-to-graph` by design. Only `HEAD`'s history is imported.

## Compatibility Layer

After import, compatibility labels and property aliases are added so existing
`domains/git-history/` analysis queries can be partially reused:

| git-to-graph | Added by compatibility queries |
| ------------ | ------------------------------ |
| `:Commit` | `:Git:Log:Commit` label, `hash` = `sha` |
| `:Person` | `:Git:Log:Author` label |
| `:File` | `:Git:Log:File` label, `fileName` = `path` |
| `CO_CHANGED {count}` | `CHANGED_TOGETHER_WITH {updateCommitCount}` |

## Known Limitations (Stumbling Stones)

These are the gaps between the git-to-graph schema and the full Neo4j CSV import schema.
They are the key findings for a future deeper integration strategy.

### Missing Properties

Properties that only the full `git log` CSV import provides and that cannot be derived
from `git-to-graph` output:

| Scope | Missing Properties |
| ----- | ------------------ |
| `:Commit` | `parent`, `message`, `timestamp_unix`, `isManualCommit`, `isMergeCommit` |
| `:File` | `repositoryPath`, `deletedAt`, `createdAtEpoch`, `updateCommitCount` |
| `TOUCHED` / `CONTAINS_CHANGED` | `changeType` (Added/Modified/Deleted/Renamed/Copied) |
| `CHANGED_TOGETHER_WITH` | `updateCommitMinConfidence`, `updateCommitSupport`, `updateCommitLift`, `updateCommitJaccardSimilarity` |

### APOC Incompatibility

The existing `Add_CHANGED_TOGETHER_WITH_relationships_to_git_log_files.cypher` uses
`apoc.coll.combinations()`, which is not available in Relate. The simplified bridge
query in this domain uses the pre-computed `CO_CHANGED` from `git-to-graph` instead,
which is both simpler and avoids APOC.

### Merge Commits Excluded

`git-to-graph` excludes merge commits by design. This means commit counts differ from
the full CSV import. Statistics queries that filter by `NOT git_commit.isMergeCommit`
implicitly assume merge commits are present in the data.

### LOAD CSV File Size Limit

Relate enforces an 8 MiB per-file limit on `LOAD CSV`. Direct LOAD CSV-based import of
git log CSVs is not viable for large repositories. This is why the `git-to-graph`
extension approach is used instead.

## Cypher Queries

Located in `queries/enrichment/`:

| File | Description |
| ---- | ----------- |
| `Add_Git_Log_Commit_Labels.cypher` | Adds `:Git:Log:Commit` label and `hash` alias to `:Commit` nodes |
| `Add_Git_Log_Author_Labels.cypher` | Adds `:Git:Log:Author` label to `:Person` nodes |
| `Add_Git_Log_File_Labels.cypher` | Adds `:Git:Log:File` label and `fileName` alias to `:File` nodes |
| `Add_CHANGED_TOGETHER_WITH_Relationships.cypher` | Creates `CHANGED_TOGETHER_WITH` from `CO_CHANGED` |
