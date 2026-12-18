// Add :Git:Log:Commit multi-label and hash property alias to :Commit nodes imported by git-to-graph.
// Enables partial reuse of existing git-history analysis Cypher queries that match :Git:Log:Commit nodes.
// Note: Properties only available from git-to-graph: sha, subject, authored_at, files_changed.
// Properties NOT bridgeable: parent, message, author (name), timestamp_unix, isManualCommit, isMergeCommit.

MATCH (c:Commit)
SET c:Git:Log:Commit
SET c.hash = c.sha
RETURN count(c) AS writtenNodes
