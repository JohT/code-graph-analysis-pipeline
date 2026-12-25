// Add :Git:Log:Commit multi-label and hash property alias to :Commit nodes imported by git-to-graph.
// Enables partial reuse of existing git-history analysis Cypher queries that match :Git:Log:Commit nodes.
// Note: Properties only available from git-to-graph: sha, subject, authored_at, files_changed.
// Further properties are derived by Add_Date_Property_to_Commits.cypher and Add_Commit_Classification_Properties.cypher.
// Properties NOT bridgeable: parent.

MATCH (c:Commit)
SET c:Git:Log:Commit
SET c.hash = c.sha
RETURN count(c) AS writtenNodes
