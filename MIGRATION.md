# Migration Guide

This document describes breaking changes introduced in each major version and how to migrate your analysis workspace.

---

## Migrating to v6.0.1

---

### 1. `List_git_files_with_commit_statistics_by_author` limited to 1,000 entries

**What changed:**

The git-history report `List_git_files_with_commit_statistics_by_author` now returns at most 1,000 rows, ordered by commit count (most committed file/author pairs first). Previously it returned all file/author pairs without bound.

**Why this matters:**

For large repositories with many files and contributors the report could grow to hundreds of thousands of rows, making artifacts unnecessarily large. Limiting to the 1,000 most commit-active file/author pairs keeps the data focused on the code that changes most often. Charts generated from this data (directory-level treemaps in `gitHistoryCharts.py`) continue to reflect the busiest parts of the codebase, which is their intended purpose.

**Migration steps:**

Downstream consumers that relied on seeing all file/author pairs will now see only the top 1,000. If a higher limit is needed, adjust the `LIMIT` clause in all three query variants:

- `domains/git-history/queries/statistics/List_git_files_with_commit_statistics_by_author.cypher`
- `domains/git-history/queries/statistics/List_git_files_with_commit_statistics_by_author_csv.cypher`
- `domains/git-history/queries/statistics/List_git_files_with_commit_statistics_by_author_aggregated.cypher`

---

## Migrating to v6.0.0

Version 6 extends SCIP analysis to cover all symbol kinds: functions, module-level variables, and class/interface fields are now fully supported alongside types. The cross-file import mode becomes the default extraction strategy. Neo4j v4 and the legacy `kind-level` import mode are deprecated and will be removed in v7.

---

### 1. SCIP projections now include functions (SemanticCodeIndexInternalType → SemanticCodeIndexInternalSymbol)

