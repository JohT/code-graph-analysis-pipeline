// Create indexes for file identification (git data).
// Adapted from domains/git-history/queries/enrichment/Index_file_name.cypher and Index_file_relative_path.cypher.
// Indexes fileName and relativePath properties on :File nodes to speed up file identification and path-based queries.

CREATE INDEX INDEX_FILE_NAME IF NOT EXISTS FOR (t:File) ON (t.fileName);
CREATE INDEX INDEX_FILE_RELATIVE_PATH IF NOT EXISTS FOR (file:File) ON (file.relativePath)
