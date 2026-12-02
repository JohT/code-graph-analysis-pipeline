#!/usr/bin/env bash

# Creates a Markdown report summarising all cyclic dependency analysis results for Java packages, Java artifacts, TypeScript modules, and SCIP Semantic Index modules and artifacts.
# It requires an already running Neo4j graph database with already scanned and analyzed artifacts.
# The results will be written into the sub directory reports/cyclic-dependencies.
# Dynamically triggered by "MarkdownReports.sh" via "cyclicDependenciesMarkdown.sh".

# Note that "scripts/prepareAnalysis.sh" is required to run prior to this script.
# Note that "cyclicDependenciesCsv.sh" is required to run prior to this script.

# Requires executeQueryFunctions.sh, cleanupAfterReportGeneration.sh

# Fail on any error ("-e" = exit on first error, "-o pipefail" exist on errors within piped commands)
set -o errexit -o pipefail -o nounset
IFS=$'\n\t'

# Overrideable Constants (defaults also defined in sub scripts)
REPORTS_DIRECTORY=${REPORTS_DIRECTORY:-"reports"}
MARKDOWN_INCLUDES_DIRECTORY=${MARKDOWN_INCLUDES_DIRECTORY:-"includes"} # Subdirectory that contains Markdown files to be included by the Markdown template for the report.

## Get this "domains/cyclic-dependencies/summary" directory if not already set
# Even if $BASH_SOURCE is made for Bourne-like shells it is also supported by others and therefore here the preferred solution.
# CDPATH reduces the scope of the cd command to potentially prevent unintended directory changes.
# This way non-standard tools like readlink aren't needed.
CYCLIC_DEPENDENCIES_SUMMARY_DIR=${CYCLIC_DEPENDENCIES_SUMMARY_DIR:-$( (unset CDPATH; cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) )}
#echo "cyclicDependenciesSummary: CYCLIC_DEPENDENCIES_SUMMARY_DIR=${CYCLIC_DEPENDENCIES_SUMMARY_DIR}"

# Get the "scripts" directory by navigating three levels up from this summary directory.
SCRIPTS_DIR=${SCRIPTS_DIR:-"${CYCLIC_DEPENDENCIES_SUMMARY_DIR}/../../../scripts"}
MARKDOWN_SCRIPTS_DIR=${MARKDOWN_SCRIPTS_DIR:-"${SCRIPTS_DIR}/markdown"}

# Cypher query directory within this domain (flat — the domain IS cyclic-dependencies)
CYCLIC_DEPS_QUERY_CYPHER_DIR="${CYCLIC_DEPENDENCIES_SUMMARY_DIR}/../queries"

# Define functions to execute a cypher query from within a given file like "execute_cypher"
source "${SCRIPTS_DIR}/executeQueryFunctions.sh"

# ── Front matter ──────────────────────────────────────────────────────────────

cyclic_dependencies_front_matter() {
    local current_date
    current_date="$(date +'%Y-%m-%d')"

    local latest_tag
    latest_tag="$(git for-each-ref --sort=-creatordate --count=1 --format '%(refname:short)' refs/tags || echo 'unknown')"

    local analysis_directory
    analysis_directory="${PWD##*/}"

    echo "---"
    echo "title: \"Cyclic Dependencies Report\""
    echo "generated: \"${current_date}\""
    echo "model_version: \"${latest_tag}\""
    echo "dataset: \"${analysis_directory}\""
    echo "authors: [\"JohT/code-graph-analysis-pipeline\"]"
    echo "---"
}

# ── Report assembly helpers ───────────────────────────────────────────────────

# Limits a piped Markdown table to at most 10 data rows (header + separator kept in full).
limit_markdown_table() {
    awk '/^\|[| :-]*-[| :-]*\|/ { sep=1; print; next } !sep { print } sep && ++rows <= 10 { print }'
}

