# Git History Domain

This directory contains the implementation and resources for analysing **git history** within the Code Graph Analysis Pipeline. It follows the vertical-slice domain pattern: all Cypher queries, Python chart scripts, shell scripts, and report templates needed for this analysis live here.

This domain covers all git history analysis areas:

- **Directory commit statistics**: How often files in each directory are committed, by whom, and when — as hierarchical treemap charts.
- **Co-changed files**: Files that tend to be modified together in the same commit — indicating hidden coupling.
- **Pairwise file metrics**: Quantified co-change metrics per file pair: commit count, confidence, Jaccard similarity, lift.
- **Author analysis**: Which authors contribute most, which directories have very few contributors (low bus-factor).
- **Git data quality**: Ambiguous and unresolved git files; file resolution statistics.
- **Git author wordcloud**: Visualization of all contributing authors weighted by commit frequency.

## Entry Points

The following scripts are discovered and invoked automatically by the central compilation scripts in [scripts/reports/compilations/](../../scripts/reports/compilations/). They are found by filename pattern.

- [gitHistoryCsv.sh](./gitHistoryCsv.sh): Entry point for CSV reports based on Cypher queries. Discovered by `CsvReports.sh` (`*Csv.sh` pattern).
- [gitHistoryPython.sh](./gitHistoryPython.sh): Entry point for Python-based SVG chart generation. Discovered by `PythonReports.sh` (`*Python.sh` pattern).
- [gitHistoryMarkdown.sh](./gitHistoryMarkdown.sh): Entry point for the Markdown summary report. Discovered by `MarkdownReports.sh` (`*Markdown.sh` pattern).

> **Note:** There is no Visualization entry point — git history analysis generates no GraphViz graph visualizations.

## No-Git-Data Handling

The analyzed codebase may have no git history at all. All entry points handle this gracefully:

- `gitHistoryCsv.sh`: Produces no output if all queries return empty results (cleanup removes empty CSVs). No report directory is created.
- `gitHistoryCharts.py`: Skips chart generation if the report directory or required CSV files are absent. Exits with code 0.
- `gitHistoryMarkdown.sh`: Detects the absence of the report directory and renders `summary/report_no_git_data.template.md` instead.

## Folder Structure

```text
domains/git-history/
├── README.md                              # This file
├── PREREQUISITES.md                       # Detailed prerequisite documentation
├── COPIED_FILES.md                        # Original → copy mapping for deprecation follow-up
├── gitHistoryCsv.sh                       # Entry point: CSV reports
├── gitHistoryPython.sh                    # Entry point: Python charts
├── gitHistoryMarkdown.sh                  # Entry point: Markdown summary
├── gitHistoryCharts.py                    # Chart generator: treemap, bar, histogram → SVG
├── testCreateGitLogData.sh                # Unit tests: CSV generation (26 test cases)
├── testImportGitIfChanged.sh              # Unit tests: git import change detection (no Neo4j required)
├── explore/                               # Jupyter notebooks for interactive exploration
│   ├── GitHistoryGeneralExploration.ipynb # General exploration (treemaps, charts, wordcloud)
│   └── GitHistoryCorrelationExploration.ipynb # Correlation analysis exploration
├── import/                                # Git data import scripts
│   ├── importGitIfChanged.sh              # Git import entry point: change detection, delegates to importGit.sh
│   ├── importGit.sh                       # Git data import orchestrator (CSV and plugin modes)
│   ├── createGitLogData.sh                # Full git log → CSV (with rename/copy/merge tracking)
│   └── createAggregatedGitLogData.sh      # Aggregated git log → CSV
├── queries/
│   ├── enrichment/                        # 30 Cypher queries: import, indexes, relationships, properties (includes Set_git_log_file_dates)
│   ├── statistics/                        # 15 Cypher queries: listing and querying for reports (4 CSV variants)
│   └── validation/                        # 5 Cypher queries: verification and validation
└── summary/
    ├── gitHistorySummary.sh               # Markdown assembly logic
    ├── report.template.md                 # Main report template
    └── report_no_git_data.template.md     # Fallback: no git data
```

## Prerequisites

This domain requires the following to be in place before running. See [PREREQUISITES.md](./PREREQUISITES.md) for full details.

