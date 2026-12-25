// Add date, timestamp, timestamp_unix and message properties to :Commit nodes.
// They are derived from the authored_at ISO 8601 timestamp and the subject (git-to-graph does not provide the full message)
// and match the properties of the CSV-imported git log schema (see Import_git_log_nodes_csv_data.cypher).
// Enables existing git-history analysis Cypher queries that use git_commit.date or git_commit.timestamp_unix.
// Note: authored_at timezone offsets are preserved during datetime parsing.

MATCH (c:Commit)
WITH c, datetime(c.authored_at) AS authoredAt
SET c.timestamp      = authoredAt
   ,c.timestamp_unix = authoredAt.epochSeconds
   ,c.date           = date(authoredAt)
   ,c.message        = c.subject
RETURN count(c) AS writtenNodes
