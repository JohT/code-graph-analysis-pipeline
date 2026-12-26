// Create indexes for file identification (git data, Relate-specific).
// Indexes fileName and relativePath properties on :File nodes to speed up file identification
// and path-based queries in git history analysis.

CREATE INDEX INDEX_FILE_NAME IF NOT EXISTS FOR (t:File) ON (t.fileName);
CREATE INDEX INDEX_FILE_RELATIVE_PATH IF NOT EXISTS FOR (file:File) ON (file.relativePath)
