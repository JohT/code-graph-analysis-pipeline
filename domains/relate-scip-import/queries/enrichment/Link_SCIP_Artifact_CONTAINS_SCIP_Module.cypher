// Link SemanticCodeIndexInternalArtifact nodes to their contained SemanticCodeIndexInternalModule nodes via CONTAINS. Relate variant: matches artifacts by {packageId, packageManager} instead of {fqn: module + version}. Requires "Link_SCIP_Module_CONTAINS_SCIP_InternalSymbol.cypher" (Relate variant) and "Create_SCIP_Artifact_Nodes.cypher".

MATCH (m:SCIP:Module:SemanticCodeIndexInternalModule)-[:CONTAINS]->(t:SemanticCodeIndexInternalSymbol)
WHERE t.packageId IS NOT NULL AND t.packageManager IS NOT NULL
MATCH (a:SCIP:Artifact:SemanticCodeIndexInternalArtifact {packageId: t.packageId, packageManager: t.packageManager})
MERGE (a)-[:CONTAINS]->(m)
RETURN count(*) AS writtenRelationships
