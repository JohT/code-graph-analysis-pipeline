// Add extension property to :File:Git nodes derived from their filename.
// Enables existing pairwise changed files queries that use extension for grouping and deduplication.
// Note: For hidden files like '.DS_Store', extension = 'DS_Store' (no leading dot).

MATCH (f:File:Git)
SET f.extension = reverse(split(reverse(f.name), '.')[0])
RETURN count(f) AS writtenNodes
