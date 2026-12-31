# Code Graph Analysis Pipeline - Getting started guide

This document describes the steps to get started as quickly as possible.  
👉 For more details on what else you can do see [README](./README.md).  
👉 For more details on how the commands work in detail see [COMMANDS](./COMMANDS.md).

## 🛠 Prerequisites

Please read through the [Prerequisites](./README.md#hammer_and_wrench-prerequisites) in the [README](./README.md) file for what is required to run the scripts or simply run the [checkCompatibility.sh](./scripts/checkCompatibility.sh) script to verify that your environment is set up correctly.

## :rocket: The easiest way to get started

Just run one of the following examples in the directory of this file:

- Java Event-Sourcing Framework: [./scripts/examples/analyzeAxonFramework.sh](./scripts/examples/analyzeAxonFramework.sh)
- Typescript UI Library: [./scripts/examples/analyzeAntDesign.sh](./scripts/examples/analyzeAntDesign.sh)
- Typescript React Library: [./scripts/examples/analyzeReactRouter.sh](./scripts/examples/analyzeReactRouter.sh)
- Typescript React Library via SCIP: [./scripts/examples/analyzeReactRouterScip.sh](./scripts/examples/analyzeReactRouterScip.sh)

Use these optional command line options as needed:

- (Recommended) Only create CSV reports and skip Python and Node.js dependent reports. Example:

  ```shell
  ./scripts/examples/analyzeAxonFramework.sh --report CSV
  ```

- Only explore the graph manually in the browser (`http://localhost:7474/browser`). Skip all automated reports. Example:

  ```shell
  ./scripts/examples/analyzeAxonFramework.sh --explore
  ```

- Add the version number of the project to pick a specific one. Example:

  ```shell
  ./scripts/examples/analyzeAxonFramework.sh 4.10.1
  ```

## :arrow_forward: Start your own analysis

Here's a quick visual reference for the steps you'll follow:

![Getting Started Flow](./scripts/analysis/getting_started_flow.svg) [Source: getting_started_flow.gv](./scripts/analysis/getting_started_flow.gv)

**Tip:** Use the `start-new-analysis` skill in your IDE to automate these steps.

### 1. Setup

- Choose an initial password for Neo4j if not already done.

    ```shell
    export NEO4J_INITIAL_PASSWORD=theinitialpasswordthatihavechosenforneo4j
    ```

- Initialize your analysis project using [./init.sh](./init.sh).

    ```shell
    ./init.sh MyAnalysisProjectName
    ```

- Change into the analysis directory.

    ```shell
    cd ./temp/MyAnalysisProjectName
    ```

### 2. Prepare the code to be analyzed

- **For Java/TypeScript via jQAssistant:**
  - Move the artifacts (e.g. Java jars, json files) you want to analyze into the `artifacts` directory.
  - If you want to analyze Typescript code, create a symbolic link inside the `source` directory that points to the Typescript project. Alternatively you can also copy the project into the `source` directory.

- **For multi-language via SCIP:**
  - Generate a SCIP index for your project (see [SCIP.md](./SCIP.md) for instructions).
  - Place the `.scip.json` file(s) in the `indices/` directory. The pipeline detects and imports them automatically.
  - When analyzing SCIP indices without Java/TypeScript artifacts (no jQAssistant scan needed), use `--skip-jqassistant` to skip jQAssistant download, setup, and scan. See [SCIP Index Analysis Without jQAssistant](#scip-index-analysis-without-jqassistant) below.
  - **For lightweight Relate backend:** Use `--graph-database Relate` for a focused SCIP analysis without Neo4j Graph Data Science features. See [SCIP Index Analysis with Relate](#scip-index-analysis-with-relate) below.

- **For git history:**
  - Create a symbolic link inside the `source` directory that points to the repository or clone it into the `source` directory. If you are analyzing Java artifacts (full source not needed), it is sufficient to use a bare clone that only contains the git history without the sources using `git clone --bare`. If you want to focus on one branch, use `--branch branch-name` to checkout the branch and `--single-branch` to only fetch the history of that branch.

- Alternatively to the steps above, run an already predefined download script

    ```shell
    ./../../scripts/downloader/downloadAxonFramework.sh <version>
    ```

- Optionally use a script to download artifacts from Maven ([details](./COMMANDS.md#download-maven-artifacts-to-analyze)).

### 3. Start the analysis

- Without any additional dependencies:

  ```shell
  ./../../scripts/analysis/analyze.sh --report Csv
  ```

- Python reports when Python and Conda (or venv) are installed:

  ```shell
  ./../../scripts/analysis/analyze.sh --report Python
  ```

- Graph visualizations with GraphViz installed or npx to run it indirectly:

  ```shell
  ./../../scripts/analysis/analyze.sh --report Visualization
  ```

- Markdown reports:

  ```shell
  ./../../scripts/analysis/analyze.sh --report Markdown
  ```

- All reports with Python, Conda (or venv), Node.js and npm installed:

  ```shell
  ./../../scripts/analysis/analyze.sh
  ```

- To explore the database yourself without any automatically generated reports and no additional requirements:

  ```shell
  ./../../scripts/analysis/analyze.sh --explore
  ```

- Only run the reports of one specific domain (vertical slice):

  ```shell
  ./../../scripts/analysis/analyze.sh --domain anomaly-detection
  ```

- Only run the CSV reports of one specific domain:

  ```shell
  ./../../scripts/analysis/analyze.sh --domain anomaly-detection --report Csv
  ```

👉 Open your browser and login to your local Neo4j Web UI (`http://localhost:7474/browser`) with "neo4j" as user and the initial password you've chosen.

## SCIP Index Analysis Without jQAssistant

When analyzing a SCIP index (e.g. TypeScript project) without Java/TypeScript artifact scanning, use `--skip-jqassistant` to skip jQAssistant download, setup, and scan entirely:

1. Place `.scip.json` file(s) in `indices/`.
2. Optionally, place the repository in `source/` for git history analysis.
3. Run:

   ```shell
   ./../../scripts/analysis/analyze.sh --skip-jqassistant --report Csv
   ```

When a source directory with a `.git` folder is present, git history is automatically imported as CSV (coupling stats, commit counts, `CHANGED_TOGETHER_WITH` relationships). See [domains/scip-index-import/README.md](./domains/scip-index-import/README.md) for SCIP details.

## SCIP Index Analysis with Relate

For lightweight SCIP analysis without Neo4j Graph Data Science features (anomaly detection, embeddings, etc.), use the Relate graph database backend. Relate requires SCIP indices and does not support jQAssistant scanning.

1. Place `.scip.json` file(s) in `indices/`.
2. Optionally, place the repository in `source/` for git history analysis.
3. Run:

   ```shell
   ./../../scripts/analysis/analyze.sh --graph-database Relate --report Csv
   ```

Supported report types: `Csv`, `Markdown`. Domains requiring Neo4j Graph Data Science (anomaly-detection, archetypes, graph-algorithms, node-embeddings) and the java domain are automatically excluded. See [domains/relate-management/README.md](./domains/relate-management/README.md) for Relate details.

## :octocat: GitHub Actions

👉 See [Code Structure Analysis Pipeline](./.github/workflows/internal-java-code-analysis.yml) on how to do this within a GitHub Actions Workflow.
