// Link SemanticCodeIndexInternalModule nodes to other modules they depend on via DEPENDS_ON. Relate variant: uses .name property instead of .fqn. Requires "Create_SCIP_Module_Nodes.cypher" and symbol DEPENDS_ON relationships.

MATCH (sourceModule:SCIP:Module:SemanticCodeIndexInternalModule)
MATCH (sourceModule)<-[:CONTAINS]-(sourceSymbol:SemanticCodeIndexInternalSymbol)
MATCH (sourceSymbol)-[symbolDep:DEPENDS_ON]->(targetSymbol:SemanticCodeIndexInternalSymbol|SemanticCodeIndexExternalType)
MATCH (targetSymbol)<-[:CONTAINS]-(targetModule:SCIP:Module:SemanticCodeIndexInternalModule)
WHERE sourceModule <> targetModule
  AND sourceModule.name <> targetModule.name
WITH sourceModule
    ,targetModule
    ,sum(symbolDep.referenceCount) AS moduleDependencyReferenceCount
CALL { WITH sourceModule, targetModule, moduleDependencyReferenceCount
  MERGE (sourceModule)-[dependency:DEPENDS_ON]->(targetModule)
    SET dependency.referenceCount = moduleDependencyReferenceCount
} IN TRANSACTIONS OF 1000 ROWS
RETURN sourceModule.name, targetModule.name, moduleDependencyReferenceCount
