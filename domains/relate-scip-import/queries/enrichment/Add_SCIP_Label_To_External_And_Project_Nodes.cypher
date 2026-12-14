// Add SCIP label to all imported node types that lack it.
// Relate import creates External and Project nodes without the :SCIP label that downstream queries expect.

MATCH (n)
WHERE (n:External OR n:Project)
  AND NOT n:SCIP
SET n:SCIP
RETURN count(*) AS labelledNodes