- Neo4j running with scanned artifacts loaded
- Git history imported (`IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT` env var controls the mode)
- `Git:File` ↔ `RESOLVES_TO` ↔ code file relationships:
  - `Add_RESOLVES_TO_relationships_to_git_files_for_Java.cypher` — matches Java code files from jQAssistant
  - `Add_RESOLVES_TO_relationships_to_git_files_for_Typescript.cypher` — matches TypeScript code files from jQAssistant
  - `Add_RESOLVES_TO_relationships_to_git_files_for_SCIP.cypher` — matches SCIP file nodes (all languages: Java, TypeScript, Go, Rust, C++, Python, Ruby, C#)
- `CHANGED_TOGETHER_WITH` relationships between git files and resolved code files
- `numberOfGitCommits` property on code `File` nodes
- `updateCommitCount` property on `Git:File` nodes
- `isMergeCommit`, `isAutomatedCommit` classification properties on commits
- General enrichment: `name`, `extension` properties on `File` nodes

## Git Import Modes and Enrichment

The `IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT` environment variable controls how git data is imported:

| Mode | Description |
| ------ | ------------- |
| `plugin` (default) | jQAssistant git plugin — recommended; schema: `(Git:Commit)-[:CONTAINS_CHANGE]->(Git:Change)-[:UPDATES]->(Git:File)`, property: `relativePath` |
| `full` | CSV git log with every commit and merge commit changes — schema: `(Git:Log:Commit)-[:CONTAINS_CHANGED {changeType}]->(Git:Log:File)`, properties: `fileName`, `createdAtEpoch`, `lastModificationAtEpoch`; renames tracked via `[:HAS_NEW_NAME]` relationships; merge commits included with changes relative to each parent (captures conflict resolutions via `-m` flag) |
| `aggregated` | Pre-aggregated CSV git log — no commit-level granularity; schema: `(Git:Log:Author)-[:AUTHORED]->(Git:Log:ChangeSpan {authorName, authorEmail, year, month})-[:CONTAINS_CHANGED {commits}]->(Git:Log:File)` where one ChangeSpan represents one author's activity in one month; `createdAtEpoch`/`lastModificationAtEpoch` are not available (exact commit timestamps require individual commit data) |
| `none` | Skip git import entirely |

**Note:** When `analyze.sh --skip-jqassistant` is used, `IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT` is automatically set to `full` (unless explicitly overridden), since the `plugin` mode requires jQAssistant to be available.

### CSV `full` Mode Enrichment (`postGitLogImport`)

When `IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT=full` (CSV mode), the following enrichment steps run in `importGit.sh` **after all repositories are imported** (outside the per-repo loop to eliminate cross-repo artifacts):

1. `Set_commit_classification_properties.cypher` — sets `isMergeCommit`, `isAutomatedCommit`, `isBotAuthor` on `Git:Log:Commit` nodes (deferred from CSV generation for context-aware filtering).
2. `Set_number_of_git_log_commits.cypher` — sets `numberOfGitCommits` on matching code file nodes.
3. `Set_number_of_git_log_file_update_commits.cypher` — sets `updateCommitCount` on `Git:Log:File` and resolved code file nodes.
4. `Add_CHANGED_TOGETHER_WITH_relationships_to_git_log_files.cypher` — computes pairwise co-change metrics (confidence, lift, Jaccard, support) and creates `CHANGED_TOGETHER_WITH` relationships between `Git:Log:File` nodes (excludes merge commits to prevent spurious cross-branch relationships).
5. `Set_git_log_file_dates.cypher` — sets `createdAtEpoch` (min A-type commit timestamp, ms) and `lastModificationAtEpoch` (max commit timestamp, ms) on `Git:Log:File` nodes for time-range filtering and reporting.

The CSV `full` mode queries adapt to the CSV schema:

- Nodes: `Git:Log:Commit`, `Git:Log:File`
- Relationships: `[:CONTAINS_CHANGED]` (with `changeType` property: A/M/D/R/C; `[:HAS_NEW_NAME]` for renames)
- Properties: `git_commit.hash` (not `.sha`); `git_file.fileName`, `createdAtEpoch`, `lastModificationAtEpoch`

This differs from the plugin schema (`Git:Commit`, `Git:File`, `[:CONTAINS_CHANGE]->[:UPDATES]`, `git_commit.sha`, `git_file.relativePath`). The `commonPostGitImport` function then adds `RESOLVES_TO` relationships and runs validation.

### Aggregated Mode Enrichment (`postAggregatedGitLogImport`)

When `IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT=aggregated`, the following enrichment steps run after all repositories are imported:

1. `Set_number_of_aggregated_git_log_file_update_commits.cypher` — sets `updateCommitCount` (number of change spans containing the file) on `Git:Log:File` and resolved code file nodes. Must run before `CHANGED_TOGETHER_WITH` is computed, because the metrics use this property.
2. `commonPostGitImport` — adds `RESOLVES_TO` relationships and runs co-change validation queries.
3. `Set_number_of_aggregated_git_commits.cypher` — sets `numberOfGitCommits` (sum of `commits` from all CONTAINS_CHANGED relationships) on resolved code file nodes.
4. `Add_CHANGED_TOGETHER_WITH_relationships_to_aggregated_git_files.cypher` — computes pairwise co-change metrics using ChangeSpan nodes as the co-change unit (one per author per month). Two files are "changed together" if they share a ChangeSpan.
5. `Add_CHANGED_TOGETHER_WITH_relationships_to_code_files.cypher` — propagates `CHANGED_TOGETHER_WITH` from git files to resolved code files.

#### Aggregated Mode Limitations

The aggregated schema stores monthly summaries, not individual commits. The following features are not available and the corresponding reports will be empty or absent:

- **File creation and modification dates** (`createdAtEpoch`, `lastModificationAtEpoch`): not set. Exact timestamps require individual commit data. Date columns in the statistics CSV are approximated to the first day of the earliest or latest change span month.
- **Commit classification** (`isMergeCommit`, `isAutomatedCommit`): not available. The aggregated CSV already excludes merge commits (`--no-merges`), so no classification is needed.
- **Files per commit distribution**: the aggregated variant shows files per change span (author-month) rather than files per individual commit.
- **Rename tracking** (`[:HAS_NEW_NAME]` relationships): not available. Renamed files appear as two separate entries in the aggregated schema.

`importGitIfChanged.sh` is invoked by `analyze.sh` whenever `source/` exists. It uses SHA-based change detection (`source/gitImportChangeDetection.sha`) to skip redundant re-imports. On graph reset, `resetAndScan.sh` deletes this file to force re-import on the next run. With Relate, the hash is stored as `data/relate-scip.db.gitImportChangeDetection.sha` and deleted whenever the Relate database is rebuilt.

## Output

All output is written to `reports/git-history/` relative to the working directory.

| File | Description |
| ---- | ----------- |
| `List_git_files_with_commit_statistics_by_author_all.csv` | Per-file commit statistics by author — full dataset, used by chart generation |
| `List_git_files_with_commit_statistics_by_author.csv` | Per-file commit statistics by author — display subset (top 1,000 rows) |
| `List_git_files_that_were_changed_together_with_another_file_all.csv` | Files with co-change partners — full dataset, used by chart generation |
| `List_git_files_that_were_changed_together_with_another_file.csv` | Files with co-change partners — display subset (top 1,000 rows) |
| `List_git_file_directories_with_commit_statistics.csv` | Directory-level commit statistics |
| `List_git_files_per_commit_distribution.csv` | Distribution of changed file counts per commit |
| `List_pairwise_changed_files_all.csv` | All pairwise changed file pairs with co-change metrics — full dataset, used by chart generation |
| `List_pairwise_changed_files.csv` | Pairwise changed file pairs — display subset (top 1,000 rows) |
| `List_pairwise_changed_files_with_dependencies.csv` | Co-changed file pairs that also have code dependencies |
| `List_pairwise_changed_files_top_count.csv` | Top co-changed pairs by commit count |
| `List_pairwise_changed_files_top_min_confidence.csv` | Top co-changed pairs by min confidence |
| `List_pairwise_changed_files_top_jaccard.csv` | Top co-changed pairs by Jaccard similarity |
| `List_pairwise_changed_files_top_lift.csv` | Top co-changed pairs by lift |
| `List_git_files_by_resolved_label_and_extension.csv` | File resolution statistics |
| `List_ambiguous_git_files.csv` | Data quality: files with ambiguous resolution |
| `List_unresolved_git_files.csv` | Data quality: unresolved git files |
| `Words_for_git_author_Wordcloud_with_frequency.csv` | Author words for wordcloud |
| `*.svg` | SVG chart files generated by `gitHistoryCharts.py` |
| `git_history_report.md` | Final assembled Markdown report |
