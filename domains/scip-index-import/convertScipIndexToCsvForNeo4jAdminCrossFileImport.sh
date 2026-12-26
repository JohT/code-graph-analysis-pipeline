#!/usr/bin/env bash

# Converts SCIP JSON index files (*.scip.json) to neo4j-admin import CSVs in IMPORT_DIRECTORY.
# Thin wrapper around convertScipIndexToCsvForNeo4jCrossFileImport.sh:
# 1. Calls that script to produce canonical CSVs (scip_symbol_nodes.csv, etc.).
# 2. Transforms column headers and adds :LABEL/:TYPE columns via awk/miller for neo4j-admin import format.
# Produces: scip_symbol_nodes_admin.csv, scip_external_symbol_nodes_admin.csv,
#           scip_symbol_edges_admin.csv, scip_projects_admin.csv,
#           scip_symbol_project_links_admin.csv.
# Requires convertScipIndexToCsvForNeo4jCrossFileImport.sh, jq, miller.

# Fail on any error ("-e" = exit on first error, "-o pipefail" exit on errors within piped commands)
set -o errexit -o pipefail -o nounset
IFS=$'\n\t'

INDICES_DIRECTORY=${INDICES_DIRECTORY:-"./indices"}
IMPORT_DIRECTORY=${IMPORT_DIRECTORY:-"./import"}

