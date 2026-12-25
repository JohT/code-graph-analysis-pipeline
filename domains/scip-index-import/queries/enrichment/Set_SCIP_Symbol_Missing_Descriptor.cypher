// Set an empty "descriptor" on internal symbols without one (the "__file__" fallback symbols).
// LOAD CSV stores their quoted empty CSV field as "", while the admin CSV import stores no property at all.
// This keeps the schema the same for all import paths and for Neo4j and Relate.

MATCH (n:SCIP:SemanticCodeIndexInternalSymbol)
WHERE n.descriptor IS NULL
SET n.descriptor = ''
RETURN count(n) AS writtenNodes
