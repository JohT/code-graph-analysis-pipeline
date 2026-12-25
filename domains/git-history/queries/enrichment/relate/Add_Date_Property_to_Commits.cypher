// Add date property to :Commit nodes parsed from the authored_at ISO 8601 timestamp.
// Enables existing git-history analysis Cypher queries that use git_commit.date.
// Note: authored_at timezone offsets are preserved during datetime parsing.

MATCH (c:Commit)
SET c.date = date(datetime(c.authored_at))
RETURN count(c) AS writtenNodes
