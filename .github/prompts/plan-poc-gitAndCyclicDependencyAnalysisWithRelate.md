# Plan: Relate PoC — Git History & Cyclic Dependency Analysis (v2)

## Problem

`analyzeWithRelateExperimental.sh` currently only imports data (SCIP, git history) and starts the server. It does not run any analysis. The goal is to extend it to generate CSV and Python chart reports, mirroring `gitHistoryCsv`, `gitHistoryPython`, and `cyclicDependenciesCsv` — without touching those existing domains.

## Key Findings from Database Exploration

**Relate database schema (git-to-graph)**:
- Commits: `authored_at`, `sha` (→ `hash` via enrichment), no `author`/`date` properties
- Files: `name`, `path` (→ `fileName` via enrichment), no `extension`/`relativePath`/`updateCommitCount` properties
- Relationships: `TOUCHED` (commit→file), `AUTHORED` (person→commit), `CO_CHANGED` (→ `CHANGED_TOGETHER_WITH`)
- No `CONTAINS_CHANGED`, `HAS_FILE`, `HAS_NEW_NAME` relationships; no Repository node

**What works without any changes**:
- All 7 SCIP cyclic dependency queries (Module, Directory, Artifact) — no APOC/GDS
- `Words_for_git_author_Wordcloud_with_frequency_csv.cypher` — uses `:AUTHORED` ✅
- `List_pairwise_changed_files_with_dependencies.cypher` — uses `elementId()`, not `extension`

**What can work via enrichments in `relate-git-import`** (no new Cypher queries for analysis needed):
- `extension` on File → enables pairwise and top-metric queries
- `author` + `date` on Commit → enables all commit-statistics queries
- `CONTAINS_CHANGED` alias for `TOUCHED` → enables all commit-to-file queries
- `HAS_FILE` + Repository node + `relativePath` on File → enables all file-statistics queries
- `updateCommitCount` on File → enables co-change rate in changed-together query

**What to skip** (APOC / GDS — cannot be fixed by enrichment):
- SCC Strongly Connected Components (GDS not in Relate)
- Directory commit statistics (uses `apoc.coll.toSet`, `apoc.coll.flatten`, `apoc.text.join`)
- Ambiguous/unresolved git files (need `RESOLVES_TO` relationship which is not set up)

## Approach

Create two new minimal PoC domains that source `domains/relate-management/executeQueryFunctions.sh` for Relate execution. Add 6 enrichment steps to the existing `relate-git-import` domain so all compatible existing analysis queries work without modification — **no new Cypher query files needed in the analysis domains**.

## Todos

1. **Adding git enrichment properties and relationships** (`enrich-git-import`)
   - 6 new Cypher files in `domains/relate-git-import/queries/enrichment/`:
     - `Add_Extension_Property_to_Files.cypher` — `reverse(split(reverse(f.name), '.')[0])`
     - `Add_Author_Property_to_Commits.cypher` — `c.author = p.name` from AUTHORED Person
     - `Add_Date_Property_to_Commits.cypher` — `c.date = date(datetime(c.authored_at))`
     - `Add_Contains_Changed_Relationships.cypher` — MERGE CONTAINS_CHANGED from TOUCHED
     - `Add_Repository_And_Has_File_Relationships.cypher` — Repository node + HAS_FILE + relativePath (uses `$repoPath`, `$repoName` params)
     - `Add_Update_Commit_Count_to_Files.cypher` — count of TOUCHED per file → `updateCommitCount`
   - Update `importGitToRelate.sh` Step 5: call these after existing enrichment
     - Steps 1–4 (extension, author, date, CONTAINS_CHANGED, updateCommitCount): no params
     - Step 5 for per-repository enrichment: pass `repoPath` + `repoName` for each imported repository

2. **Creating relate-cyclic-dependencies domain** (`relate-cyclic-domain`, depends on 1)
   - `domains/relate-cyclic-dependencies/relateCyclicDependenciesCsv.sh`
   - Sources `domains/relate-management/executeQueryFunctions.sh`
   - Runs 7 existing SCIP queries from `domains/cyclic-dependencies/queries/`
   - Skips SCC / `createDirectedDependencyProjection` entirely