## Get this "domains/scip-index-import" directory if not already set
# Even if $BASH_SOURCE is made for Bourne-like shells it is also supported by others and therefore here the preferred solution.
# CDPATH reduces the scope of the cd command to potentially prevent unintended directory changes.
# This way non-standard tools like readlink aren't needed.
CONVERT_SCIP_ADMIN_CROSS_FILE_SCRIPT_DIR=${CONVERT_SCIP_ADMIN_CROSS_FILE_SCRIPT_DIR:-$( CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" > /dev/null && pwd -P )}
echo "convertScipIndexToCsvForNeo4jAdminCrossFileImport: CONVERT_SCIP_ADMIN_CROSS_FILE_SCRIPT_DIR=${CONVERT_SCIP_ADMIN_CROSS_FILE_SCRIPT_DIR}"

readonly CROSS_FILE_SCRIPT="${CONVERT_SCIP_ADMIN_CROSS_FILE_SCRIPT_DIR}/convertScipIndexToCsvForNeo4jCrossFileImport.sh"

# Detect miller binary (auto-install if needed)
MILLER_BIN="${MILLER_BIN:-}"
TOOLS_DIR=${TOOLS_DIR:-"./tools"}
if [ -z "${MILLER_BIN}" ]; then
    if [ -f "${TOOLS_DIR}/miller/mlr" ]; then
        MILLER_BIN="${TOOLS_DIR}/miller/mlr"
    elif command -v mlr >/dev/null 2>&1; then
        MILLER_BIN="mlr"
    else
        echo "convertScipIndexToCsvForNeo4jAdminCrossFileImport: Miller not found. Installing..."
        bash "${CONVERT_SCIP_ADMIN_CROSS_FILE_SCRIPT_DIR}/installMiller.sh" || {
            echo "convertScipIndexToCsvForNeo4jAdminCrossFileImport: Error: Could not install miller" >&2
            exit 1
        }
        MILLER_BIN="${TOOLS_DIR}/miller/mlr"
    fi
fi
readonly MILLER_BIN
export MILLER_BIN

function validate_prerequisites() {
    if [ ! -f "${CROSS_FILE_SCRIPT}" ]; then
        echo "convertScipIndexToCsvForNeo4jAdminCrossFileImport: Error: Required script not found: ${CROSS_FILE_SCRIPT}" >&2
        exit 1
    fi
}

# ---------------------------------------------------------------------------
# transform_symbol_nodes_to_admin
# Reads scip_symbol_nodes.csv (canonical LOAD CSV format) and writes
# scip_symbol_nodes_admin.csv (neo4j-admin format).
#
# Column changes:
#   symbol        -> symbol:ID(ScipNode)
#   is_abstract   -> is_abstract:boolean
#   is_test       -> is_test:boolean
#   (new column)  -> :LABEL  (derived from symbol_type column)
#
# :LABEL mapping (labels are semicolon-separated for neo4j-admin multi-label):
#   Function/Method                           -> SCIP;SemanticCodeIndexInternalSymbol;SemanticCodeIndexFunction
#   Class/Interface/AbstractClass/Record/     -> SCIP;SemanticCodeIndexInternalSymbol;SemanticCodeIndexInternalType
#     Struct/Enum/File/AnonymousClass
#   TypeAlias                                 -> SCIP;SemanticCodeIndexInternalSymbol;SemanticCodeIndexTypeAlias
#   Variable                                  -> SCIP;SemanticCodeIndexInternalSymbol;SemanticCodeIndexVariable
#   Field                                     -> SCIP;SemanticCodeIndexInternalSymbol;SemanticCodeIndexField
#   Package/Unknown/(anything else)           -> SCIP;SemanticCodeIndexInternalSymbol
#
# Rationale for Package/Unknown fallback: Package symbols represent namespace/module containers and are
# not typically analyzed as first-class entities in the dependency graph. Unknown symbols result from
# SCIP kind numbers not explicitly mapped to Neo4j labels. Both map to the base symbol label, allowing
# the enrichment pipeline to apply additional labels later (e.g., volatile _SemanticCodeIndexPackage labels).
# ---------------------------------------------------------------------------

function transform_symbol_nodes_to_admin() {
    local input_file="${1}"
    local output_file="${2}"

    awk -F',' 'BEGIN { OFS="," }
    NR == 1 {
        # Rename headers with neo4j-admin types
        # Input:  symbol,name,scheme,language,kind,symbolType,file,packageId,packageManager,version,module,isAbstract,isTest,project_root,descriptor
        # Output: symbol:ID(ScipNode),name:string,scheme:string,language:string,kind:int,symbolType:string,file:string,packageId:string,packageManager:string,version:string,module:string,isAbstract:boolean,isTest:boolean,project_root:string,descriptor:string,:LABEL
        
        for (i = 1; i <= NF; i++) {
            col = $i
            gsub(/^"/, "", col)
            gsub(/"$/, "", col)
            if      (col == "symbol")       $i = "\"symbol:ID(ScipNode)\""
            else if (col == "name")         $i = "\"name:string\""
            else if (col == "scheme")       $i = "\"scheme:string\""
            else if (col == "language")     $i = "\"language:string\""
            else if (col == "kind")         $i = "\"kind:int\""
            else if (col == "symbolType")   $i = "\"symbolType:string\""
            else if (col == "file")         $i = "\"file:string\""
            else if (col == "packageId")    $i = "\"packageId:string\""
            else if (col == "packageManager") $i = "\"packageManager:string\""
            else if (col == "version")      $i = "\"version:string\""
            else if (col == "module")       $i = "\"module:string\""
            else if (col == "isAbstract")   $i = "\"isAbstract:boolean\""
            else if (col == "isTest")       $i = "\"isTest:boolean\""
            else if (col == "project_root") $i = "\"project_root:string\""
            else if (col == "descriptor")   $i = "\"descriptor:string\""
        }
        print $0 ",\":LABEL\""
        next
    }
    {
        # Extract symbolType (column 6, 1-based)
        sym_type = $6
        gsub(/^"/, "", sym_type)
        gsub(/"$/, "", sym_type)

        if (sym_type == "Function" || sym_type == "Method") {
            label = "\"SCIP;SemanticCodeIndexInternalSymbol;SemanticCodeIndexFunction\""
        } else if (sym_type == "Class" || sym_type == "Interface" || sym_type == "AbstractClass" ||
                   sym_type == "Record" || sym_type == "Struct"    || sym_type == "Enum"         ||
                   sym_type == "File"   || sym_type == "AnonymousClass") {
            label = "\"SCIP;SemanticCodeIndexInternalSymbol;SemanticCodeIndexInternalType\""
        } else if (sym_type == "TypeAlias") {
            label = "\"SCIP;SemanticCodeIndexInternalSymbol;SemanticCodeIndexTypeAlias\""
        } else if (sym_type == "Variable") {
            label = "\"SCIP;SemanticCodeIndexInternalSymbol;SemanticCodeIndexVariable\""
        } else if (sym_type == "Field") {
            label = "\"SCIP;SemanticCodeIndexInternalSymbol;SemanticCodeIndexField\""
        } else {
            label = "\"SCIP;SemanticCodeIndexInternalSymbol\""
        }

        print $0 "," label
    }' "${input_file}" > "${output_file}"
}

# ---------------------------------------------------------------------------
# transform_external_symbol_nodes_to_admin
# Reads scip_external_symbol_nodes.csv and writes
# scip_external_symbol_nodes_admin.csv.
#
# :LABEL mapping (under SemanticCodeIndexExternalSymbol):
#   Function/Method                           -> SCIP;SemanticCodeIndexExternalSymbol;SemanticCodeIndexFunction
#   Class/Interface/AbstractClass/Record/     -> SCIP;SemanticCodeIndexExternalSymbol;SemanticCodeIndexExternalType
#     Struct/Enum/TypeAlias/Unknown
#   Variable                                  -> SCIP;SemanticCodeIndexExternalSymbol;SemanticCodeIndexVariable
#   Field                                     -> SCIP;SemanticCodeIndexExternalSymbol;SemanticCodeIndexField
#   Package/(anything else)                   -> SCIP;SemanticCodeIndexExternalSymbol
# ---------------------------------------------------------------------------

function transform_external_symbol_nodes_to_admin() {
    local input_file="${1}"
    local output_file="${2}"

    awk -F',' 'BEGIN { OFS="," }
    NR == 1 {
        # Rename headers with neo4j-admin types
        # Input:  symbol,name,scheme,language,kind,symbolType,packageId,packageManager,version,module,descriptor
        # Output: symbol:ID(ScipNode),name:string,scheme:string,language:string,kind:int,symbolType:string,packageId:string,packageManager:string,version:string,module:string,descriptor:string,:LABEL
        
        for (i = 1; i <= NF; i++) {
            col = $i
            gsub(/^"/, "", col)
            gsub(/"$/, "", col)
            if (col == "symbol")            $i = "\"symbol:ID(ScipNode)\""
            else if (col == "name")         $i = "\"name:string\""
            else if (col == "scheme")       $i = "\"scheme:string\""
            else if (col == "language")     $i = "\"language:string\""
            else if (col == "kind")         $i = "\"kind:int\""
            else if (col == "symbolType")   $i = "\"symbolType:string\""
            else if (col == "packageId")    $i = "\"packageId:string\""
            else if (col == "packageManager") $i = "\"packageManager:string\""
            else if (col == "version")      $i = "\"version:string\""
            else if (col == "module")       $i = "\"module:string\""
            else if (col == "descriptor")   $i = "\"descriptor:string\""
        }
        print $0 ",\":LABEL\""
        next
    }
    {
        sym_type = $6
        gsub(/^"/, "", sym_type)
        gsub(/"$/, "", sym_type)

        if (sym_type == "Function" || sym_type == "Method") {
            label = "\"SCIP;SemanticCodeIndexExternalSymbol;SemanticCodeIndexFunction\""
        } else if (sym_type == "Class" || sym_type == "Interface" || sym_type == "AbstractClass" ||
                   sym_type == "Record" || sym_type == "Struct"    || sym_type == "Enum"         ||
                   sym_type == "TypeAlias" || sym_type == "Unknown") {
            label = "\"SCIP;SemanticCodeIndexExternalSymbol;SemanticCodeIndexExternalType\""
        } else if (sym_type == "Variable") {
            label = "\"SCIP;SemanticCodeIndexExternalSymbol;SemanticCodeIndexVariable\""
        } else if (sym_type == "Field") {
            label = "\"SCIP;SemanticCodeIndexExternalSymbol;SemanticCodeIndexField\""
        } else {
            label = "\"SCIP;SemanticCodeIndexExternalSymbol\""
        }

        print $0 "," label
    }' "${input_file}" > "${output_file}"
}

# ---------------------------------------------------------------------------
# transform_edges_to_admin
# Reads scip_symbol_edges.csv and writes scip_symbol_edges_admin.csv.
# Column changes:
#   from           -> :START_ID(ScipNode)
#   to             -> :END_ID(ScipNode)
#   reference_count -> referenceCount:int
#   (new column)   -> :TYPE = DEPENDS_ON (relationship type)
#   edge_type      -> edge_type (kept as property)
# ---------------------------------------------------------------------------

function transform_edges_to_admin() {
    local input_file="${1}"
    local output_file="${2}"

    # Transform canonical edges CSV to neo4j-admin import format using awk.
    # Miller cannot handle field names with colons (e.g., :START_ID) in DSL expressions.
    # Use awk instead to safely handle RFC 4180 CSV parsing.
    # Handles both empty and non-empty input files.

    awk -F',' 'BEGIN { OFS=","; header_printed=0 }
    NR == 1 {
        # Rename headers
        # Input:  from,to,edgeType,referenceCount
        # Output: :START_ID(ScipNode),:END_ID(ScipNode),:TYPE,referenceCount:int,edgeType:string
        
        for (i = 1; i <= NF; i++) {
            col = $i
            gsub(/^"/, "", col)
            gsub(/"$/, "", col)
            if      (col == "from")            $i = "\":START_ID(ScipNode)\""
            else if (col == "to")              $i = "\":END_ID(ScipNode)\""
            else if (col == "referenceCount")  $i = "\"referenceCount:int\""
            else if (col == "edgeType")        $i = "\"edgeType:string\""
        }
        print $0 ",\":TYPE\""
        header_printed=1
        next
    }
    {
        print $0 ",\"DEPENDS_ON\""
    }
    END {
        # Ensure header is printed even if input file is empty
        if (!header_printed) {
            print "\":START_ID(ScipNode)\",\":END_ID(ScipNode)\",\":TYPE\",\"referenceCount:int\",\"edgeType:string\""
        }
    }' "${input_file}" > "${output_file}"
}

# ---------------------------------------------------------------------------
# transform_projects_to_admin
# Reads scip_projects.csv and writes scip_projects_admin.csv.
# Column changes:
#   project_root -> fqn:ID(ScipNode)  (fqn is project_root with special chars replaced)
#   tool_name    -> toolName
#   tool_version -> toolVersion
#   (new column) -> :LABEL = SCIP;SemanticCodeIndexProject
#
# The fqn is derived from project_root by replacing non-alphanumeric characters
# with underscores (same logic as the kind-level admin script).
# ---------------------------------------------------------------------------

function transform_projects_to_admin() {
    local input_file="${1}"
    local output_file="${2}"

    awk -F',' 'BEGIN { OFS="," }
    NR == 1 {
        print "\"fqn:ID(ScipNode)\",\"projectRoot:string\",\"toolName:string\",\"toolVersion:string\",\":LABEL\""
        next
    }
    {
        project_root = $1
        tool_name    = $2
        tool_version = $3
        gsub(/^"/, "", project_root)
        gsub(/"$/, "", project_root)

        # Derive fqn by replacing non-alphanumeric characters with underscores
        fqn = project_root
        gsub(/[^A-Za-z0-9._-]/, "_", fqn)

        print "\"" fqn "\"," "\"" project_root "\"," tool_name "," tool_version ",\"SCIP;SemanticCodeIndexProject\""
    }' "${input_file}" > "${output_file}"
}

# ---------------------------------------------------------------------------
# produce_project_links_admin
# Reads scip_symbol_nodes.csv (canonical format) and writes
# scip_symbol_project_links_admin.csv with BELONGS_TO relationships.
# Maps each internal symbol node to its project via the project_root column.
#
# Output columns: :START_ID(ScipNode),:END_ID(ScipNode),:TYPE
# The project :END_ID matches the fqn:ID(ScipNode) in scip_projects_admin.csv.
# ---------------------------------------------------------------------------

function produce_project_links_admin() {
    local symbol_nodes_file="${1}"
    local output_file="${2}"

    {
        echo '":START_ID(ScipNode)",":END_ID(ScipNode)",":TYPE"'
        # Input columns: symbol,display_name,scheme,language,kind,symbol_type,file,...,project_root,descriptor
        # project_root is column 14 (1-based); skip header
        awk -F',' 'NR > 1 {
            symbol       = $1
            project_root = $14
            gsub(/^"/, "", project_root)
            gsub(/"$/, "", project_root)
            if (project_root == "") next

            # Derive project fqn (must match transform_projects_to_admin)
            fqn = project_root
            gsub(/[^A-Za-z0-9._-]/, "_", fqn)

            key = symbol SUBSEP fqn
            if (!seen[key]++) {
                print symbol ",\"" fqn "\",\"BELONGS_TO\""
            }
        }' "${symbol_nodes_file}"
    } > "${output_file}"
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

echo "convertScipIndexToCsvForNeo4jAdminCrossFileImport: INDICES_DIRECTORY=${INDICES_DIRECTORY}"
echo "convertScipIndexToCsvForNeo4jAdminCrossFileImport: IMPORT_DIRECTORY=${IMPORT_DIRECTORY}"

validate_prerequisites

# Step 1: produce canonical LOAD CSV format files
echo "convertScipIndexToCsvForNeo4jAdminCrossFileImport: Running cross-file extraction..."
if ! TOOLS_DIR="${TOOLS_DIR}" INDICES_DIRECTORY="${INDICES_DIRECTORY}" IMPORT_DIRECTORY="${IMPORT_DIRECTORY}" \
    bash "${CROSS_FILE_SCRIPT}"; then
    echo "convertScipIndexToCsvForNeo4jAdminCrossFileImport: Error: Cross-file extraction failed" >&2
    exit 1
fi

# Step 2: transform to neo4j-admin import format
readonly SYMBOL_NODES_CSV="${IMPORT_DIRECTORY}/scip_symbol_nodes.csv"
readonly EXTERNAL_NODES_CSV="${IMPORT_DIRECTORY}/scip_external_symbol_nodes.csv"
readonly EDGES_CSV="${IMPORT_DIRECTORY}/scip_symbol_edges.csv"
readonly PROJECTS_CSV="${IMPORT_DIRECTORY}/scip_projects.csv"

# Validate input files exist
if [ ! -f "${SYMBOL_NODES_CSV}" ]; then
    echo "convertScipIndexToCsvForNeo4jAdminCrossFileImport: Error: Input file not found: ${SYMBOL_NODES_CSV}" >&2
    exit 1
fi
if [ ! -f "${EXTERNAL_NODES_CSV}" ]; then
    echo "convertScipIndexToCsvForNeo4jAdminCrossFileImport: Error: Input file not found: ${EXTERNAL_NODES_CSV}" >&2
    exit 1
fi
if [ ! -f "${EDGES_CSV}" ]; then
    echo "convertScipIndexToCsvForNeo4jAdminCrossFileImport: Error: Input file not found: ${EDGES_CSV}" >&2
    exit 1
fi
if [ ! -f "${PROJECTS_CSV}" ]; then
    echo "convertScipIndexToCsvForNeo4jAdminCrossFileImport: Error: Input file not found: ${PROJECTS_CSV}" >&2
    exit 1
fi

readonly SYMBOL_NODES_ADMIN="${IMPORT_DIRECTORY}/scip_symbol_nodes_admin.csv"
readonly EXTERNAL_NODES_ADMIN="${IMPORT_DIRECTORY}/scip_external_symbol_nodes_admin.csv"
readonly EDGES_ADMIN="${IMPORT_DIRECTORY}/scip_symbol_edges_admin.csv"
readonly PROJECTS_ADMIN="${IMPORT_DIRECTORY}/scip_projects_admin.csv"
readonly LINKS_ADMIN="${IMPORT_DIRECTORY}/scip_symbol_project_links_admin.csv"

echo "convertScipIndexToCsvForNeo4jAdminCrossFileImport: Transforming internal symbol nodes -> '${SYMBOL_NODES_ADMIN}'..."
if ! transform_symbol_nodes_to_admin "${SYMBOL_NODES_CSV}" "${SYMBOL_NODES_ADMIN}"; then
    echo "convertScipIndexToCsvForNeo4jAdminCrossFileImport: Error: Transformation of internal symbol nodes failed" >&2
    exit 1
fi

echo "convertScipIndexToCsvForNeo4jAdminCrossFileImport: Transforming external symbol nodes -> '${EXTERNAL_NODES_ADMIN}'..."
if ! transform_external_symbol_nodes_to_admin "${EXTERNAL_NODES_CSV}" "${EXTERNAL_NODES_ADMIN}"; then
    echo "convertScipIndexToCsvForNeo4jAdminCrossFileImport: Error: Transformation of external symbol nodes failed" >&2
    exit 1
fi

echo "convertScipIndexToCsvForNeo4jAdminCrossFileImport: Transforming edges -> '${EDGES_ADMIN}'..."
if ! transform_edges_to_admin "${EDGES_CSV}" "${EDGES_ADMIN}"; then
    echo "convertScipIndexToCsvForNeo4jAdminCrossFileImport: Error: Transformation of edges failed" >&2
    exit 1
fi

echo "convertScipIndexToCsvForNeo4jAdminCrossFileImport: Transforming projects -> '${PROJECTS_ADMIN}'..."
if ! transform_projects_to_admin "${PROJECTS_CSV}" "${PROJECTS_ADMIN}"; then
    echo "convertScipIndexToCsvForNeo4jAdminCrossFileImport: Error: Transformation of projects failed" >&2
    exit 1
fi

echo "convertScipIndexToCsvForNeo4jAdminCrossFileImport: Producing project links -> '${LINKS_ADMIN}'..."
if ! produce_project_links_admin "${SYMBOL_NODES_CSV}" "${LINKS_ADMIN}"; then
    echo "convertScipIndexToCsvForNeo4jAdminCrossFileImport: Error: Production of project links failed" >&2
    exit 1
fi

symbol_node_count=$(( $(wc -l < "${SYMBOL_NODES_ADMIN}") - 1 ))
external_node_count=$(( $(wc -l < "${EXTERNAL_NODES_ADMIN}") - 1 ))
edge_count=$(( $(wc -l < "${EDGES_ADMIN}") - 1 ))
project_count=$(( $(wc -l < "${PROJECTS_ADMIN}") - 1 ))
link_count=$(( $(wc -l < "${LINKS_ADMIN}") - 1 ))
echo "convertScipIndexToCsvForNeo4jAdminCrossFileImport: Done. ${symbol_node_count} internal node(s), ${external_node_count} external node(s), ${edge_count} edge(s), ${project_count} project(s), ${link_count} project link(s)."
