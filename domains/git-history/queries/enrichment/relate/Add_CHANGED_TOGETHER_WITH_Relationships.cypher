// Create CHANGED_TOGETHER_WITH relationships from pre-computed CO_CHANGED relationships from git-to-graph.
// Enables partial reuse of existing git-history analysis Cypher queries using CHANGED_TOGETHER_WITH.
// Note: CO_CHANGED is directional (alphabetically smaller path to larger); CHANGED_TOGETHER_WITH is undirected.
// Note: Only updateCommitCount is available; confidence, support, lift, and Jaccard metrics require the full
// commit-level data that git-to-graph does not expose. Those properties remain unset.
// Note: The existing Add_CHANGED_TOGETHER_WITH_relationships_to_git_log_files.cypher uses apoc.coll.combinations()
// which is not available in Relate. This query uses the pre-computed CO_CHANGED instead.

MATCH (a:File)-[r:CO_CHANGED]->(b:File)
MERGE (a)-[changed:CHANGED_TOGETHER_WITH]-(b)
SET changed.updateCommitCount = r.count
RETURN count(changed) AS writtenRelationships
