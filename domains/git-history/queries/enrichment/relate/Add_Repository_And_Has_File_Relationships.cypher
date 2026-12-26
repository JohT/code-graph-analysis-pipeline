// Add a :Git:Repository node and :HAS_FILE relationships for all files in the given repository.
// Also sets the relativePath property on each file (path relative to the repository root).
// Enables existing git-history analysis Cypher queries that use HAS_FILE and relativePath.
// Requires parameters: $repoPath (absolute repository path, no trailing slash), $repoName.
// Note: If two repositories share the same name, they will share one Repository node.

MATCH (f:File:Git)
WHERE f.path STARTS WITH $repoPath
MERGE (r:Git:Repository {name: $repoName})
MERGE (r)-[:HAS_FILE]->(f)
SET f.relativePath = substring(f.path, size($repoPath) + 1)
RETURN count(f) AS writtenNodes
