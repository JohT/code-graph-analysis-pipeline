// Add :Git:Log:File multi-label and fileName property alias to :File nodes imported by git-to-graph.
// Enables partial reuse of existing git-history analysis Cypher queries that match :Git:Log:File nodes.
// Note: 'path' (from git-to-graph) is the full path including the repository directory prefix.
// Properties bridged via Add_File_Date_Properties.cypher: createdAtDate, lastModificationAtDate, maxCommitSha.
// Properties NOT bridgeable: repositoryPath, deletedAt, createdAtEpoch.

MATCH (f:File)
SET f:Git:Log:File
SET f.fileName = f.path
RETURN count(f) AS writtenNodes
