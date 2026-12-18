// Add :Git:Log:Author multi-label to :Person nodes imported by git-to-graph.
// Enables partial reuse of existing git-history analysis Cypher queries that match :Git:Log:Author nodes.
// Properties already aligned: name (from most recent imported commit), email (the unique key).

MATCH (p:Person)
SET p:Git:Log:Author
RETURN count(p) AS writtenNodes
