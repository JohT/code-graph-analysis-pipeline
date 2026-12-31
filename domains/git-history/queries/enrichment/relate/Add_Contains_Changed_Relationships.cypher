// Add CONTAINS_CHANGED relationships as aliases for TOUCHED relationships from git-to-graph.
// Enables existing git-history analysis Cypher queries that use CONTAINS_CHANGED between commits and files.
// Note: git-to-graph uses TOUCHED; this bridges to the CSV-imported schema's CONTAINS_CHANGED name.

MATCH (c:Commit)-[:TOUCHED]->(f:Git:Log:File)
MERGE (c)-[:CONTAINS_CHANGED]->(f)
RETURN count(*) AS writtenRelationships
