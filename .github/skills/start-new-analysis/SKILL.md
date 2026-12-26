---
name: start-new-analysis
description: Use when user wants to start a new code analysis, analyze Java, TypeScript, or multi-language (SCIP) project, set up a new analysis workspace, or run code-graph-analysis-pipeline for the first time on a project. Supports both Neo4j and Relate backends.
---

# Start New Analysis

Sets up, runs new analysis end-to-end.

**Prereq:** Run from repo root (`code-graph-analysis-pipeline/`). Requires `NEO4J_INITIAL_PASSWORD` set.

---

## Step 1 — Choose Path & Backend

Ask: "Analyze pre-built example, custom project, or SCIP with Relate?"

| Option | Backend | Project |
|--------|---------|---------|
| AxonFramework | Neo4j | Java event-sourcing library |
| ReactRouter | Neo4j | TypeScript UI routing library |
| ReactRouterScip | Neo4j+SCIP | TypeScript via SCIP index |
| Custom Neo4j | Neo4j | Any Java/TypeScript project |
| Custom Relate | Relate | Multi-language SCIP-only |

If **example project**: skip Steps 4–6 → [Example Scripts](#example-scripts).
If **Custom Neo4j**: follow all steps.
If **Custom Relate**: follow Steps 2–3, then 5b–7 (skip jQAssistant/TypeScript in Step 5).

---

## Step 2 — Neo4j Password

Ask: "Local run? If yes, provide password. Otherwise, run `export NEO4J_INITIAL_PASSWORD=<password>` and confirm."

If provided:
```shell
export NEO4J_INITIAL_PASSWORD=<provided-password>
```

**Warning:** Only accept password when user confirms local run. Never log/display it after setting.

---

## Step 3 — Neo4j State

Run from repo root:
```shell
./domains/neo4j-management/detectNeo4j.sh
```

| Result | Action |
|--------|--------|
| `not running` | proceed |
| `running in <path>` | ⚠️ warn: will mix data. Ask user: `cd <path> && ./stopNeo4j.sh`, confirm when done |

---

## Step 3b — Check Compatibility

Run from repo root:
```shell
./scripts/checkCompatibility.sh
```

**Recommend `--report` based on output:**

| Status | Flag |
|--------|------|
| ❌ required deps missing | fix first—analysis fails |
| ✅ required, ❌/⚠️ Python | `--report Csv` |
| ✅ all | `--report Python` or full |
| ✅ + GraphViz/npx | add `--report Visualization` |

Confirm recommendation before proceeding.

---

## Example Scripts

**AxonFramework** (optional version, e.g., 5.0.3):
```shell
./scripts/examples/analyzeAxonFramework.sh [<version>] --report Csv
```

**ReactRouter** (optional version, e.g., 7.5.0):
```shell
./scripts/examples/analyzeReactRouter.sh [<version>] --report Csv
```

**ReactRouterScip** (TypeScript, SCIP-only, no jQAssistant):
```shell
./scripts/examples/analyzeReactRouterScip.sh [<version>] --report Csv
```

Auto-detect latest if version omitted. Skip Steps 4–6, go to Step 7.

---

## Step 4 — Initialize Custom Project

From **repo root**:
```shell
./init.sh <name>
cd temp/<name>
```

Creates `artifacts/`, `source/`, `indices/` directories + forwarding scripts.
Fails if `NEO4J_INITIAL_PASSWORD` not set.

---

## Step 5 — Add Code (Custom Neo4j Only)

Ask: "Java, TypeScript, both, or SCIP index?"

### Java

Option A — Copy/symlink manually:
```shell
cp /path/to/*.jar temp/<name>/artifacts/
```

Option B — Download from Maven (from `temp/<name>`):
```shell
./../../scripts/downloadMavenArtifact.sh -g <groupId> -a <artifactId> -v <version>
```

### TypeScript

Option A — Download helper (from `temp/<name>`):
```shell
./../../scripts/downloader/downloadTypescriptProject.sh \
  --url <repo-url> --version <version>
```

Option B — Clone manually to `source/`:
```shell
git clone <repo-url> ./source/<name>
# or symlink:
ln -s /absolute/path ./source/<name>
```

Install deps:
```shell
cd source/<name> && npm install && cd ../..
```

### SCIP Index

Generate `.scip.json` **outside** pipeline (see SCIP.md). Place in `indices/`:
```shell
mkdir -p indices && cp /path/to/*.scip.json ./indices/
```

Use `--skip-jqassistant` in Step 7 for SCIP-only.

---

## Step 5b — Git History (Optional)

Ask: "Include git analysis (commits, authors, change frequency)?"

If yes, ensure repo in `source/`:
```shell
# Full history:
git clone <repo-url> ./source/<name>
# Bare (Java only, no source needed):
git clone --bare <repo-url> ./source/<name>.git
```

Default: `plugin` mode (jQAssistant, Neo4j). Override if needed:

| `IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT` | Use |
|-------------------------------------------|-----|
| `plugin` | default for Neo4j + jQAssistant |
| `full` | CSV via git log—use for `--skip-jqassistant` or Relate |
| `aggregated` | monthly summary—smaller dataset |
| `none` | skip git import |

```shell
export IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT=full  # example
```

**Relate auto-uses `full` mode.**

---

## Step 6 — Backend Choice (Custom Only)

**Neo4j (default):** Proceed to Step 7.
**Relate (SCIP-only):** Requires `.scip.json` in `indices/`. Skips jQAssistant, excludes GDS domains (anomaly-detection, archetypes, graph-algorithms, node-embeddings, java). Only CSV/Markdown reports.

---

## Step 7 — Start Analysis

Use recommended `--report` from Step 3b. Run from `temp/<name>`:

### Neo4j (default)
```shell
./analyze.sh --report Csv
```

### Relate (SCIP-only)
```shell
./analyze.sh --graph-database Relate --report Csv
```

| Flag | Requires | Use |
|------|----------|-----|
| `--report Csv` | nothing | data-only, fastest |
| `--report Python` | Python+Conda/venv | charts, no PDF |
| `--report Visualization` | GraphViz or npx | graph images |
| `--explore` | nothing | manual exploration only |
| `--keep-running` | — | skip DB stop (rerun reports faster) |
| `--domain <name>` | — | single domain only |
| `--skip-jqassistant` | — | SCIP-only (Neo4j only, not Relate) |

After analysis: **Neo4j:** `http://localhost:7474/browser` (user: `neo4j`, password from Step 2). **Relate:** CLI-based, see reports in workspace.
