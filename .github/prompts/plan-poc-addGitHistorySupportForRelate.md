# Plan: Git History Import for Relate (PoC)

## Problem

The existing Relate PoC supports SCIP index import but not git history import. Git history
is imported into Neo4j via `domains/git-history/import/importGit.sh` using `LOAD CSV` Cypher
queries. For Relate we need a different approach.

## Key Findings

1. **Relate supports `LOAD CSV`** but enforces an **8 MiB per-file size limit** — too small for
   full git history CSVs of large projects like react-router.

2. **Relate has a first-party `git-to-graph` extension** that imports git history natively in
   one command. Schema:
   - `:Person {email, name}` —`AUTHORED`→ `:Commit {sha, subject, authored_at, files_changed}`
   - `:Commit` —`TOUCHED`→ `:File {path, name}`
   - `:File` —`CO_CHANGED {count}`→ `:File` (pre-computed co-change, idempotent MERGE)

3. **Schema differences from Neo4j git-history domain:**
   - Labels: `:Person`/`:Commit`/`:File` vs `:Git:Log:Author`/`:Git:Log:Commit`/`:Git:Log:File`
   - Relationships: `TOUCHED` vs `CONTAINS_CHANGED`, `CO_CHANGED` vs `CHANGED_TOGETHER_WITH`
   - Missing properties: `parent`, `changeType`, `repositoryPath`, `isManualCommit`, `isMergeCommit`,
     `timestamp_unix`, `message`, `updateCommitCount`
   - `CO_CHANGED` is pre-computed by git-to-graph vs Neo4j's post-import APOC computation

4. **APOC incompatibility**: existing `Add_CHANGED_TOGETHER_WITH_relationships_to_git_log_files.cypher`
   uses `apoc.coll.combinations()` — not available in Relate. The simplified bridge via `CO_CHANGED`
   avoids APOC entirely.

5. **git-to-graph is idempotent** (uses MERGE): re-running does not duplicate data.

## Approach

User selected: **git-to-graph extension + compatibility labels/properties**.

1. Install git-to-graph Relate extension (once per machine, `~/.config/relate/extensions/`)
2. Run `relate run git-to-graph <repo> -d <database>` per git repository under `source/`
3. Add compatibility Cypher queries via `executeQueryFunctions.sh` from `relate-management`

## Files to Create

### New domain: `domains/relate-git-import/`

| File | Purpose |
|------|---------|
| `importGitToRelate.sh` | Main script: extension install + run + enrichment |
| `queries/enrichment/Add_Git_Log_Commit_Labels.cypher` | `SET c:Git:Log:Commit, c.hash = c.sha` |
| `queries/enrichment/Add_Git_Log_Author_Labels.cypher` | `SET p:Git:Log:Author` |
| `queries/enrichment/Add_Git_Log_File_Labels.cypher` | `SET f:Git:Log:File, f.fileName = f.path` |
| `queries/enrichment/Add_CHANGED_TOGETHER_WITH_Relationships.cypher` | Bridge `CO_CHANGED` → `CHANGED_TOGETHER_WITH` |
| `README.md` | Schema comparison, limitations, stumbling stones |

### `importGitToRelate.sh` logic:
- Requires `RELATE_BIN`, `RELATE_DATABASE`
- Skips if `IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT=none`
- Skips if `source/` does not exist
- Installs `git-to-graph` extension if not already installed
- Loops over git repositories under `source/`, runs `relate run git-to-graph <repo> -d <db>`
- Sources `domains/relate-management/executeQueryFunctions.sh`, sets `GRAPH_DATABASE=Relate`
- Runs compatibility enrichment queries

## Files to Modify

| File | Change |
|------|--------|
| `domains/relate-management/analyzeWithRelateExperimental.sh` | Add Step 3.7: call `importGitToRelate.sh` when `source/` exists |

## Known Limitations / Stumbling Stones (PoC Value)

- Missing properties not available from git-to-graph: `parent`, `changeType`, `repositoryPath`,
  `isManualCommit`, `isMergeCommit`, `timestamp_unix`, `message`
- Merge commits are excluded by git-to-graph (by design)
- APOC functions (`apoc.coll.combinations`) not available in Relate
- Existing statistics queries (e.g., `List_pairwise_changed_files.cypher`) may use APOC or
  patterns requiring properties only the full CSV import provides

## Todos

1. Create domain directory structure `domains/relate-git-import/queries/enrichment/`
2. Create `importGitToRelate.sh`
3. Create `Add_Git_Log_Commit_Labels.cypher`
4. Create `Add_Git_Log_Author_Labels.cypher`
5. Create `Add_Git_Log_File_Labels.cypher`
6. Create `Add_CHANGED_TOGETHER_WITH_Relationships.cypher`
7. Create `README.md`
8. Modify `analyzeWithRelateExperimental.sh` (add git import step)
