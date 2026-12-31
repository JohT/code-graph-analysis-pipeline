// Create index for the file name of files (git data, Relate-specific).
// Indexes the fileName property on :File nodes to speed up file identification in git history analysis.

CREATE INDEX INDEX_FILE_NAME IF NOT EXISTS FOR (t:File) ON (t.fileName)
