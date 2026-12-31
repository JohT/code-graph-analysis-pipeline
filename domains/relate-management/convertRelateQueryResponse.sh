#!/usr/bin/env bash

# Provides a function to convert responses of Relate's HTTP Query API into the format of Neo4j's HTTP API,
# so that the CSV and Markdown formatting of Neo4j query results can be reused for Relate.
# Sourced by scripts/executeQuery.sh (Relate only) and testConvertRelateQueryResponse.sh.

# Requires "jq" (https://stedolan.github.io/jq).

# Reads {"data":{"fields":[...],"values":[[...]]}} from standard input
# and writes {"results":[{"columns":[...],"data":[{"row":[...]}]}]} to standard output.
convert_relate_response_to_neo4j_format() {
    jq -c '{results: [{columns: .data.fields, data: [.data.values[] | {row: .}]}]}'
}
