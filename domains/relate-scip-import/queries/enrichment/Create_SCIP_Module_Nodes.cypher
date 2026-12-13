// Create SCIP:Module nodes from symbol module properties.
// Cross-file variant: creates Module nodes directly from the module property of SemanticCodeIndexInternalSymbol nodes.
// Requires cross-file admin import with module property populated on SemanticCodeIndexInternalSymbol nodes.

MATCH (t:SCIP:SemanticCodeIndexInternalSymbol)
WHERE t.module IS NOT NULL
WITH DISTINCT t.module AS moduleName
MERGE (m:SCIP:Module:SemanticCodeIndexInternalModule {name: moduleName, label: moduleName})
RETURN count(*) AS writtenNodes
