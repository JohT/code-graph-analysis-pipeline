// Add SemanticCodeIndexInternalSymbol and SCIP labels to all imported symbol nodes.
// Relate import uses a default label of 'ScipNode' for all symbol nodes since the standard CSV format lacks :LABEL column.
// This query adds the semantic code index label after import to enable downstream enrichment queries.

MATCH (n:ScipNode)
WHERE NOT n:External
  AND NOT n:Project
SET n:SCIP:SemanticCodeIndexInternalSymbol
RETURN count(*) AS labelledNodes