**What changed (pull request [#680](https://github.com/JohT/code-graph-analysis-pipeline/pull/680)):**

All SCIP-based projection analysis (graph algorithms, anomaly detection, node embeddings, internal dependencies) now use `SemanticCodeIndexInternalSymbol` instead of `SemanticCodeIndexInternalType`. This unified label covers both types and functions, enabling complete dependency analysis for languages that support module-level functions (TypeScript, Go, Python, Rust).

| Domain | Old Report Directory | New Report Directory | Old Projection Name | New Projection Name |
|--------|---|---|---|---|
| graph-algorithms (centrality) | `SCIP_Semantic_Index_Type/centrality` | `SCIP_Semantic_Index_Symbol/centrality` | `scip-type-centrality` | `scip-symbol-centrality` |
| graph-algorithms (community) | `SCIP_Semantic_Index_Type/communities` | `SCIP_Semantic_Index_Symbol/communities` | `scip-type-community` | `scip-symbol-community` |
| graph-algorithms (similarity) | `SCIP_Semantic_Index_Type/similarity` | `SCIP_Semantic_Index_Symbol/similarity` | `scip-type-similarity` | `scip-symbol-similarity` |
| internal-dependencies | `SCIP_Semantic_Index_Type` | `SCIP_Semantic_Index_Symbol` | `scip-type-topology` | `scip-symbol-topology` |
| anomaly-detection | (same directory) | (same directory) | `scip-type-anomaly-detection` | `scip-symbol-anomaly-detection` |
| archetypes | (same directory) | (same directory) | `scip-type-archetypes` | `scip-symbol-archetypes` |
| node-embeddings | (same directory) | (same directory) | `scip-type-embeddings` | `scip-symbol-embeddings` |

**Why this matters:**

Previously, 243 types in the react-router TypeScript codebase received zero PageRank and were invisible to centrality, community detection, and similarity algorithms — even though they were called by functions. Functions are now included, providing a complete graph for accurate analysis of dependencies and code structure. For Java projects analyzed with SCIP, the symbol projection equals the type projection (Java methods are class-level, not module-level functions), so analysis results remain consistent.

**Migration steps:**

1. **Update custom scripts or downstream consumers:** If you reference the old report directories (e.g., `SCIP_Semantic_Index_Type/`) or projection names (e.g., `scip-type-centrality`), update them to use the new names (`SCIP_Semantic_Index_Symbol/`, `scip-symbol-centrality`).

2. **Update analysis workspace paths:** If your workspace has previously generated reports in the old directories, they will no longer be updated. You can either:
   - Delete the old directories manually to free up disk space
   - Rename them if you want to keep the old results for comparison

3. **Verify graph completeness:** Run centrality and community detection reports on TypeScript/Go/Python/Rust projects. You should now see all types included in the analysis, with functions contributing to dependency counts and centrality metrics.

---

### 2. SCIP cross-file import mode (now default)

**What changed:** The default SCIP extraction strategy is now `SCIP_IMPORT_MODE=cross-file`. This mode uses occurrence-based cross-file reference detection instead of hardcoded kind-number filtering. All symbol kinds that cross file boundaries are captured automatically. The legacy `kind-level` mode remains available for compatibility but is deprecated from v6 and will be removed in v7.

**Who is affected:** All users. If you have been explicitly setting `SCIP_IMPORT_MODE=kind-level`, your analyses will now use `cross-file` mode by default. If you explicitly set `SCIP_IMPORT_MODE=cross-file`, no action is needed.

**Node label difference:** In `cross-file` mode, external nodes are imported with label `:SemanticCodeIndexExternalSymbol` instead of `:SemanticCodeIndexExternalType`. The `:SemanticCodeIndexExternalType` label is added during enrichment for external symbols of type kinds. If you run queries directly after import and before enrichment, replace `:SemanticCodeIndexExternalType` with `:SemanticCodeIndexExternalSymbol`.

**Migration steps:**

1. **Most users:** No action required. The pipeline automatically uses `cross-file` mode. Run `analyze.sh` as normal.

2. **To use legacy kind-level mode:** If you need the old behavior for compatibility, explicitly set the environment variable before running `analyze.sh`:

   ```shell
   SCIP_IMPORT_MODE=kind-level analyze.sh --keep-running
   ```
   Note: `kind-level` mode is deprecated in v6 and will be removed in v7.

3. **Verify compatibility:** After running the pipeline with the new default, verify that reports generate as expected. Queries using `:SemanticCodeIndexInternalSymbol`, `:SemanticCodeIndexInternalType`, `:SemanticCodeIndexExternalType`, or `:DEPENDS_ON` work in both modes after the full enrichment pipeline runs.

---

### 3. SCIP variable extraction (new feature, optional)

**What changed:**

SCIP indices can now include module-level variables (kind 8 symbols) and their initialization dependencies. Variables are extracted and imported with:

- **New nodes:** `:SCIP:SemanticCodeIndexVariable:SemanticCodeIndexInternalSymbol` — module-level variables and constants from source code
- **New edge types:**
  - `initializes_with_function` — variable initialized by calling a function
  - `initializes_with_type` — variable initialized with a type (type conversion, constructor)
  - `initializes_with_variable` — variable initialized by reading another variable

Variables contribute to:

- `SemanticCodeIndexInternalSymbol` unified label (same as types and functions)
- Module dependency counts (`incomingDependencies`, `outgoingDependencies`) via their `DEPENDS_ON` edges
- Overview statistics (`variableCount`)

**Why this matters:**

Module-level variables often represent configuration, default values, or shared constants that influence code behavior. Extracting their initialization dependencies reveals which functions and types are bootstrap dependencies for your system. For example, a `DEFAULT_CONFIG` variable initialized from `loadConfig()` now shows this critical path.

**Migration steps:**

1. **No action required for existing pipelines.** Variable extraction is automatic if your SCIP indices contain variables (kind 8 symbols). If they do not, the pipeline continues to work unchanged.

2. **Verify variable counts.** Run the pipeline on a TypeScript, Go, Python, or Rust project. Check the overview statistics. You should now see a separate `variableCount` column showing the number of extracted module-level variables.

3. **Update custom queries.** If you have custom Cypher queries that filter `SemanticCodeIndexInternalSymbol`, they now include variables in addition to types and functions. Verify that any group by or aggregation logic still makes sense with this expanded symbol set.

4. **Check initialization dependencies.** Variables from high entropy modules or test files will have `isTest = true` and participate in test module dependency analysis same as functions.

---

### 4. SCIP field extraction (new feature, optional)

**What changed:**

SCIP indices can now include class and interface fields (kind 6 symbols) and their dependencies. Fields are extracted and imported with:

- **New nodes:** `:SCIP:SemanticCodeIndexField:SemanticCodeIndexInternalSymbol` — class members, static fields, and constants from source code
- **New edge types:**
  - `uses_field` — code references or accesses a field
  - `field_typed_with` — field declared with a type

Fields contribute to:

- `SemanticCodeIndexInternalSymbol` unified label (same as types, functions, and variables)
- Module dependency counts (`incomingDependencies`, `outgoingDependencies`) via their `DEPENDS_ON` edges
- Overview statistics (`fieldCount`)

**Why this matters:**

Fields represent the data structures in your codebase. Tracking field types and how they are accessed reveals data dependencies and helps identify modules with complex or tight coupling through shared state.

**Migration steps:**

1. **No action required for existing pipelines.** Field extraction is automatic if your SCIP indices contain fields. If they do not, the pipeline continues to work unchanged.

2. **Verify field counts.** Run the pipeline on a project. Check the overview statistics. You should now see a separate `fieldCount` column showing the number of extracted class and interface fields.

3. **Update custom queries.** If you have custom Cypher queries that filter `SemanticCodeIndexInternalSymbol`, they now include fields in addition to types, functions, and variables. Verify that any group by or aggregation logic still makes sense with this expanded symbol set.

---

## Summary of v6.0.0 Breaking Changes

| Area | Breaking Change | Impact | Migration Effort |
|------|-----------------|--------|------------------|
| SCIP Projections | `SemanticCodeIndexInternalType` replaced by `SemanticCodeIndexInternalSymbol` | Report directories and projection names changed for some domains | Medium |
| SCIP Import Mode | `cross-file` is the new default; `kind-level` is deprecated | Kind-level users see more symbols; existing queries still work after enrichment | Low |

For assistance, see [GETTING_STARTED.md](./GETTING_STARTED.md), [COMMANDS.md](./COMMANDS.md), or check the relevant domain READMEs.

---

## Migrating to v5.0.0

v5 introduces several breaking changes, particularly around path-finding queries, report naming conventions, SCIP index support enhancements, and Python version requirements. The sections below describe each breaking change and the steps to migrate.

---

### 1. Path Finding query output column changes

**What changed (Commit [4cf08f8f9](https://github.com/JohT/code-graph-analysis-pipeline/commit/4cf08f8f9), [2a06f18a2](https://github.com/JohT/code-graph-analysis-pipeline/commit/2a06f18a2), [11b193dc4](https://github.com/JohT/code-graph-analysis-pipeline/commit/11b193dc4)):**

The Path Finding queries have been refactored to simplify the returned columns and add support for SCIP indices. The following changes affect CSV report output:

#### Path_Finding_5_All_pairs_shortest_path_examples.cypher

| Before | After |
|--------|-------|
| Columns: `distance`, `sourceContainerName`, `sourceProject`, `sourceScan`, `path` | Columns: `distance`, `sourceContainerName`, `source.projectName`, `path` |
| Queries optional project/scan nodes | Uses direct property access only |

#### Path_Finding_6_Longest_paths_examples.cypher

| Before | After |
|--------|-------|
| Columns: `distance`, `index`, `sourceContainerName`, `sourceProject`, `sourceScan`, `path` | Columns: `distance`, `index`, `sourceContainerName`, `source.projectName`, `path` |
| Queries optional project/scan nodes | Uses direct property access only |

Additionally, path finding algorithms now use **strongly connected components** to untangle cycles before computing longest paths, which may result in different path results for cyclic dependencies.

**Migration steps:**

1. **Update CSV consumers:** If you parse `Path_Finding_5_*.csv` or `Path_Finding_6_*.csv` reports:
   - Rename column references from `sourceProject` to `source.projectName`
   - Remove any references to the `sourceScan` column (no longer present)
   - Update any downstream dashboards or aggregations accordingly

2. **Update Cypher queries:** If you've extended or customized these path-finding queries:
   - Remove `OPTIONAL MATCH` clauses querying `(sourceProject:Artifact|Project)-[:CONTAINS]->(source)` and `(sourceScan:TS:Scan)-[:CONTAINS_PROJECT]->(sourceProject)`
   - Replace with direct property access: `coalesce(source.rootProjectName, source.projectName, source.name)`

3. **Validate path results:** Run path-finding reports and validate that longest paths are consistent with your expectations. The inclusion of strongly connected component detection may surface new or different cycles.

---

### 2. Node Embeddings FastRP report name correction

**What changed (Commit [5b25bcf01](https://github.com/JohT/code-graph-analysis-pipeline/commit/5b25bcf01)):**

The FastRP (Fast Random Projection) embedding report filename was corrected from a typo:

| Before | After |
|--------|-------|
| `<NodeLabel>_Embeddings_Label_Random_Projection.csv` | `<NodeLabel>_Embeddings_Fast_Random_Projection.csv` |

**Migration steps:**

1. **Update report consumers:** Update any scripts, dashboards, or CI jobs that read or archive embedding reports:
   - Search for references to `*_Label_Random_Projection.csv`
   - Replace with `*_Fast_Random_Projection.csv`

2. **Update archival/publishing:** If you publish embedding reports to external systems:
   - Update file paths and naming patterns accordingly

---

### 3. Git history: New CHANGED_TOGETHER_WITH relationships

**What changed (Commit [d451a21cf](https://github.com/JohT/code-graph-analysis-pipeline/commit/d451a21cf)):**

Git log import now creates `CHANGED_TOGETHER_WITH` relationships between file nodes that were modified in the same commit. This enables new analysis capabilities for co-change patterns.

**New Neo4j relationship:**

- `(file1:File)-[:CHANGED_TOGETHER_WITH]->(file2:File)` — created when both files are changed in the same commit

**Migration steps:**

1. **Update custom git history queries:** If you query git log data:
   - Consider leveraging the new `CHANGED_TOGETHER_WITH` relationship for co-change analysis
   - Existing queries are not affected and will continue to work

2. **New analysis opportunities:**
   - Identify files that frequently change together
   - Find co-change patterns that may indicate tight coupling
   - See [domains/git-history/README.md](./domains/git-history/README.md) for example usage

---

## Summary of v5.0.0 Breaking Changes

| Area | Breaking Change | Impact | Migration Effort |
|------|-----------------|--------|------------------|
| Path Finding Queries | Output columns changed | CSV column names differ | Medium |
| FastRP Embeddings | Filename corrected | Report filename changed | Low |
| Git History | New CHANGED_TOGETHER_WITH relationships | Enhanced data model | Low (backward compatible) |

For assistance, see [GETTING_STARTED.md](./GETTING_STARTED.md), [COMMANDS.md](./COMMANDS.md), or check the relevant domain READMEs.

---

## Migrating to v4.0.0

v4 is a major release that reorganizes the pipeline into vertical-slice domains and removes several legacy features. The sections below describe each breaking change and the steps to migrate.

---

### 1. Python package manager: `venv` replaced by `uv`

**What changed (PR [#584](https://github.com/JohT/code-graph-analysis-pipeline/pull/584)):**

| Before | After |
|--------|-------|
| `requirements.txt` | `pyproject.toml` + `uv.lock` |
| `scripts/activatePythonEnvironment.sh` | `scripts/activateUvEnvironment.sh` |
| `USE_VIRTUAL_PYTHON_ENVIRONMENT_VENV=true` | `PYTHON_PACKAGE_MANAGER=uv` (default) |
| `PYTHON_ENVIRONMENT_FILE=<path>` | removed |

**Migration steps:**

1. **Default (uv):** Install `uv` if not already present: <https://docs.astral.sh/uv/getting-started/installation/>. Once installed, no further action is needed — `uv` is the new default.
2. **conda users:** Set `PYTHON_PACKAGE_MANAGER=conda` in your environment or pass it to `analyze.sh`.
3. **GitHub Actions:** Remove or replace `use-venv_virtual_python_environment: true` — `uv` is now the default, so you can simply omit the input, or set it explicitly:

   ```yaml
   python-package-manager: 'uv'
   ```

   Former conda users (previously relying on `use-venv_virtual_python_environment: false`) must now set:

   ```yaml
   python-package-manager: 'conda'
   ```

4. **Custom scripts** that source `scripts/activatePythonEnvironment.sh` must be updated to source `scripts/activateUvEnvironment.sh` instead.
5. Remove any reference to `USE_VIRTUAL_PYTHON_ENVIRONMENT_VENV` and `PYTHON_ENVIRONMENT_FILE` from your environment configuration.

---

### 2. Jupyter pipeline removed

**What changed (PR [#577](https://github.com/JohT/code-graph-analysis-pipeline/pull/577)):**

- `--report Jupyter` is no longer a valid report type.
- `scripts/reports/compilations/JupyterReports.sh` is deleted.
- `scripts/executeJupyterNotebook.sh` and `scripts/executeJupyterNotebookReport.sh` are deleted.
- Environment variables `ENABLE_JUPYTER_NOTEBOOK_PDF_GENERATION` and `JUPYTER_NOTEBOOK_DIRECTORY` are removed.
- GitHub Actions public workflow input `jupyter-pdf` is removed.
- Chromium headless browser is no longer required.
- The 25 `explore/*.ipynb` notebooks remain available for **interactive local use only** and are not executed by the pipeline.

**Migration steps:**

1. Remove any invocation of `analyze.sh --report Jupyter` from your scripts or CI configuration.
2. Remove `ENABLE_JUPYTER_NOTEBOOK_PDF_GENERATION` and `JUPYTER_NOTEBOOK_DIRECTORY` from your environment.
3. Remove `jupyter-pdf` from your GitHub Actions workflow inputs.
4. Uninstall Chromium if it was only installed for PDF generation.

---

### 3. Output directory changes

Several report output directories have been renamed as part of the domain reorganization.

#### 3a. Internal dependencies (PR [#552](https://github.com/JohT/code-graph-analysis-pipeline/pull/552))

| Before | After |
|--------|-------|
| `reports/internal-dependencies-csv/` | `reports/internal-dependencies/<scope>/` |
| `reports/path-finding-csv/` | `reports/internal-dependencies/<scope>/` |
| `reports/topology-csv/` | `reports/internal-dependencies/<scope>/` |
| `reports/internal-dependencies-visualization/` | `reports/internal-dependencies/<scope>/Graph_Visualizations/` |
| `reports/path-finding-visualization/` | `reports/internal-dependencies/<scope>/Graph_Visualizations/` |

`<scope>` is one of: `Java_Artifact`, `Java_Package`, `Java_Type`, `Typescript_Module`, `NPM_NonDevPackage`, `NPM_DevPackage`.

#### 3b. Git history (PR [#559](https://github.com/JohT/code-graph-analysis-pipeline/pull/559))

| Before | After |
|--------|-------|
| `reports/git-history-csv/` | `reports/git-history/` |

#### 3c. Java (PR [#568](https://github.com/JohT/code-graph-analysis-pipeline/pull/568))

| Before | After |
|--------|-------|
| `reports/java-csv/` | `reports/java/` |
| `reports/artifact-dependencies-csv/` | `reports/java/` |

#### 3d. Cyclic dependencies (PR [#581](https://github.com/JohT/code-graph-analysis-pipeline/pull/581))

| Before | After |
|--------|-------|
| `reports/internal-dependencies/<scope>/Cyclic_Dependencies*.csv` | `reports/cyclic-dependencies/<scope>/` |

**Migration steps:**

1. Update any downstream consumers (CI jobs, dashboards, archival scripts) that reference the old output paths.
2. The old directories are no longer created. If you archive or publish reports, update the source paths accordingly.

---

### 4. Three compute-intensive domains deactivated by default

**What changed (PR [#586](https://github.com/JohT/code-graph-analysis-pipeline/pull/586)):**

To reduce baseline analysis time, three domains are now **skipped by default**:

- `anomaly-detection` (machine learning model training)
- `node-embeddings` (graph embedding generation)
- `graph-algorithms` (community detection, centrality algorithms)

When running `analyze.sh` without `--domain`, these domains are automatically excluded. The remaining seven analysis domains (overview, external-dependencies, internal-dependencies, cyclic-dependencies, java, git-history, archetypes) and the neo4j-management support domain run normally.

**Migration steps:**

1. **To include all domains:** Pass `--exclude-domain ""`:

   ```shell
   analyze.sh --exclude-domain ""
   ```

2. **To include only compute-intensive domains:** Use `--domain`:

   ```shell
   analyze.sh --domain anomaly-detection --keep-running
   analyze.sh --domain node-embeddings --keep-running
   analyze.sh --domain graph-algorithms --keep-running
   ```

3. **To customize exclusions:** List specific domains to skip:

   ```shell
   analyze.sh --exclude-domain "node-embeddings,graph-algorithms"
   ```

4. **In GitHub Actions:** The public workflow now accepts `run-all-domains: true` to include all domains by default:

   ```yaml
   run-all-domains: true
   ```

---

### 5. Cyclic dependencies split into its own domain

**What changed (PR [#581](https://github.com/JohT/code-graph-analysis-pipeline/pull/581)):**

- A new `domains/cyclic-dependencies/` domain now owns all cyclic dependency analysis.
- Cyclic dependency Cypher queries moved from `domains/internal-dependencies/queries/cyclic-dependencies/` to `domains/cyclic-dependencies/queries/`.
- The `internal-dependencies` report no longer includes a "Cyclic Dependencies" section.
- Output CSV files for cyclic dependency results are now written to `reports/cyclic-dependencies/<scope>/` instead of `reports/internal-dependencies/<scope>/`.

**Migration steps:**

1. Update any report consumers that read `Cyclic_Dependencies*.csv` files from `reports/internal-dependencies/` to read from `reports/cyclic-dependencies/` instead.
2. If you reference cyclic dependency queries by path, update the path from `domains/internal-dependencies/queries/cyclic-dependencies/` to `domains/cyclic-dependencies/queries/`.
3. No changes to `analyze.sh` invocations are required — both domains run by default.

---

### 6. Archetypes split out of `anomaly-detection`

**What changed (PR [#580](https://github.com/JohT/code-graph-analysis-pipeline/pull/580)):**

A new `domains/archetypes/` domain now owns Authority, Bottleneck, and Hub archetype detection. The `anomaly-detection` domain no longer assigns these labels or rank properties.

**Neo4j node property renames:**

| Before | After |
|--------|-------|
| `Mark4TopAnomalyAuthority` | `Mark4TopArchetypeAuthority` |
| `Mark4TopAnomalyBottleneck` | `Mark4TopArchetypeBottleneck` |
| `Mark4TopAnomalyHub` | `Mark4TopArchetypeHub` |
| `anomalyAuthorityRank` | `archetypeAuthorityRank` |
| `anomalyBottleneckRank` | `archetypeBottleneckRank` |
| `anomalyHubRank` | `archetypeHubRank` |

**Migration steps:**

1. If your Cypher queries or application code reference the old property names, rename them to the new names listed above.
2. If you persist Neo4j data across pipeline runs and have existing nodes with the old properties, run the following Cypher to migrate them:

   ```cypher
   MATCH (n)
   WHERE n.Mark4TopAnomalyAuthority IS NOT NULL
   SET n.Mark4TopArchetypeAuthority = n.Mark4TopAnomalyAuthority
   REMOVE n.Mark4TopAnomalyAuthority

   MATCH (n)
   WHERE n.Mark4TopAnomalyBottleneck IS NOT NULL
   SET n.Mark4TopArchetypeBottleneck = n.Mark4TopAnomalyBottleneck
   REMOVE n.Mark4TopAnomalyBottleneck

   MATCH (n)
   WHERE n.Mark4TopAnomalyHub IS NOT NULL
   SET n.Mark4TopArchetypeHub = n.Mark4TopAnomalyHub
   REMOVE n.Mark4TopAnomalyHub

   MATCH (n)
   WHERE n.anomalyAuthorityRank IS NOT NULL
   SET n.archetypeAuthorityRank = n.anomalyAuthorityRank
   REMOVE n.anomalyAuthorityRank

   MATCH (n)
   WHERE n.anomalyBottleneckRank IS NOT NULL
   SET n.archetypeBottleneckRank = n.anomalyBottleneckRank
   REMOVE n.anomalyBottleneckRank

   MATCH (n)
   WHERE n.anomalyHubRank IS NOT NULL
   SET n.archetypeHubRank = n.anomalyHubRank
   REMOVE n.anomalyHubRank
   ```

3. No changes to `analyze.sh` invocations are required — both domains run by default.

---

### 7. Neo4j configuration templates moved

**What changed (PR [#555](https://github.com/JohT/code-graph-analysis-pipeline/pull/555)):**

| Before | After |
|--------|-------|
| `scripts/configuration/template-neo4j.conf` | `domains/neo4j-management/configuration/template-neo4j.conf` |
| `scripts/configuration/template-neo4j-high-memory.conf` | `domains/neo4j-management/configuration/template-neo4j-high-memory.conf` |
| `scripts/configuration/template-neo4j-low-memory.conf` | `domains/neo4j-management/configuration/template-neo4j-low-memory.conf` |
| `scripts/configuration/template-neo4j-v4.conf` | `domains/neo4j-management/configuration/template-neo4j-v4.conf` |
| `scripts/configuration/template-neo4j-v4-low-memory.conf` | `domains/neo4j-management/configuration/template-neo4j-v4-low-memory.conf` |

`scripts/startNeo4j.sh` and `scripts/stopNeo4j.sh` are kept as **backward-compatible redirect stubs** — existing analysis workspaces that call these scripts do not need to be updated.

**Migration steps:**

1. If you reference the configuration template files directly (e.g. to copy or override them), update the paths from `scripts/configuration/` to `domains/neo4j-management/configuration/`.
2. No changes needed for `scripts/startNeo4j.sh` or `scripts/stopNeo4j.sh` callers.

---

### 8. Reference documentation moved to repo root

**What changed (PR [#555](https://github.com/JohT/code-graph-analysis-pipeline/pull/555)):**

| Before | After |
|--------|-------|
| `scripts/SCRIPTS.md` | `SCRIPTS.md` (repo root) |
| `scripts/ENVIRONMENT_VARIABLES.md` | `ENVIRONMENT_VARIABLES.md` (repo root) |
| `cypher/CYPHER.md` | `CYPHER.md` (repo root) |

**Migration steps:**

1. Update any bookmarks, links, or documentation that reference the old paths.

---

### 9. `importGit.sh` canonical location changed

**What changed (PR [#559](https://github.com/JohT/code-graph-analysis-pipeline/pull/559)):**

| Before | After |
|--------|-------|
| `scripts/importGit.sh` | `domains/git-history/import/importGit.sh` |

**Migration steps:**

1. Update any invocations of `scripts/importGit.sh` to use `domains/git-history/import/importGit.sh`.
2. Update links in documentation or CI scripts accordingly.