# Runs a Cypher query as a Markdown table (top 10 rows) and appends a CSV download link if the CSV exists.
# Arguments: <cypher_file> <csv_relative_path> <output_file>
execute_limited_table() {
    local cypher_file="${1}"
    local csv_path="${2}"
    local output_file="${3}"
    {
        execute_cypher "${cypher_file}" --output-markdown-table | limit_markdown_table
        local full_csv="${FULL_REPORT_DIRECTORY}/${csv_path}"
        if [ -f "${full_csv}" ]; then
            echo ""
            echo "[Full data](./${csv_path})"
        fi
    } > "${output_file}"
}

# Generates a Markdown reference file for Minimum Feedback Arc Set (MFAS) visualizations, heatmaps, and overview data.
# Includes Overview CSV summary table, adjacency matrix heatmaps, and component graphs.
# Arguments: <report_subdirectory> <markdown_reference_file>
# Example: generate_minimum_feedback_arc_set_reference "Java_Package" "minimum_feedback_arc_set_reference.md"
generate_minimum_feedback_arc_set_reference() {
    local report_subdirectory="${1}"
    local markdown_reference_file="${2}"
    
    local report_subdir_path="${FULL_REPORT_DIRECTORY}/${report_subdirectory}"
    local viz_dir="${report_subdir_path}/Graph_Visualizations"
    local graphviz_subdir="${viz_dir}/graphviz"
    local overview_csv="${report_subdir_path}/Minimum_Feedback_Arc_Set_Overview.csv"
    
    # Check if any Minimum Feedback Arc Set (MFAS) files exist
    local heatmap_count
    heatmap_count=$(find "${viz_dir}" -maxdepth 1 -name "Minimum_Feedback_Arc_Set_Heatmap_*.svg" 2>/dev/null | wc -l)
    local svg_count
    svg_count=$(find "${viz_dir}" -maxdepth 1 -name "Minimum_Feedback_Arc_Set_*.svg" 2>/dev/null | wc -l)
    
    if [ "${heatmap_count}" -eq 0 ] && [ "${svg_count}" -eq 0 ]; then
        return 0
    fi
    
    {
        echo "#### Minimum Feedback Arc Set Analysis"
        echo ""
        echo "Identify edge removals (feedback arc set) to break cycles with minimal edge count."
        echo ""
        
        # Include Overview CSV data if available
        if [ -f "${overview_csv}" ]; then
            echo "##### Top 5 Strongly Connected Components"
            echo ""
            # Convert CSV to markdown table: header + up to 5 data rows
            # Using simple cut-based approach since fields are CSV-quoted
            awk -F',' '
            NR == 1 {
                # Print markdown table header
                printf "| Component | Size | Classification | Total Edges | Feedback Arcs | Pattern |\n"
                printf "|-----------|------|-----------------|-------------|---------------|----------|\n"
            }
            NR > 1 && NR <= 6 {
                # Remove quotes from fields and print (fields: 1=id, 2=name, 3=size, 4=class, 5=total, 6=feedback, 7=dag, 8=pattern)
                gsub(/"/, "", $2); gsub(/"/, "", $3); gsub(/"/, "", $4); gsub(/"/, "", $5); gsub(/"/, "", $6); gsub(/"/, "", $8)
                printf "| %s | %s | %s | %s | %s | %s |\n", $2, $3, $4, $5, $6, $8
            }
            ' "${overview_csv}"
            echo ""
        fi
        
        # Heatmaps: adjacency matrices showing DAG (blue) and feedback arc (red) edges
        if [ "${heatmap_count}" -gt 0 ]; then
            echo "##### Adjacency Matrix Heatmaps"
            echo ""
            find "${viz_dir}" -maxdepth 1 -name "Minimum_Feedback_Arc_Set_Heatmap_*.svg" 2>/dev/null | sort | while read -r heatmap_file; do
                local basename
                basename=$(basename "${heatmap_file}")
                echo "![${basename}](./${report_subdirectory}/Graph_Visualizations/${basename})"
                echo ""
            done
        fi
        
        # Graph visualizations with links to GraphViz sources
        if [ "${svg_count}" -gt 0 ]; then
            echo "##### Component Graphs"
            echo ""
            find "${viz_dir}" -maxdepth 1 -name "Minimum_Feedback_Arc_Set_*.svg" ! -name "*Heatmap*" 2>/dev/null | sort | while read -r svg_file; do
                local basename
                basename=$(basename "${svg_file}")
                local gv_basename
                gv_basename="${basename%.svg}.gv"
                local gv_path
                gv_path="${graphviz_subdir}/${gv_basename}"
                local display_name
                display_name="${basename%.svg}"
                
                echo "![${display_name}](./${report_subdirectory}/Graph_Visualizations/${basename})"
                if [ -f "${gv_path}" ]; then
                    echo "[source](./graphviz/${gv_basename})"
                fi
                echo ""
            done
        fi
    } > "${markdown_reference_file}"
}

