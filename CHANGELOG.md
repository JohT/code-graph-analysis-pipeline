# Code Graph Analysis Pipeline - Changelog

This document describes the changes to the Code Graph Analysis Pipeline. The changes are grouped by version and date. The latest version is at the top.

## v6.1.0 - Lightweight graph database Relate

### :sparkles: Highlight: Analyze your code with Relate

The pipeline now supports [Relate](https://relatedb.ai), a lightweight and file-based graph database. It runs as a single binary without a Java Virtual Machine, and no password needs to be configured. This makes it an exciting new way to explore multi-language code bases with [SCIP](./SCIP.md) indices:

```shell
analyze.sh --graph-database Relate --report Csv
```

Neo4j remains the default and the fully featured choice. Relate support is experimental. It requires SCIP indices and does not support jQAssistant. Reports that need Neo4j Graph Data Science or APOC are skipped. See [Relate Management](./domains/relate-management/README.md) to get started. Give it a try!

### 🚀 Features

* **Relate as alternative graph database** - The new option `--graph-database Relate` installs, starts and stops Relate automatically and imports SCIP indices and git history. Downloads are pinned and verified, and Renovate keeps them up to date. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/721

### 🐛 Bug Fixes

* **Link git files to code files on the first run** - File names are now set before the linking, so the first analysis of a workspace no longer misses these relationships. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/721
* **Fix change detection on macOS with LibreSSL** - Changed files are detected again. The first run after the update may scan and import once more. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/721
* **Keep variables across report scripts** - Report compilations no longer run their report scripts in a subshell, so variables are inherited correctly. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/721

### 🔧 Other Changes

* Python charts and notebooks share one graph database connection. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/721
* The agent skill to start a new analysis supports Relate. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/721
* Updated Miller to v6.25.0 (dependency update). by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/725
* Updated Renovate to v45.56.4 (dependency update). by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/726
* Regenerated the reference documentation in commits ac9172bbe, cd9153aea, ab59788f8, 87a5a5769.

## v6.0.7 - Fix Neo4j startup and improve Miller download

### 🐛 Bug Fixes

* **Fix Neo4j startup before admin import** - Admin import now ensures Neo4j is properly stopped before attempting import, preventing conflicts when running multiple analyses. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/724
* **Improve Miller download reliability** - Miller download handles network issues and unset variables more gracefully. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/723

### 🔧 Other Changes

* Update GitHub Actions runner to ubuntu-24.04. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/722

## v6.0.6 - Fix git history chart computation with large datasets

### 🐛 Bug Fixes

* **Fix git history chart computation** - Removed LIMIT 1000 from commit statistics, co-change, and pairwise file queries used by chart generation. Charts now compute accurate statistics across all file relationships instead of only the most-committed files. Display CSVs remain limited to 1,000 rows for report size. by @JohT in commits 1f03aed1e, 93a95224

### 🚀 Improvements

* **Temporary report file management** - Report generation now cleanly separates temporary data files (unlimited _all.csv variants) from final reports. Temporary files stored separately and auto-cleaned after analysis. by @JohT in commit b12effba9

### 🔧 Other Changes

* Updated @hpcc-js/wasm-graphviz-cli to v1.12.2 (dependency update)

## v6.0.5 - Fix SVG minification for large dependency graphs

### 🐛 Bug Fixes

* **Fix SVG minification for files exceeding XML entity limits** - SVG minification now gracefully skips files that exceed the SAX parser entity count limit instead of failing the entire optimization step. Large dependency graphs with many symbols are no longer affected. Character encoding led to invalid characters in minimized SVG files and needed to be reverted. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/717

### 🔧 Other Changes

* Updated AxonFramework to v5.4.3 (dependency update)
* Updated @hpcc-js/wasm-graphviz-cli to v1.12.1 (dependency update)
* Updated Miller to v6.24.0 (dependency update)

## v6.0.4 - Fix SCIP import for files with cross-file references

### 🐛 Bug Fixes

* **Fix SCIP import: create `__file__` fallback nodes for files with cross-file references** - Files with outgoing references to cross-file or external symbols now correctly generate fallback nodes. The previous logic incorrectly excluded files with any cross-file definitions, causing Neo4j import to fail with 'referring to missing node' errors. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/712

## v6.0.3 - Fix SCIP index import for Rust

### 🐛 Bug Fixes

* **Fix SCIP index import for Rust and generic type symbols** - SCIP CSV parsing now uses Miller for proper RFC 4180 CSV handling. Fixes import failures for projects with generic type parameters containing spaces in symbol names (e.g., `Result<T, E>`). Applies to Rust, C++, and other languages with complex generic types. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/711
* **Improve error message on missing dependencies** - Clearer error reporting when required dependencies are not installed. by @JohT

### 🔧 Other Changes

* Added Miller CSV processing installation and verification support

## v6.0.2 - Bug fix for public workflow ref detection

### 🐛 Bug Fixes

* **Fix automatic ref detection in public workflow** - The public workflow (`public-analyze-code-graph.yml`) now correctly detects and uses the pipeline ref from the calling workflow context. Previous implementation used an incorrect GitHub context variable that prevented proper ref resolution. Now uses `job.workflow_repository` and `job.workflow_sha` for reliable automatic ref derivation. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/710

## v6.0.1 - Quality improvements and SVG optimization

### 🚀 Improvements

* **Automatic pipeline `ref` derivation from workflow version** - The public workflow (`public-analyze-code-graph.yml`) now automatically derives the correct pipeline ref from the workflow version it was called with (e.g., `refs/tags/v6.0.0` when called as `@v6.0.0`). The `ref` input parameter is now optional and only needed to override this automatic derivation. If you use the workflow and previously relied on `ref` defaulting to `main`, you may need to adjust your workflow call or explicitly pass `ref: main`. See [INTEGRATION.md](./INTEGRATION.md) for details. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/709
* **SVG minification** - Analysis result SVG files are now minified to save disk space, reducing artifact size without affecting visual quality. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/709
* **Empty report handling** - Markdown summaries are now tailored when reports contain no data, providing clear context instead of empty tables. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/708

### ⚠️ Potential Breaking Changes

* **Report size optimization** - The git-history report `List_git_files_with_commit_statistics_by_author` is now limited to 1,000 entries (most commit-active pairs) instead of returning all file/author pairs. Keeps large repository artifacts focused on code that changes most frequently. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/709

### 🔧 Other Changes

* Added example for Minimum Feedback Arc Set (MFAS) algorithm usage.
* Updated AxonFramework example analysis (AxonFramework v5.4.2).

## v6.0.0 - Full SCIP symbol support, cyclic dependency improvements, and Neo4j v4 deprecation

### ✨ Highlights

* **SCIP cross-file import mode (new default)** - The `cross-file` extraction strategy is now the default. It detects symbols using occurrence-based cross-file reference detection, capturing all symbol kinds automatically without hardcoded kind-number filters. More complete and accurate than the deprecated `kind-level` mode. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/693
* **Full SCIP symbol support** - Functions, module-level variables, and class/interface fields are now fully supported across all analysis domains alongside types. This completes the SCIP symbol model and enables richer dependency analysis for TypeScript, Go, Python, Rust, and other languages. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/680, https://github.com/JohT/code-graph-analysis-pipeline/pull/691
* **Cyclic dependency analysis extended** - The cyclic dependencies domain now includes Strongly Connected Component (SCC) graph visualization and the new Minimum Feedback Arc Set (MFAS) algorithm for identifying the smallest set of edges that break all dependency cycles. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/697, https://github.com/JohT/code-graph-analysis-pipeline/pull/701

### 🚀 Features

#### SCIP Analysis

* **SCIP cross-file import mode (new default)** - Replaces the legacy `kind-level` mode as the default. Uses occurrence-based cross-file reference detection instead of hardcoded SCIP kind numbers. All symbol kinds that cross file boundaries are captured automatically. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/693
* **SCIP function support across all domains** - Module-level functions are now included in graph algorithms, anomaly detection, node embeddings, archetypes, internal dependencies, overview, external dependencies, and cyclic dependencies. All SCIP projections now use `SemanticCodeIndexInternalSymbol` instead of `SemanticCodeIndexInternalType`. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/680
* **SCIP variable and field support** - Module-level variables (TypeScript, Python, Go, Rust) and class/interface fields are now extracted from SCIP indices as dedicated node types. Initialization dependencies (`initializes_with_function`, `initializes_with_type`, `initializes_with_variable`) and field usage (`uses_field`, `field_typed_with`) are captured as new edge types. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/691
* **SCIP directory-level cyclic dependency visualization** - Strongly Connected Component (SCC) File nodes now carry directory and file extension metadata. Directory-level cyclic dependency graphs are generated for SCIP-indexed projects. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/696

#### Cyclic Dependencies

* **Strongly Connected Component (SCC) analysis in cyclic dependencies** - Strongly Connected Component (SCC) graph visualization and CSV reports are now part of the cyclic dependencies domain. Cross-module cycles are prioritized over parent-child cycles in reports. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/697
* **Minimum Feedback Arc Set (MFAS) for cycle resolution** - New algorithm finds the minimum set of relationships to remove to break all dependency cycles. Included in both Markdown summary reports and Python chart reports. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/701
* **Strongly Connected Component (SCC) node creation performance** - Strongly Connected Component (SCC) node creation is 50-100x faster on large graphs. Database hits reduced from 247 million to near zero through MERGE-to-CREATE optimization and subquery-based edge pre-materialization. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/706

#### Infrastructure

* **Secure Neo4j start across workspaces** - The Neo4j start script now detects if a different workspace is already running Neo4j and prevents overwriting it. Avoids data loss from accidentally running two workspaces side by side. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/702
* **Java 25 and Neo4j 2026.x** - Updated default Java version to 25 and Neo4j to 2026.10.x. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/703

### 🐛 Bug Fixes

* **Fix missing edge property between Strongly Connected Components** - Corrected a missing or incorrect relationship property on edges between Strongly Connected Component (SCC) nodes. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/700
* **Fix SCIP admin import password expiration** - The SCIP index admin import script now handles Neo4j password expiration correctly on the first run. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/697
* **Fix node embedding UMAP initialization for small datasets** - UMAP initialization no longer fails for datasets too small for the default initialization strategy. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/693
* **Fix SCIP external node removal** - External nodes that are also defined as internal symbols are now correctly removed during SCIP enrichment. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/696

### ⚠️ Breaking Changes

See [MIGRATION.md](./MIGRATION.md) for full migration steps.

* **SCIP projections now use `SemanticCodeIndexInternalSymbol`** - All SCIP-based projection analysis now uses `SemanticCodeIndexInternalSymbol` instead of `SemanticCodeIndexInternalType`. Report directories and projection names changed for some domains. See [MIGRATION.md](./MIGRATION.md).
* **SCIP cross-file import mode is the new default** - `SCIP_IMPORT_MODE` now defaults to `cross-file`. The `kind-level` mode is deprecated and will be removed in v7. Set `SCIP_IMPORT_MODE=kind-level` explicitly to keep legacy behavior.

### 🗑️ Deprecated

* **Neo4j v4** - The `--profile Neo4jv4` profile is deprecated in v6. Neo4j v4 will continue to work in v6 without updates or bug fixes but will be removed in v7. Migrate to Neo4j v5 or the latest version.
* **SCIP `kind-level` import mode** - `SCIP_IMPORT_MODE=kind-level` is deprecated in v6 and will be removed in v7. Switch to `SCIP_IMPORT_MODE=cross-file` (the new default) for more complete and accurate symbol analysis.

## v5.0.1 - Bug fixes for SCIP processing and report generation

### 🐛 Bug Fixes

* **SCIP module-level function detection** - Added support for detecting module-level functions in SCIP JSON processing. The conversion script now correctly identifies and handles functions defined at module scope (e.g., standalone Python functions) in both admin and non-admin import scripts. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/679
* **Remove empty anomaly-detection report directories** - Fixed issue where analyzing small projects creates empty anomaly-detection report directories (e.g., `Java_Artifact`, `Java_Package`, `Typescript_Module`, `SCIP_SemanticCodeIndexArtifact`). Added cleanup pass after detail reports complete to remove empty abstraction-level directories while preserving parent directory for summary report. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/679
* **Remove empty archetype report directories** - Fixed issue where analyzing small projects without certain code types creates empty archetype report directories. Added final cleanup pass on report directory after all detail reports complete but before finalization, removing all empty abstraction-level directories. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/679

## v5.0.0 - Multi-language SCIP support and reactivated git log import

### ✨ Highlights

* **SCIP multi-language analysis** — The [Semantic Code Intelligence Protocol (SCIP)](https://scip-code.org) is now fully integrated across all analysis domains. Analyze **Python, C++, Go, Rust, TypeScript, and Java** source code using pre-built `.scip.json` index files. These domains support SCIP data: anomaly detection, archetypes, cyclic/external/internal dependencies, graph algorithms, node embeddings and overview. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/613 and subsequent pull requests.
* **`--skip-jqassistant` for pure SCIP analysis** — Skip jQAssistant entirely for SCIP-only workflows. The java domain is automatically excluded, and git history is imported via `git log` CSV export. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/627, https://github.com/JohT/code-graph-analysis-pipeline/pull/670.
* **Git log import reactivated and improved** — Full (`full`) and aggregated (`aggregated`) `git log` CSV imports are re-enabled and enhanced. This is the default git data source for SCIP workflows. SCIP source files are now linked to Git history nodes for combined analysis. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/661, https://github.com/JohT/code-graph-analysis-pipeline/pull/662, https://github.com/JohT/code-graph-analysis-pipeline/pull/663.

### 🚀 Features

#### SCIP Multi-language Analysis

* **SCIP index import domain** (`domains/scip-index-import/`) — New domain that converts `.scip.json` index files to Neo4j import CSVs and enriches the graph. Supports Go, Java, TypeScript, Rust, C++, Ruby, Python, C#. Triggered automatically by `analyze.sh` when `indices/*.scip.json` files exist. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/613
* **SCIP support in internal dependencies** — Path finding, topological sort, and dependency analysis extended for SCIP index data. Anonymous inner classes detected automatically. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/631
* **SCIP support in cyclic dependencies** — Cyclic dependency detection now works with SCIP index data. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/649
* **SCIP support in external dependencies** — External dependency analysis now works with SCIP index data. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/650
* **SCIP support in archetypes** — Authority, bottleneck, and hub archetype detection now works with SCIP index data. Exploration notebook added. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/653
* **SCIP support in overview** — Overview domain reports now work with SCIP index data. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/658
* **SCIP support in anomaly detection** — Anomaly detection domain now works with SCIP index data. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/664
* **SCIP file nodes linked to Git history** — SCIP-indexed source files are linked to Git history nodes, enabling combined code structure and evolution analysis. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/662
* **SCIP shadow type cleanup** — Enrichment queries added to clean up shadow type nodes and fix missing connections when multiple SCIP indices are combined. Version mismatch detection added. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/671
* **SCIP Java pipeline demo and smoke test** — End-to-end GitHub Actions pipeline for Java SCIP analysis without jQAssistant, used as an internal smoke test and demo. `installScipCli.sh` moved to `domains/scip-index-import/examples/`. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/675

#### Git History

* **Full git log import re-enabled and enhanced** — Full git log CSV import (`IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT=full`) re-enabled and set as the default for `--skip-jqassistant` workflows. Enhanced with enrichment queries and improved performance. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/661
* **Aggregated git log import reactivated** — Monthly-grouped git log import (`aggregated`) re-enabled with improved query performance and logging. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/663

#### Analysis

* **Topological sort and path finding via strongly connected components** — Strongly connected component (SCC) detection now untangles cycles before topological sort and longest-path calculations, producing correct results for cyclic graphs. Path finding output column names changed — see [MIGRATION.md](./MIGRATION.md). by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/630
* **`--skip-jqassistant` automatically excludes java domain** — The java domain has no SCIP-based reports and is excluded when `--skip-jqassistant` is set without an explicit `--domain` selection. Override with `--domain java`. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/670

### 🐛 Bug Fixes

* **SCIP inner type dependencies fixed** — Inner type references (e.g., `Cache#EntryListener#`) are now correctly preserved instead of being collapsed to their enclosing type. Applies across all SCIP-supported languages. Regression tests added. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/643
* **SCIP sibling inner class dependencies fixed** — Dependencies between inner types in the same file (e.g., `WorkPackage$BatchProcessingEntry` depending on `WorkPackage$ProcessingEntry`) are now captured. Regression tests added. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/643
* **SCIP inheritance and implementation dependencies captured** — The conversion script now processes `symbols[].relationships` with `is_implementation: true` to capture type dependencies from interface inheritance and class implementations. Regression tests added. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/643
* **SCIP dependency property enrichment fixed** — Fixed incorrect incoming/outgoing dependency counts for SCIP index data. Added weighted dependency counts. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/643
* **SCIP cross-module internal type detection fixed** — Fixed internal type detection for types using truncated symbol format (no `symbol_roles` in occurrence entries). Regression tests and documentation added. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/674

### 📋 Known Limitations - Documented

* **Generic type parameters and type annotations** — SCIP indexers do not capture type references in generic type parameters or complex type annotations (e.g., `<T extends ProcessingContext>`). See [SCIP.md Known Limitations](SCIP.md#generic-type-parameters-and-type-annotations) for details.
* **Additional SCIP limitations identified** — Static factory method return types, lambda inferred parameter types, type inference (ternary/`var`), and field types used only as method arguments are not captured as dependencies by SCIP indexers. See [SCIP.md Known Limitations](SCIP.md#static-factory-method-return-types) for details.

### ⚠️ Breaking Changes

See [MIGRATION.md](./MIGRATION.md) for full migration steps.

* **Path finding query output columns changed** — `Path_Finding_5_*.csv` and `Path_Finding_6_*.csv`: `sourceProject` renamed to `source.projectName`, `sourceScan` column removed. Strongly connected component detection added.
* **Node Embeddings FastRP report filename corrected** — `*_Label_Random_Projection.csv` renamed to `*_Fast_Random_Projection.csv`.
* **New `CHANGED_TOGETHER_WITH` relationships from git log** — Full git log import now creates `(:File)-[:CHANGED_TOGETHER_WITH]->(:File)` relationships.

## v4.0.2 Add projectName property to code unit nodes

### 🎨 Improvements

* **`projectName` property enriched on code unit nodes** — Java and TypeScript code unit nodes now receive a `projectName` property during enrichment, simplifying Cypher queries. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/622

## v4.0.1 Improve charts to look more similar to previous Jupyter notebook charts and add pipeline to validate Jupyter notebooks

### 🎨 Improvements

* **Python charts improved** — Python charts now look more similar to the previous Jupyter notebooks with improved visual presentation by @JohT
* **Jupyter notebook validation pipeline** — Add pipeline to quickly validate Jupyter notebooks by @JohT
* **Python dependency improvements** — Add `nbformat` library for plotly support in Jupyter notebooks and remove `setuptools` dependency since opentsne is removed by @JohT

## v4.0.0 - Vertical slice domains, uv as Python package manager, Jupyter removed

### ✨ Highlights

* **Vertical slice domains**: Nine self-contained analysis domains are now the primary way to run analysis. Each domain owns its Cypher queries, scripts, charts, and templates. New domains: `internal-dependencies`, `git-history`, `java`, `overview`, `graph-algorithms`, `node-embeddings`, `archetypes`, `cyclic-dependencies` and `neo4j-management` (see details below).
* **`analyze.sh` gains `--exclude-domain` and `--help`**: Skip specific domains without modifying the pipeline.
* **`uv` replaces `venv`/`conda` as default Python package manager**: `pyproject.toml` + `uv.lock` replace `requirements.txt`. Set `PYTHON_PACKAGE_MANAGER=conda` to keep using conda.
* **Jupyter pipeline removed**: Jupyter notebook execution (`--report Jupyter`), nbconvert and with that PDF reports are removed from the pipeline. The 25 `explore/` notebooks remain for interactive use only.

### 🚀 Features

#### New Analysis Domains

* **`domains/internal-dependencies/`** — Internal dependency analysis (packages, artifacts, types, TypeScript modules, NPM packages) combining internal deps, path finding, and topological sort. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/552
* **`domains/git-history/`** — Full git history analysis (change frequency, churn, coupling). by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/559
* **`domains/java/`** — Java artifact and type metrics, including artifact dependency graphs. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/568
* **`domains/overview/`** — High-level project overview reports. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/574
* **`domains/graph-algorithms/`** — Graph algorithm results (PageRank, community detection, centrality). by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/573
* **`domains/node-embeddings/`** — Node embedding generation and analysis. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/572
* **`domains/archetypes/`** — Authority, Bottleneck, and Hub archetype detection, split out from `anomaly-detection`. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/580
* **`domains/cyclic-dependencies/`** — Cyclic dependency detection and SVG visualizations of top cycles, split out from `internal-dependencies`. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/581

#### New Technical Domains

* **`domains/neo4j-management/`** — All Neo4j lifecycle scripts (install, configure, start, stop) and configuration templates. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/555

#### CLI & Workflow

* Add `--keep-running` option to `analyze.sh` to skip Neo4j stop/start between repeated runs by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/552
* Add `--exclude-domain` argument (comma-separated) to skip specific domains by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/578
* Add `--help` flag to `analyze.sh` by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/578
* Add `run-all-domains` and `exclude-domain` inputs to GitHub Actions public workflow by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/578

#### Python & Tooling

* Migrate to `uv` as primary Python package manager: `pyproject.toml` + `uv.lock` replace `requirements.txt`, `scripts/activateUvEnvironment.sh` replaces `scripts/activatePythonEnvironment.sh` by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/584
* Add `PYTHON_PACKAGE_MANAGER` environment variable (`uv` default, `conda` supported) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/584
* Add `python-package-manager` input to GitHub Actions public workflow by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/584

#### Documentation

* Add Graphviz-based process flow diagrams for `analyze.sh` orchestration and getting-started workflow under `scripts/analysis/` and embed them into `README.md`, `COMMANDS.md`, and `GETTING_STARTED.md` by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/587

#### Other

* Add `domains/internal-dependencies/` Object-oriented design metrics, visibility metrics, and word cloud reports by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/566
* Move reference docs to repo root: `SCRIPTS.md`, `CYPHER.md`, `ENVIRONMENT_VARIABLES.md` by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/555
* Add `AGENTS.md` at repo root and coding agent instruction files under `.github/instructions/` by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/564
* Add `cyclicDependenciesVisualization.sh` generating SVG graphs of the top 5 cyclic dependency clusters by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/581
* Make all domain summary Markdown templates compact and LLM-context-friendly (2-column `| Plot | Purpose |` layout) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/585
* Extend `runTests.sh` to discover and run test scripts in `domains/` subdirectories by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/555

### ⚠️ Breaking Changes

* **Output directory changes** — Multiple report output paths have changed; see [MIGRATION.md](./MIGRATION.md) for the full mapping.
* **Python package manager** — Default changes from `conda` to `uv`. `USE_VIRTUAL_PYTHON_ENVIRONMENT_VENV` is ignored (deprecated). `PYTHON_ENVIRONMENT_FILE` is removed. GitHub Actions users: omit `use-venv_virtual_python_environment: true` or replace it with `python-package-manager: 'uv'` (uv is the new default); former conda users (previously relying on `use-venv_virtual_python_environment: false`) must now set `python-package-manager: 'conda'` explicitly.
* **Jupyter pipeline removed** — `--report Jupyter` is no longer available. `ENABLE_JUPYTER_NOTEBOOK_PDF_GENERATION` and `JUPYTER_NOTEBOOK_DIRECTORY` environment variables are removed. GitHub Actions `jupyter-pdf` input is removed.
* **Cyclic dependencies domain split out** — Cyclic dependency CSVs move from `reports/internal-dependencies/*/Cyclic_Dependencies*.csv` to `reports/cyclic-dependencies/*/`.
* **Archetypes domain split out** — Neo4j node properties `Mark4TopAnomalyAuthority`, `Mark4TopAnomalyBottleneck`, `Mark4TopAnomalyHub` renamed to `Mark4TopArchetypeAuthority`, `Mark4TopArchetypeBottleneck`, `Mark4TopArchetypeHub`. Rank properties `anomalyAuthorityRank`, `anomalyBottleneckRank`, `anomalyHubRank` renamed to `archetypeAuthorityRank`, `archetypeBottleneckRank`, `archetypeHubRank`.
* **Neo4j configuration templates moved** — Templates moved from `scripts/configuration/` to `domains/neo4j-management/configuration/`.

### 🗑️ Removed

* `scripts/activatePythonEnvironment.sh` — replaced by `scripts/activateUvEnvironment.sh` by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/584
* `requirements.txt` — replaced by `pyproject.toml` + `uv.lock` by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/584
* `USE_VIRTUAL_PYTHON_ENVIRONMENT_VENV` environment variable (deprecated, ignored with warning) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/584
* `PYTHON_ENVIRONMENT_FILE` environment variable by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/584
* `--report Jupyter` pipeline option by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/577
* `scripts/reports/compilations/JupyterReports.sh`, `scripts/executeJupyterNotebook.sh`, `scripts/executeJupyterNotebookReport.sh` by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/577
* `ENABLE_JUPYTER_NOTEBOOK_PDF_GENERATION` and `JUPYTER_NOTEBOOK_DIRECTORY` environment variables by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/577
* GitHub Actions `jupyter-pdf` input by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/577
* Legacy internal-dependencies, path-finding, topology, git-history, and java reports and notebooks (replaced by domain equivalents) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/552, https://github.com/JohT/code-graph-analysis-pipeline/pull/559, https://github.com/JohT/code-graph-analysis-pipeline/pull/568

## v3.5.0 Select analysis domain and npm dev dependency awareness

### ✨ Highlight

* Add `--domain` option to `analyze.sh` for domain-specific analysis by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/551
  * Now you can use --domain to run analysis for a single domain (vertical slice), skipping core reports and other domains. This enables focused, domain-specific analysis that's faster and more resource-efficient. The option works with --report to further narrow the scope (e.g. --domain anomaly-detection --report Csv), and is available in both the CLI and GitHub Actions workflow.

### 🚀 Features

* Distinguish between dev and non dev NPM package dependencies by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/547
* [Add Neo4j-latest-low-memory-continue-on-scan-errors profile for troubleshooting](https://github.com/JohT/code-graph-analysis-pipeline/pull/547/commits/b8ab8b6845bfdb9db7c3c09765cf9bafe4728f3d) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/547

### ⚙️ Optimizations

* [Scan npm package.json before Typescript code](https://github.com/JohT/code-graph-analysis-pipeline/pull/547/commits/b43da5fe87ee2cb48ff778690d33fc1905856e8e) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/547
  * This fixes the data dependent XOException where jqassistant-typescript-plugin creates multiple :File nodes with the same fileName property, leading to an exception in jqassistant-npm-plugin

### 📦 Dependency Updates

* Update dependency @hpcc-js/wasm-graphviz-cli to v1.8.8 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/543
* Update actions/cache digest to 6682284 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/542
* Update jQAssistant TypeScript Plugin to v1.4.4 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/550
* Update dependency remix-run/react-router to v7.13.2 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/549
* Update dependency neo4j/graph-data-science to v2.27.0 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/545

## v3.4.0 NPM package insights and modularized external dependencies analysis

### ✨ Highlight

* [Analyze npm package dependencies](https://github.com/JohT/code-graph-analysis-pipeline/pull/539/commits/ea6d2db0c8877fc1e7ac8f116876c505361c6dca): Adds NPM package-level dependency analysis alongside the existing TypeScript module analysis. Initially implements longest dependency-path detection and topological sorting to provide a fast, package-level overview of the project's architecture and dependency chains. By @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/539

### 🚀 Features

* [Add external dependencies analysis modularized as domain](https://github.com/JohT/code-graph-analysis-pipeline/pull/538/commits/3ee0a10421f46d410375801b505886bae8f5413a): The new external-dependencies "domain" (vertical-slice) packages Cypher queries, CSV/Markdown report generation, and Python-based SVG chart generation for analyzing external dependency usage for Java and TypeScript codebases. By @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/538
* [Modularize Neo4j configuration and support profile changes](https://github.com/JohT/code-graph-analysis-pipeline/pull/535/commits/e582aaa2a3f51afc3f6026b20f99475983a12c2f): With `useNeo4jHighMemoryProfile.sh` you can now switch to the new high memory profile without redoing the whole analysis. This is helpful when you reach memory limits within your first analysis attempt and want to fix that in a simple way. By @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/535

### ⚙️ Optimizations

* [Add TypeScript module project info to longest path visualization](https://github.com/JohT/code-graph-analysis-pipeline/pull/539/commits/d53826ce56126be17340cf900f88a38ffbaadbe2) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/539
* [Add batch sizes to all transactional write operations for memory management](https://github.com/JohT/code-graph-analysis-pipeline/pull/539/commits/d32fbe64b2088ec73576f1f579910709a34e00b6) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/539
* [Improved fail-fast when running all tests](https://github.com/JohT/code-graph-analysis-pipeline/pull/535/commits/052c0e20cd091d8af5714e050335b5173e0a4dac) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/535
* [Support direct and sourced test runs](https://github.com/JohT/code-graph-analysis-pipeline/pull/535/commits/53721dc45f19443473e97173acbfd7f32ffe95b4): You can now run each test case directly without getting an error that the script needs to be sourced. By @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/535

### 🛠 Fixes

* [Fix wrong denominator for external module usage](https://github.com/JohT/code-graph-analysis-pipeline/pull/538/commits/4315584a95dceecff4721d317e48d77647d6c31c) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/538
* [Fix misleading project scoped percentage](https://github.com/JohT/code-graph-analysis-pipeline/pull/538/commits/13fc50841e9966362fbe2bdd96855f78c8a61db3) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/538
* [Fix missing cases in external package usage](https://github.com/JohT/code-graph-analysis-pipeline/pull/538/commits/70128faddfdb8fb41bc3877a13543b96c7691578) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/538
* [Avoid self-loops in CHANGED_TOGETHER_WITH edges](https://github.com/JohT/code-graph-analysis-pipeline/pull/539/commits/47fb79c8c3b98d35369279815238077bba0fbd3b) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/539
* [Fix temporary directory name in maven test](https://github.com/JohT/code-graph-analysis-pipeline/pull/535/commits/8faf9c2ebf2cf6a3a80772075d6f2b514bf0744b) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/535
* [Fix documentation grammar issues](https://github.com/JohT/code-graph-analysis-pipeline/pull/535/commits/68c78123684f401228ba663c57fe7ca868a308e5) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/535

### 📦 Dependency Updates

* Update actions/setup-node action to v6.3.0 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/536
* Update dependency AxonFramework/AxonFramework to v5.0.3 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/531

## v3.3.2 Add Strongly Connected Components Detection + Stability Fixes

### 🚀 Features

* [Add strongly connected components community detection](https://github.com/JohT/code-graph-analysis-pipeline/pull/534/commits/40999467686cce303f76f3db880ebf2372b7f82c) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/534
* [Add high-memory profile for large codebases](https://github.com/JohT/code-graph-analysis-pipeline/pull/529/commits/56cb4a4845e7b05a077798a03d6687b450920efb): This new profile configures Neo4j to use more memory (24 GB heap, 18 GB transaction memory, 3 GB page cache) and is intended for large codebases. By @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/529

### ⚙️ Optimizations

* [Remove weight property for weakly connected components](https://github.com/JohT/code-graph-analysis-pipeline/pull/534/commits/94648f7f320acd3e1545b8285f3d88290e302d28) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/534
* Remove workaround for npm packages by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/533
* [Add test that verifies file name references](https://github.com/JohT/code-graph-analysis-pipeline/pull/529/commits/4b0c3744dc853914e313113b422d1b9ed2a2b0ee): Some of the bugs below were caused by misspelled file name references. This new test checks the scripts and fails if referenced Cypher or YAML files are missing. By @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/529

### 🛠 Fixes

* [Fix typos in weakly connected components estimation](https://github.com/JohT/code-graph-analysis-pipeline/pull/534/commits/4b211a11ebaa790c3fa8e65fea31678281eedabe) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/534
* Fix TypeScript module `DEPENDS_ON` loop and missing weights by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/532
* [Disable usage reports by default](https://github.com/JohT/code-graph-analysis-pipeline/pull/529/commits/8ebe2487c2ad27a0863b725601c208b4ebcaffb1): `dbms.usage_report.enabled=false` is now added to the configuration to explicitly disable usage reporting.
* [Fix typo in module dependency relationship name](https://github.com/JohT/code-graph-analysis-pipeline/pull/529/commits/4e7bfe3c287472e1d99baef8d44b8d0994deea73) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/529
* [Fix incorrect jqassistant config file name](https://github.com/JohT/code-graph-analysis-pipeline/pull/529/commits/dc623353c8a927506b0d3f8516b245dfc70e2b32) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/529
* [Fix Cypher file name for setting degreeRank properties](https://github.com/JohT/code-graph-analysis-pipeline/pull/529/commits/e3cbe9dc77735bb042402b66191c5bd4dab087be) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/529
* [Verify missing Git:File property createdAtEpoch](https://github.com/JohT/code-graph-analysis-pipeline/pull/529/commits/baa2356ba96e0866dec45bdb713e69389dce5a70) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/529
* [Fix misspelled Cypher file in anomaly detection for TypeScript](https://github.com/JohT/code-graph-analysis-pipeline/pull/529/commits/e5253393f3a47378369301189ac0f2bf08b0a0e1) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/529
* [Fix overwritten cardinality when updating existing module dependencies](https://github.com/JohT/code-graph-analysis-pipeline/pull/529/commits/9aa6d95a03857ad3befe3e780dcc3f691b85163d) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/529

### 📦 Dependency Updates

* Update actions/setup-node action to v6.2.0 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/521
* Update Neo4j and APOC to 2026.01.4 (major) by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/522
* Update dependency pip to v26 [SECURITY] by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/515
* Update dependency neo4j/graph-data-science to v2.26.0 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/524
* Update dependency pip to v26.0.1 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/525
* Update python-machine-learning-libs by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/481
* Update dependency nbconvert to v7.17.0 [SECURITY] by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/519
* Update dependency neo4j to v6 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/505
* Update dependency remix-run/react-router to v7.13.1 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/527
* Update dependency @hpcc-js/wasm-graphviz-cli to v1.8.7 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/530

## v3.3.1 Topological Sort Correction and Report Upgrades for Anomaly Detection

### 🛠 Fix

* Fix topological sort only applied to connected components of one member type by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/516

### 🚀 Feature

* [Add overall graph projection statistics to anomaly detection reports](https://github.com/JohT/code-graph-analysis-pipeline/pull/516/commits/ed63d69a1444b18cf166572c3eb7aff79787ac2e) in https://github.com/JohT/code-graph-analysis-pipeline/pull/516

### 📦 Dependency Updates

* Update dependency remix-run/react-router to v7.13.0 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/507
* Update actions/cache digest to cdf6c1f by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/509
* Update dependency AxonFramework/AxonFramework to v5.0.2 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/514
* Update dependency @hpcc-js/wasm-graphviz-cli to v1.8.6 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/513
* Update dependency com.buschmais.jqassistant.cli:jqassistant-commandline-neo4jv5 to v2.9.0 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/518
* Update actions/checkout digest to de0fac2 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/517
* Update python-visualization-libs by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/495

## v3.3.0 Improved Anomaly Detection with Architectural Code Metrics

### 🚀 Improved Anomaly Detection with Architectural Code Metrics

* Introduces new anomaly detection features based on code semantics and graph structure, including abstractness (Robert C. Martin metrics) and weakly/strongly connected components.
* Refines abstractness modeling by weighting abstract classes at 70%, better reflecting real-world inheritance and implementation patterns.
* Adds hierarchical and architectural insights via topological ordering of strongly connected components, enabling layer-based analysis of code dependencies.
* Improves data quality by automatically removing constant, non-informative features during data preparation.

### 📦 Dependency Updates

* Update dependency @hpcc-js/wasm-graphviz-cli to v1.8.4 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/510
* Update dependency com.buschmais.jqassistant.cli:jqassistant-commandline-neo4jv5 to v2.9.0-RC1 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/506
* Update conda-incubator/setup-miniconda digest to fc2d68f by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/512
* Update actions/setup-java digest to be666c2 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/511

## v3.2.0 Improved node embeddings

### 🚀 New Features

* Improve Node Embeddings by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/503 for Java & TypeScript demos
  * Introduced GraphSAGE node embedding algorithm
  * Added UMAP-based projections (replacing t-SNE; removed related dependencies)
  * Improved embedding comparison plots with better coloring and annotations
  * Integrated community metrics directly into embedding visualizations
  * Optimized projection creation performance for faster analysis

### 📦 Dependency Updates

* Update Neo4j and APOC to 2025.11.2 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/500
* Update dependency typing-extensions to v4.15.0 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/499
* Update dependency neo4j/graph-data-science to v2.24.0 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/496
* Update dependency renovate to v42 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/502
* Update dependency @hpcc-js/wasm-graphviz-cli to v1.8.1 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/501
* Update dependency renovate to v42.71.0 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/504

## v3.1.2 Enhanced Anomaly Detection and Dependency Metrics

### 🚀 New Features

#### 📊 CSV Query Reports for Anomaly Detection

By @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/485

* Added CSV query reports to anomaly detection outputs.
* For every node with an `anomalyScore`, a corresponding `anomalyRank` is now generated.
* Introduced `TopAnomalies.csv`, listing the highest-anomaly nodes of the same kind.
* Included `AnomalyArchetypeTopOutlier.csv` and `AnomalyArchetypeTopBridge.csv`, now aligned with the other archetype reports.

#### 📦 Automatic JavaScript Dependency Installation

By @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/486

* JavaScript dependencies are now installed automatically when cloning a source repository.
* When the reusable GitHub Actions workflow is triggered with the `source-repository` input, dependencies are installed as needed.
* Supports npm, pnpm, and yarn.

#### 📈 Enhanced Anomaly Detection Distributions

By @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/497

* Improved feature distribution plots for anomaly detection.
* Added degree distribution plots, including outlier examples for better insight.

#### 🔗 New Connectivity Metrics for Code Nodes

By @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/497

* `dependencyDegree` — Sum of `incomingDependencies` and `outgoingDependencies`.
* `dependencyDegreeWeighted` — Sum of `incomingDependenciesWeight` and `outgoingDependenciesWeight`.
* `dependencyDegreeRank` — Rank by degree (1 = highest degree, 2 = second highest, etc.).

### 📦 Dependency Updates

* Update dependency @hpcc-js/wasm-graphviz-cli to v1.8.0 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/484
* Update GitHub Artifact Actions (major) by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/491
* Update dependency matplotlib to v3.10.8 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/483
* Update dependency markdown-link-check to v3.14.2 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/476
* Update conda-incubator/setup-miniconda digest to 8352349 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/487
* Update pnpm/action-setup action to v4.2.0 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/488
* Update actions/cache action to v5 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/489
* Update actions/setup-node action to v6 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/490
* Update dependency remix-run/react-router to v7 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/493
* Update actions/checkout action to v6 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/492
* Update dependency neo4j/apoc by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/494

## v3.1.1 Ignore empty maven artifacts

### 🛠 Fix

* Ignore empty maven artifacts by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/482

### 📦 Dependency Updates

* Update dependency plotly to v6.5.0 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/479
* Update dependency AxonFramework/AxonFramework to v5 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/410

## v3.1.0 New Input Parameters for Maven Artifacts and Git Repositories

### 🚀 New Features

#### Input Parameters for Maven Artifacts

You can now analyze already published Maven artifacts without manually downloading and uploading them. Simply provide comma-separated Maven coordinates via the new `maven-artifacts` input parameter.

#### Input Parameters for Git Source Repositories

Including a repository's Git history or adding a repo to the `source` folder is now much easier. Use the new parameters to automatically clone a repository as part of the workflow:

* `source-repository`
* `source-repository-branch`
* `source-repository-history-only`

These options eliminate manual repository downloads and enable more automated, repeatable analyses. Details see https://github.com/JohT/code-graph-analysis-pipeline/pull/477

### 📦 Dependency Updates

* Update dependency @hpcc-js/wasm-graphviz-cli to v1.7.0 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/478
* Update actions/setup-java digest to f2beeb2 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/480

## v3.0.2 Machine Learning Insights with improved documentation

### 🚀 Feature

* [Add anomaly detector input feature visualization](https://github.com/JohT/code-graph-analysis-pipeline/pull/474/commits/a53aa52deca0a9a6193e7dcff4c2157ddd0a716c) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/474
  * Adds a 2D scatter plot that projects the Isolation Forest model's input features into two dimensions and highlights detected anomalies in red — so you can "see what the anomaly detector sees."

### 📖 Documentation

* [Add pipeline architecture overview to Markdown summary report](https://github.com/JohT/code-graph-analysis-pipeline/pull/474/commits/98c842564291b63ede4d9ab5aac6e9b67bce68f0) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/474
  * The report now includes an appendix section with a visualization of the anomaly detection pipeline architecture.

### 📦 Dependency Updates

* Update dependency neo4j/graph-data-science to v2.23.0 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/473
* Update dependency remix-run/react-router to v6.30.2 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/472
* Update actions/checkout digest to 93cb6ef by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/475

## v2.1.4

### 🛠 Fix

* [Remove debug prints](https://github.com/JohT/code-graph-analysis-pipeline/commit/4d0a419dc4344e1008ad9d08f8a572421758b191)

## v2.1.3

### 🚀 Feature

* Improve git history rendering by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/371
* Add git history csv reports by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/372
  * Add git history CSV reports ([7ea6c28](https://github.com/JohT/code-graph-analysis-pipeline/pull/372/commits/7ea6c2823bdf0bda4012e13a629d5f29fd8a86c3))
  * Use PREPARE_CONDA_ENVIRONMENT to fully skip conda ([2d0b800](https://github.com/JohT/code-graph-analysis-pipeline/pull/372/commits/2d0b800c48beb80164dd9a5c8f5d145d6923b991))

### 🛠 Fix

* Fix missing pairwise changed dependencies by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/368
  * Calculate p-values only if there are enough samples ([71d3519](https://github.com/JohT/code-graph-analysis-pipeline/pull/368/commits/71d3519d50c7336e083841aaada0f3d8619fd0ec))
* Fix git commitCount to only contain unique hashes ([14dceef](https://github.com/JohT/code-graph-analysis-pipeline/pull/372/commits/14dceef6c7eb38a376606a068b484f917cf8551b)) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/372

### 📦 Dependency Updates

* Update jQAssistant TypeScript Plugin to v1.4.0-M2 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/364
* Update dependency com.buschmais.jqassistant.cli:jqassistant-commandline-neo4jv5 to v2.7.0-RC1 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/366
* Update actions/setup-java digest to c5195ef by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/365

## v2.1.2

### 🚀 Feature

[Compare pairwise changed files with their dependency weights](https://github.com/JohT/code-graph-analysis-pipeline/pull/362/commits/7e5886904bcfe503a73dfba654aa972418f064b0) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/362:  
The [GitHistoryGeneral.ipynb](https://github.com/JohT/code-graph-analysis-pipeline/blob/cb47f814332f517807b9e144df352f68146cddfe/jupyter/GitHistoryGeneral.ipynb) notebook now includes a section that analyzes pairwise file changes alongside their code dependencies (e.g., imports). It calculates correlations, p-values, and visualizes the results using a scatter plot.

### 🛠 Fix

[Fix missing git changes due to not reliably present label](https://github.com/JohT/code-graph-analysis-pipeline/pull/362/commits/5242804ad517b82b928e7ebd87c9d64b1d2f8a0e) by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/362

### 📦 Dependency Updates

* Update Node.js to v23.11.0 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/355
* Update dependency com.buschmais.jqassistant.cli:jqassistant-commandline-neo4jv5 to v2.7.0-M1 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/359
* Update Neo4j and APOC to 5.26.5 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/360
* Update dependency JohT/open-graph-data-science-packaging to v2.13.4 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/361

## v2.1.1

### 🚀 Features

* Auto update Conda Environment by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/353
  * [Update conda environment if its outdated compared to the `environment.yml`](https://github.com/JohT/code-graph-analysis-pipeline/pull/353/commits/7f5b2811963b94631d7bb4ef4da57bad98a8f0d4): Previously, Jupyter notebooks failed to import libraries that had been added lately. An already existing Conda environment "codegraph" was sufficient, even it was outdated. Now, it will automatically be updated if necessary so that there are no more import errors. 
  * [Add PREPARE_CONDA_ENVIRONMENT to skip Conda environment setup](https://github.com/JohT/code-graph-analysis-pipeline/pull/353/commits/f13df113a691b55168dbc02cf5b94d5d838b688e): Previously, Conda environment activation was skipped when the `codegraph` environment was already active. Now, `PREPARE_CONDA_ENVIRONMENT="false` needs to be set additionally to explicitly skip that part. This is needed in GitHub Action pipelines because `conda init` doesn't work as expected but is taken care of by [setup-miniconda](https://github.com/marketplace/actions/setup-miniconda#important).
  * [Introduce script testing](https://github.com/JohT/code-graph-analysis-pipeline/pull/353/commits/7b735b0abfa037e090580ca5e5cfc80835b80e16): The first (for now framework-free) script test is implemented in the pipeline 🎉.

* Improve git history treemap visualizations and uncover pairwise changed files by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/352
  * [Add CHANGED_TOGETHER_WITH edge for git file nodes](https://github.com/JohT/code-graph-analysis-pipeline/pull/352/commits/10e202e45e5d4ba602b6023277f63ddf60c97f2e): With this change, there is now the new relationship `CHANGED_TOGETHER_WITH` between `File` nodes (git as well as code) including a property `commitCount` on how often they were changed together. This adds an additional way of uncovering dependencies of files, besides code dependencies via imports.

### 📈 Reports

* Improve git history treemap visualizations and uncover pairwise changed files by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/352
  * [Add plot highlighting directories with very few authors](https://github.com/JohT/code-graph-analysis-pipeline/pull/352/commits/46290acd5451ce7e4628f118cd67846bc47e535d)
  * [Add treemap plot that shows commit counts of pairwise changed files](https://github.com/JohT/code-graph-analysis-pipeline/pull/352/commits/30349a77160acd1cde612c199c74b3c67f4cafdb): Now you can additionally see which areas in the code base where changed in conjunction with at least one other file.

### ⚙️ Optimizations

* Auto update Conda Environment by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/353
  * [Improve change file detection](https://github.com/JohT/code-graph-analysis-pipeline/pull/353/commits/41260dfb02dc6ed7f4f3ff88ff463330b809efd3): 
    * Log output is now colored (red = error, dark grey = info)
    * Given `--paths` are now validated
    * File statistics are now correctly extracted for MacOS and Linux

* Improve git history treemap visualizations and uncover pairwise changed files by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/352
  * [Change default svg rendering size to 1080x1080](https://github.com/JohT/code-graph-analysis-pipeline/pull/352/commits/b898b1611717497e2176b368db8ab5bd27a017e8)

### 🛠 Fixes

* Auto update Conda Environment by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/353
  * [Defer download URL check for offline mode](https://github.com/JohT/code-graph-analysis-pipeline/pull/353/commits/a1d141fee5398fd32c57a453c39aa78f40b63d2c): Previously, it was not possible to get an artifact from the download script in offline mode, even if it had already been downloaded and ready to use in the cache. This is now resolved by deferring the check of the URL until right before the actual download, since it needs an internet connection.
  * [Fix wrong variable for Jupyter notebook directory](https://github.com/JohT/code-graph-analysis-pipeline/pull/353/commits/59571c42f9b7c2f9bbb67554a08c1643deb56bb4): Conda environment creation still used an old variable from another file that kept working since these files are called consecutively. However, can break easily and is now resolved.

### 📦 Dependency Updates

* Update actions/download-artifact digest to 95815c3 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/351
* Update actions/cache digest to 5a3ec84 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/350

## v2.1.0 (2025-03-22) Public GitHub Actions Workflow, GraphViz Visualization and Git History Treemaps

For all details see: https://github.com/JohT/code-graph-analysis-pipeline/releases/tag/v2.1.0

### 🚀 Features

* Graph Visualization with GraphViz by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/301
* Provide re-useable public workflow for code graph analysis by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/306
* Add retention-days parameter to analysis workflows by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/310
* Remove "results" directory in favor of the new separate code-graph-analysis-examples repository by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/317

### 📈 Reports

* Add git history file overview treemap by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/323

### ⚙️ Optimization

* Minimize Neo4j transaction log disk space utilization by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/294
* Provide low memory profile by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/303
* Add renovate preset to update the public reusable GitHub Workflow by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/312
* Migrate renovate config by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/313
* Improve Documentation by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/349

### 🛠 Fixes

* Fix renaming issues and missing hidden files by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/307
* Improve Logging by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/319
* Further improve logging by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/320

## v2.0.0 (2024-12-15) TypeScript Source Code Analysis

For all details see: https://github.com/JohT/code-graph-analysis-pipeline/releases/tag/v2.0.0

### 🌟 Highlights 🌟

* ✨[TypeScript](https://github.com/jqassistant-plugin/jqassistant-typescript-plugin) ✨ Source Code Analysis (experimental)
* [Git](https://github.com/kontext-e/jqassistant-git-plugin) data included
* [Npm package.json](https://github.com/jqassistant-plugin/jqassistant-npm-plugin) data included
* Multiple source folders
* Symbolic links
* Incoming and Outgoing dependencies considering Java subpackages
* [Path finding algorithms](https://neo4j.com/docs/graph-data-science/current/algorithms/pathfinding) reports
* [Bridges](https://neo4j.com/docs/graph-data-science/current/algorithms/bridges) centrality algorithm report
* JavaEE and Spring REST endpoint reports

### 🚀 Features

* Skip analysis for empty projections by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/114
* Small Improvements by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/117
* Incoming and outgoing package dependencies with sub packages by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/124
* Introduce Typescript Analysis by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/112
* Separate report reference documentation generation by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/143
* Add optional data validation before Jupyter notebook execution. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/144
* Assure that t-SNE perplexity parameter is lower than the sample size for small graphs by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/147
* Use pnpm as package manager for react-router by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/148
* Migrate from sklearn.manifold TSNE to openTSNE for visualizing node embeddings by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/155
* Provide script to import git log as csv by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/157
* Add parent git commit nodes and connect them by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/159
* Use latest stable open graph-data-science version 2.6.7 by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/161
* Use latest stable open-graph-data-science version 2.6.8 by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/162
* Ignore duplicate Typescript analysis json files scan by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/173
* Fix missing declarationCount property on DEPENDS_ON relationships by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/183
* Add file distance to DEPENDS_ON relationships by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/184
* Support npm package.json files by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/185
* Add script to sort out external Java jar libraries. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/186
* Support multiple source directories by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/178
* Support Typescript scan for existing sources without clone by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/191
* Refine nodes and relationships for multi typescript project graphs by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/194
* Support scanning files outside "artifacts" and switch to plugin for git data by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/195
* Use Renovate to update jQAssistant plugins by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/198
* Fix error when tsconfig has file as reference path. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/200
* Improve useability by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/203
* Auto detect latest git tag if no version is specified by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/208
* Detect, mark and filter test related modules in Typescript analysis by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/209
* Improve file and npm relationships for Typescript projects by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/210
* Add statistics about resolved external Typescript modules by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/215
* Scan every Typescript source directory separately. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/224
* Support scanning large code bases by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/229
* Improvements for Typescript by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/231
* Support Typescript version numbers by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/223
* Scan each contained Typescript package when the scan of the whole source repository failed by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/244
* Fix missing support for dashes in profile names. by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/245
* Improve RESOLVES_TO relationships between external and internal Typescript modules by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/248
* Improve internal dependencies reports by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/255
* Fix minor Typescript issues by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/259
* Improve naming of external Typescript nodes by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/260
* Improve Typescript scanning and git import by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/265
* Improvements for large scala Typescript analysis by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/268
* Fix missing IS_IMPLEMENTED_IN relationship for Typescript declarations by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/277
* Fix broken link check using workaround by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/279
* Install Typescript project dependencies explicitly by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/280
* Update jQAssistant TypeScript Plugin to v1.3.2 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/282
* Add details to algorithm result code unit names by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/285

### 📈 Reports

* Add reports containing JavaEE and Spring REST resources  by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/102
* Add Graph visualizations for Typescript Modules  by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/142
* Add graph data science algorithms for Typescript by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/137
* Add external dependencies reports for Typescript by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/154
* Add internal dependencies reports for Typescript by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/167
* Add Overview reports by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/174
* Add visibility reports for Typescript by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/175
* Introduce path finding algorithm reports by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/216
* Add Bridges centrality algorithm report by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/283

## v1.0.1 (2023-12-16) Fix Graph Visualization

For all details see: https://github.com/JohT/code-graph-analysis-pipeline/releases/tag/v1.0.1

### ⚙️ Optimization

* Update and add old results by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/91
* Improve visualization error handling by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/89

### 🛠 Fixes

* Fix JavaScript Graph Visualization by running it after all CSV reports that write data into the Graph by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/89

### 📦 Dependency Updates

* Update dependency AxonFramework/AxonFramework to v4.9.1 by @renovate in https://github.com/JohT/code-graph-analysis-pipeline/pull/90

## v1.0.0 (2023-12-09) First major version release

### 🚀 Features

* Update to Neo4j v5 and jQAssistant CLI 2.0 by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/6
* Introduce explore mode to start a manual analysis by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/13/commits/53d60458589d5bfae07958fad57f0533f9eb9cb1
* Support for open packaged graph-data-science plugin by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/15
* Support query parameters by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/42

### 📈 Reports

* Graph Visualization by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/24
* Render visualization as png using puppeteer by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/26
* Add artifact reports by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/31
* Add node embeddings reports by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/47
* Add reports with metrics about detected communities by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/73
* Add java specific queries and reports by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/83

### 📖 Documentation

* Auto-generate reference documentation by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/22
* Bring documentation up-to-date by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/74

### ⚙️ Optimization

* Rename "package dependencies" to "internal dependencies" by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/12
* Separate artifacts and their download from the analysis by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/13
* Performance Tuning by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/19
* Update old analysis reports by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/23
* Parametrize Topological Sort by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/51
* Refine Community Detection by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/52
* Fail-fast approach for error handling by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/54
* Optimize centrality reports using in-memory mutate by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/55
* Optimize Similarity using in-memory mutation by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/60
* Minor improvements and refinements by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/88

### 🛠 Fixes

* Fix missing Jupyter reports by @JohT in https://github.com/JohT/code-graph-analysis-pipeline/pull/72

## v0.9.0 (2023-06-26) Initial Release Version

For all details see: https://github.com/JohT/code-graph-analysis-pipeline/releases/tag/v0.9.0

### 🚀 Features

* Analyze static code structure, dependencies, metrics, ...
* Fully automated [pipeline](./.github/workflows/public-analyze-code-graph.yml) from tool installation and artifact download to report generation
* Runtime and library independent automation using [shell scripts](./SCRIPTS.md)
* Comprehensive list of [Cypher queries](./CYPHER.md)
* Example Analysis for [AxonFramework](https://github.com/AxonFramework/AxonFramework)

### 📖 Jupyter Notebook Reports

* [External Dependencies](https://github.com/JohT/code-graph-analysis-examples/blob/main/analysis-results/AxonFramework/latest/external-dependencies-java/ExternalDependenciesJava.md) contains detailed information about external library usage ([Notebook](./domains/external-dependencies/explore/ExternalDependenciesJava.ipynb)).
* [Object Oriented Design Quality Metrics](https://github.com/JohT/code-graph-analysis-examples/blob/main/analysis-results/AxonFramework/latest/object-oriented-design-metrics-java/ObjectOrientedDesignMetricsJava.md) is based on [OO Design Quality Metrics by Robert Martin](https://api.semanticscholar.org/CorpusID:18246616) ([Notebook](./domains/internal-dependencies/explore/ObjectOrientedDesignMetricsJava.ipynb)).
* [Overview](https://github.com/JohT/code-graph-analysis-examples/blob/main/analysis-results/AxonFramework/latest/overview-java/OverviewJava.md) contains overall statistics and details about methods and their complexity. ([Notebook](./domains/overview/explore/OverviewJavaExploration.ipynb)).
* [Internal Dependencies](https://github.com/JohT/code-graph-analysis-examples/blob/main/analysis-results/AxonFramework/latest/internal-dependencies-java/InternalDependenciesJava.md) is based on [Analyze java package metrics in a graph database](https://joht.github.io/johtizen/data/2023/04/21/java-package-metrics-analysis.html) and also includes cyclic dependencies ([Notebook](./domains/internal-dependencies/explore/InternalDependenciesJava.ipynb)).
* [Visibility Metrics](https://github.com/JohT/code-graph-analysis-examples/blob/main/analysis-results/AxonFramework/latest/visibility-metrics-java/VisibilityMetricsJava.md) ([Notebook](./domains/internal-dependencies/explore/VisibilityMetricsJava.ipynb)).
* [Wordcloud](https://github.com/JohT/code-graph-analysis-examples/blob/main/analysis-results/AxonFramework/latest/wordcloud/Wordcloud.md) contains a visual representation of package and class names ([Notebook](./domains/internal-dependencies/explore/Wordcloud.ipynb)).

### 📖 Graph Data Science Reports

Here are some reports that utilize Neo4j's [Graph Data Science Library](https://neo4j.com/product/graph-data-science):

* [Centrality](./scripts/reports/CentralityCsv.sh) ([Example](https://github.com/JohT/code-graph-analysis-examples/blob/main/analysis-results/AxonFramework/latest/centrality-csv/Package_Centrality_Page_Rank.csv))
* [Community Detection](./scripts/reports/CommunityCsv.sh) ([Example](https://github.com/JohT/code-graph-analysis-examples/blob/main/analysis-results/AxonFramework/latest/community-csv/Package_communityLeidenId_Community__Metrics.csv))
* [Similarity](./scripts/reports/SimilarityCsv.sh) ([Example](https://github.com/JohT/code-graph-analysis-examples/blob/main/analysis-results/AxonFramework/latest/similarity-csv/Package_Similarity.csv))

### 📖 Other Reports

* [External Dependencies (CSV)](./domains/external-dependencies/externalDependenciesCsv.sh) ([Example](https://github.com/JohT/code-graph-analysis-examples/blob/main/analysis-results/AxonFramework/latest/external-dependencies-csv/External_package_usage_overall.csv))
* [Overview (CSV)](./scripts/reports/OverviewCsv.sh) ([Example](https://github.com/JohT/code-graph-analysis-examples/blob/main/analysis-results/AxonFramework/latest/overview-csv/Cyclomatic_Method_Complexity.csv))
* [Internal Dependencies - Cyclic (CSV)](./domains/internal-dependencies/internalDependenciesCsv.sh) ([Example](https://github.com/JohT/code-graph-analysis-examples/blob/main/analysis-results/AxonFramework/latest/internal-dependencies-csv/Cyclic_Dependencies_Breakdown_Backward_Only.csv))
* [Internal Dependencies - Interface Segregation (CSV)](./domains/internal-dependencies/internalDependenciesCsv.sh) ([Example](https://github.com/JohT/code-graph-analysis-examples/blob/main/analysis-results/AxonFramework/latest/internal-dependencies-csv/InterfaceSegregationCandidates.csv))
* [Object Oriented Design Metrics (CSV)](./domains/internal-dependencies/internalDependenciesCsv.sh) ([Example](https://github.com/JohT/code-graph-analysis-examples/blob/main/analysis-results/AxonFramework/latest/object-oriented-design-metrics-csv/MainSequenceAbstractnessInstabilityDistanceJava.csv))
* [Visibility Metrics (CSV)](./domains/internal-dependencies/internalDependenciesCsv.sh) ([Example](https://github.com/JohT/code-graph-analysis-examples/blob/main/analysis-results/AxonFramework/latest/visibility-metrics-csv/RelativeVisibilityPerArtifact.csv))
