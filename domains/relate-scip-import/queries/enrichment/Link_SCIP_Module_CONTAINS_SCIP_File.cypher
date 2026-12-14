// Link SemanticCodeIndexInternalModule nodes to their contained SCIP File nodes via CONTAINS. Relate variant: assumes modules already have CONTAINS relationships to symbols via property matching. Requires "Link_SCIP_Module_CONTAINS_SCIP_InternalSymbol.cypher" (Relate variant) and "Create_SCIP_File_Nodes.cypher".

MATCH (module:SCIP:Module:SemanticCodeIndexInternalModule)-[:CONTAINS]->(moduleSymbol:SCIP:SemanticCodeIndexInternalSymbol)-[:SOURCE_FILE]->(moduleFile:SCIP:File)
MERGE (module)-[:CONTAINS]->(moduleFile)
RETURN count(*) AS writtenRelationships