# ── Report assembly ───────────────────────────────────────────────────────────

assemble_cyclic_dependencies_report() {
    echo "cyclicDependenciesSummary: $(date +'%Y-%m-%dT%H:%M:%S%z') Assembling Markdown report..."

    local report_include_directory="${FULL_REPORT_DIRECTORY}/${MARKDOWN_INCLUDES_DIRECTORY}"
    mkdir -p "${report_include_directory}"

    # -- Write front matter ------------------------------------------------
    cyclic_dependencies_front_matter > "${report_include_directory}/CyclicDependenciesReportFrontMatter.md"

    # ── Java cyclic dependencies ───────────────────────────────────────────

    execute_limited_table \
        "${CYCLIC_DEPS_QUERY_CYPHER_DIR}/Cyclic_Dependencies.cypher" \
        "Java_Package/Cyclic_Dependencies.csv" \
        "${report_include_directory}/Cyclic_Dependencies.md"

    execute_limited_table \
        "${CYCLIC_DEPS_QUERY_CYPHER_DIR}/Cyclic_Dependencies_Breakdown.cypher" \
        "Java_Package/Cyclic_Dependencies_Breakdown.csv" \
        "${report_include_directory}/Cyclic_Dependencies_Breakdown.md"

    execute_limited_table \
        "${CYCLIC_DEPS_QUERY_CYPHER_DIR}/Cyclic_Dependencies_Breakdown_Backward_Only.cypher" \
        "Java_Package/Cyclic_Dependencies_Breakdown_Backward_Only.csv" \
        "${report_include_directory}/Cyclic_Dependencies_Breakdown_Backward_Only.md"

    execute_limited_table \
        "${CYCLIC_DEPS_QUERY_CYPHER_DIR}/Cyclic_Dependencies_between_Artifacts_as_unwinded_List.cypher" \
        "Java_Artifact/CyclicArtifactDependenciesUnwinded.csv" \
        "${report_include_directory}/Cyclic_Dependencies_between_Artifacts.md"

    # ── TypeScript cyclic dependencies ────────────────────────────────────

    execute_limited_table \
        "${CYCLIC_DEPS_QUERY_CYPHER_DIR}/Cyclic_Dependencies_for_Typescript.cypher" \
        "Typescript_Module/Cyclic_Dependencies_for_Typescript.csv" \
        "${report_include_directory}/Cyclic_Dependencies_for_Typescript.md"

    execute_limited_table \
        "${CYCLIC_DEPS_QUERY_CYPHER_DIR}/Cyclic_Dependencies_Breakdown_for_Typescript.cypher" \
        "Typescript_Module/Cyclic_Dependencies_Breakdown_for_Typescript.csv" \
        "${report_include_directory}/Cyclic_Dependencies_Breakdown_for_Typescript.md"

    execute_limited_table \
        "${CYCLIC_DEPS_QUERY_CYPHER_DIR}/Cyclic_Dependencies_Breakdown_Backward_Only_for_Typescript.cypher" \
        "Typescript_Module/Cyclic_Dependencies_Breakdown_Backward_Only_for_Typescript.csv" \
        "${report_include_directory}/Cyclic_Dependencies_Breakdown_Backward_Only_for_Typescript.md"

    # ── SCIP Semantic Index cyclic dependencies ────────────────────────────

    execute_limited_table \
        "${CYCLIC_DEPS_QUERY_CYPHER_DIR}/Cyclic_Dependencies_for_SCIP_Module.cypher" \
        "SCIP_Semantic_Index_Module/Cyclic_Dependencies_for_SCIP_Module.csv" \
        "${report_include_directory}/Cyclic_Dependencies_for_SCIP_Module.md"

    execute_limited_table \
        "${CYCLIC_DEPS_QUERY_CYPHER_DIR}/Cyclic_Dependencies_Breakdown_for_SCIP_Module.cypher" \
        "SCIP_Semantic_Index_Module/Cyclic_Dependencies_Breakdown_for_SCIP_Module.csv" \
        "${report_include_directory}/Cyclic_Dependencies_Breakdown_for_SCIP_Module.md"

    execute_limited_table \
        "${CYCLIC_DEPS_QUERY_CYPHER_DIR}/Cyclic_Dependencies_Breakdown_Backward_Only_for_SCIP_Module.cypher" \
        "SCIP_Semantic_Index_Module/Cyclic_Dependencies_Breakdown_Backward_Only_for_SCIP_Module.csv" \
        "${report_include_directory}/Cyclic_Dependencies_Breakdown_Backward_Only_for_SCIP_Module.md"

    execute_limited_table \
        "${CYCLIC_DEPS_QUERY_CYPHER_DIR}/Cyclic_Dependencies_for_SCIP_Directory.cypher" \
        "SCIP_Semantic_Index_Directory/Cyclic_Dependencies_for_SCIP_Directory.csv" \
        "${report_include_directory}/Cyclic_Dependencies_for_SCIP_Directory.md"

    execute_limited_table \
        "${CYCLIC_DEPS_QUERY_CYPHER_DIR}/Cyclic_Dependencies_Breakdown_for_SCIP_Directory.cypher" \
        "SCIP_Semantic_Index_Directory/Cyclic_Dependencies_Breakdown_for_SCIP_Directory.csv" \
        "${report_include_directory}/Cyclic_Dependencies_Breakdown_for_SCIP_Directory.md"

    execute_limited_table \
        "${CYCLIC_DEPS_QUERY_CYPHER_DIR}/Cyclic_Dependencies_Breakdown_Backward_Only_for_SCIP_Directory.cypher" \
        "SCIP_Semantic_Index_Directory/Cyclic_Dependencies_Breakdown_Backward_Only_for_SCIP_Directory.csv" \
        "${report_include_directory}/Cyclic_Dependencies_Breakdown_Backward_Only_for_SCIP_Directory.md"

    execute_limited_table \
        "${CYCLIC_DEPS_QUERY_CYPHER_DIR}/Cyclic_Dependencies_between_SCIP_Artifacts_as_unwinded_List.cypher" \
        "SCIP_Semantic_Index_Artifact/Cyclic_Dependencies_between_SCIP_Artifacts_as_unwinded_List.csv" \
        "${report_include_directory}/Cyclic_Dependencies_between_SCIP_Artifacts.md"

    # -- Remove empty Markdown includes ------------------------------------
    source "${SCRIPTS_DIR}/cleanupAfterReportGeneration.sh" "${report_include_directory}"

    # -- Create fallback empty file for optional includes ------------------
    echo "" > "${report_include_directory}/empty.md"

    # -- Copy no-cycles fallback template ----------------------------------
    cp -f "${CYCLIC_DEPENDENCIES_SUMMARY_DIR}/report_no_cycles_data.template.md" \
        "${report_include_directory}/report_no_cycles_data.template.md"

    # -- Copy no-TypeScript-data fallback template --------------------------
    cp -f "${CYCLIC_DEPENDENCIES_SUMMARY_DIR}/report_no_typescript_data.template.md" \
        "${report_include_directory}/report_no_typescript_data.template.md"

    # -- Copy no-SCIP-data fallback template --------------------------------
    cp -f "${CYCLIC_DEPENDENCIES_SUMMARY_DIR}/report_no_scip_data.template.md" \
        "${report_include_directory}/report_no_scip_data.template.md"

    # -- Copy graph visualization references if available ------------------
    # These files are generated by cyclicDependenciesVisualization.sh when the Visualization report runs.
    # The "|| true" prevents failure when the visualization report has not run yet.
    cp -f "${FULL_REPORT_DIRECTORY}/Java_Package/Graph_Visualizations/GraphVisualizationsReferenceForSummary.md" \
        "${report_include_directory}/GraphVisualizationsJavaPackageReference.md" 2>/dev/null || true
    cp -f "${FULL_REPORT_DIRECTORY}/Typescript_Module/Graph_Visualizations/GraphVisualizationsReferenceForSummary.md" \
        "${report_include_directory}/GraphVisualizationsTypescriptModuleReference.md" 2>/dev/null || true
    cp -f "${FULL_REPORT_DIRECTORY}/SCIP_Semantic_Index_Module/Graph_Visualizations/GraphVisualizationsReferenceForSummary.md" \
        "${report_include_directory}/GraphVisualizationsScipModuleReference.md" 2>/dev/null || true
    cp -f "${FULL_REPORT_DIRECTORY}/SCIP_Semantic_Index_Directory/Graph_Visualizations/GraphVisualizationsReferenceForSummary.md" \
        "${report_include_directory}/GraphVisualizationsScipDirectoryReference.md" 2>/dev/null || true

    # -- Generate Minimum Feedback Arc Set references if available ---------
    # These files are generated by cyclicDependenciesMinimumFeedbackArcSetPython.sh and
    # cyclicDependenciesMinimumFeedbackArcSetVisualization.sh when the Python/Visualization reports run.
    generate_minimum_feedback_arc_set_reference "Java_Package" "${report_include_directory}/MinimumFeedbackArcSetJavaPackageReference.md" 2>/dev/null || true
    generate_minimum_feedback_arc_set_reference "SCIP_Semantic_Index_Module" "${report_include_directory}/MinimumFeedbackArcSetScipModuleReference.md" 2>/dev/null || true

    # -- Assemble final report from template --------------------------------
    cp -f "${CYCLIC_DEPENDENCIES_SUMMARY_DIR}/report.template.md" "${FULL_REPORT_DIRECTORY}/report.template.md"
    cat "${FULL_REPORT_DIRECTORY}/report.template.md" \
        | "${MARKDOWN_SCRIPTS_DIR}/embedMarkdownIncludes.sh" "${report_include_directory}" \
        > "${FULL_REPORT_DIRECTORY}/cyclic_dependencies_report.md"

    rm -rf "${FULL_REPORT_DIRECTORY}/report.template.md"
    rm -rf "${report_include_directory}"

    echo "cyclicDependenciesSummary: $(date +'%Y-%m-%dT%H:%M:%S%z') Successfully finished."
}

