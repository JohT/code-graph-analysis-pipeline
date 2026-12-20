// Create index for commit hash (git data).
// Adapted from domains/git-history/queries/enrichment/Index_commit_hash.cypher for Relate compatibility.
// Indexes the hash property on :Commit nodes to speed up deduplication and commit lookups.

CREATE INDEX INDEX_COMMIT_HASH IF NOT EXISTS FOR (n:Commit) ON (n.hash)