3. **Creating relate-git-history domain scripts** (`relate-git-history-domain`, depends on 1)
   - `domains/relate-git-history/relateGitHistoryCsv.sh`
     - Sources `domains/relate-management/executeQueryFunctions.sh`
     - Runs compatible `_csv` queries from `domains/git-history/queries/statistics/`:
       - `List_git_files_with_commit_statistics_by_author_csv.cypher` (dates partially null: createdAt/lastModification will be 1970)
       - `List_git_files_that_were_changed_together_with_another_file_csv.cypher`
       - `List_git_files_per_commit_distribution_csv.cypher`
       - `List_pairwise_changed_files.cypher` + `_with_dependencies` + `_top_selected_metric` ×4
       - `List_git_files_by_resolved_label_and_extension.cypher` (resolved always false)
       - `Words_for_git_author_Wordcloud_with_frequency_csv.cypher`
     - Skips: directory stats (APOC), ambiguous/unresolved (RESOLVES_TO)
   - `domains/relate-git-history/relateGitHistoryPython.sh`
     - Thin wrapper: runs `relateGitHistoryCsv.sh` if CSV missing, then existing `gitHistoryCharts.py`

4. **Updating `analyzeWithRelateExperimental.sh`** (`update-analyze-script`, depends on 2+3)
   - After step 3.7 (git import), add:
     - Step 4: `relateCyclicDependenciesCsv.sh`
     - Step 5: `relateGitHistoryCsv.sh`
     - Step 6: `relateGitHistoryPython.sh`
   - Move server start to Step 7
   - Pass `RELATE_BIN`, `RELATE_DATABASE`, `REPORTS_DIRECTORY` to analysis scripts

5. **Adding learnings to README** (`update-readme`, depends on 4)
   - Add to existing `Architectural Decisions & Learnings (POC)` section in `domains/relate-management/README.md`:
     - Enrichment-first design: bridge schema gaps via property/relationship additions rather than rewriting analysis queries
     - Query compatibility matrix (what works, what needs enrichment, what to skip)
     - Known data quality gaps (creation/modification dates = 1970; resolution always false; `RESOLVES_TO` not bridged)
     - `SCRIPTS_DIR` conflict: why existing domain scripts can't be sourced directly

## Files Changed

**New files (9)**:
- `domains/relate-cyclic-dependencies/relateCyclicDependenciesCsv.sh`
- `domains/relate-git-history/relateGitHistoryCsv.sh`
- `domains/relate-git-history/relateGitHistoryPython.sh`
- `domains/relate-git-import/queries/enrichment/Add_Extension_Property_to_Files.cypher`
- `domains/relate-git-import/queries/enrichment/Add_Author_Property_to_Commits.cypher`
- `domains/relate-git-import/queries/enrichment/Add_Date_Property_to_Commits.cypher`
- `domains/relate-git-import/queries/enrichment/Add_Contains_Changed_Relationships.cypher`
- `domains/relate-git-import/queries/enrichment/Add_Repository_And_Has_File_Relationships.cypher`
- `domains/relate-git-import/queries/enrichment/Add_Update_Commit_Count_to_Files.cypher`

**Modified files (3)**:
- `domains/relate-git-import/importGitToRelate.sh` — add Step 5 for new enrichments
- `domains/relate-management/analyzeWithRelateExperimental.sh` — add analysis steps 4-6
- `domains/relate-management/README.md` — add learnings

## Notes

- **No new Cypher query files in the analysis domains**: enrichments bridge the schema gap so all compatible existing queries run as-is
- All new scripts source `domains/relate-management/executeQueryFunctions.sh` directly (not via `SCRIPTS_DIR`), since overriding `SCRIPTS_DIR` would break cleanup utilities (`cleanupAfterReportGeneration.sh` only exists in `scripts/`)
- `Add_Repository_And_Has_File_Relationships.cypher` needs `$repoPath` and `$repoName` parameters passed per-repository from `importGitToRelate.sh`
- `gitHistoryCharts.py` tolerates null column values — Python charts render with partial data (creation/modification dates will be 1970-01-01)
- `relateGitHistoryPython.sh` delegates to `gitHistoryCharts.py` from `domains/git-history/` unchanged
