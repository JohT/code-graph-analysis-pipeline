// Add :Git:Log:File multi-label to :File nodes imported by git-to-graph.
// Enables partial reuse of existing git-history analysis Cypher queries that match :Git:Log:File nodes.
// Note: 'path' (from git-to-graph) is the full path including the repository directory prefix.
// 'name' from git-to-graph includes the extension. It is removed here and set without extension (like on Neo4j)
// by the shared cypher/General_Enrichment/Add_file_name_and_extension.cypher.
// fileName, relativePath and repositoryPath are set by Add_Repository_And_Has_File_Relationships.cypher.
// createdAtEpoch and lastModificationAtEpoch are set by the shared Set_git_log_file_dates.cypher.
// Properties NOT bridgeable: deletedAt.

// Only files imported by git-to-graph are matched. SCIP files (:SCIP:File) have no 'path' and must stay untouched.
MATCH (f:File)
WHERE f.path IS NOT NULL
  AND NOT f:SCIP
SET f:Git:Log:File
REMOVE f.name
RETURN count(f) AS writtenNodes
