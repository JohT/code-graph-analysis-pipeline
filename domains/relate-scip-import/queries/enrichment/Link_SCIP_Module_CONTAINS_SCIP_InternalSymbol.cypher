// Link SemanticCodeIndexInternalModule nodes to their contained SemanticCodeIndexInternalSymbol nodes via CONTAINS. Relate variant: matches modules by name property instead of extracting from file paths. Requires "Create_SCIP_Module_Nodes.cypher".

MATCH (t:SCIP:SemanticCodeIndexInternalSymbol)
WHERE t.module IS NOT NULL
MATCH (m:SCIP:Module:SemanticCodeIndexInternalModule {name: t.module})
MERGE (m)-[:CONTAINS]->(t)
RETURN count(*) AS writtenRelationships
