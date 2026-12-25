// Create index for the relative path of files (git data, Relate-specific).
// Indexes the relativePath property on :File nodes to speed up path-based queries in git history analysis.

CREATE INDEX INDEX_FILE_RELATIVE_PATH IF NOT EXISTS FOR (file:File) ON (file.relativePath)