# ── Main ──────────────────────────────────────────────────────────────────────

# Create report directory
REPORT_NAME="cyclic-dependencies"
FULL_REPORT_DIRECTORY="${REPORTS_DIRECTORY}/${REPORT_NAME}"
mkdir -p "${FULL_REPORT_DIRECTORY}"

# Check if report is empty (no data files, only Markdown)
# If empty after cleanup, use the simple "no data" template instead of full template
if ! find "${FULL_REPORT_DIRECTORY}" -maxdepth 2 -type f ! -name "*.md" ! -name ".DS_Store" ! -name ".gitkeep" ! -name "*.svg" 2>/dev/null | grep -q .; then
    # Folder is empty: generate simple report from template
    current_date="$(date +'%Y-%m-%d')"
    latest_tag="$(git for-each-ref --sort=-creatordate --count=1 --format '%(refname:short)' refs/tags || echo 'unknown')"
    analysis_directory="${PWD##*/}"
    
    {
        echo "---"
        echo "title: \"Cyclic Dependencies Report\""
        echo "generated: \"${current_date}\""
        echo "model_version: \"${latest_tag}\""
        echo "dataset: \"${analysis_directory}\""
        echo "authors: [\"JohT/code-graph-analysis-pipeline\"]"
        echo "---"
        echo ""
        cat "${CYCLIC_DEPENDENCIES_SUMMARY_DIR}/report_no_data.template.md"
    } > "${FULL_REPORT_DIRECTORY}/cyclic_dependencies_report.md"
else
    # Has data: use full template with sections
    assemble_cyclic_dependencies_report
fi
