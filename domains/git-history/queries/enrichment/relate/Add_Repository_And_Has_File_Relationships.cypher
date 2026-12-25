// Add a :Git:Repository node and :HAS_FILE relationships for all files in the given repository.
// Also sets fileName and relativePath (path relative to the repository root) and repositoryPath on each file,
// and the repository properties fileName and absoluteFileName like the CSV-imported git log schema does.
// Enables existing git-history analysis Cypher queries that use HAS_FILE, fileName and relativePath.
// Requires parameters: $repoPath (absolute repository path, no trailing slash), $repoName.
// Uses $repoPath as the unique repository identity to avoid collisions between same-name repositories.

MATCH (f:File:Git)
WHERE f.path = $repoPath OR f.path STARTS WITH ($repoPath + '/')
MERGE (r:Git:Repository {path: $repoPath})
SET r.name             = $repoName
   ,r.fileName         = $repoName
   ,r.absoluteFileName = $repoPath
MERGE (r)-[:HAS_FILE]->(f)
SET f.relativePath   = substring(f.path, size($repoPath) + 1)
   ,f.fileName       = substring(f.path, size($repoPath) + 1)
   ,f.repositoryPath = $repoPath
RETURN count(f) AS writtenNodes
