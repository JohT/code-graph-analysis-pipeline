// Create index for commit hash property (git data, Relate-specific).
// Indexes the hash property on :Commit nodes to speed up deduplication and commit lookups.
// Note: hash is set as an alias for sha by Add_Git_Log_Commit_Labels.cypher.

CREATE INDEX INDEX_COMMIT_HASH IF NOT EXISTS FOR (n:Commit) ON (n.hash)
