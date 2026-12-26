// Create SCIP:Artifact nodes from symbol package properties.
// Relate variant: creates Artifact nodes directly from packageId and packageManager properties
// (cross-file admin import populates these directly, without requiring the fqn/module+version approach).
// Requires cross-file admin import with packageId and packageManager properties populated.
// Requires "Create_SCIP_Module_Nodes_For_Internal_Symbols.cypher".

MATCH (t:SCIP:SemanticCodeIndexInternalSymbol)
WHERE t.packageId IS NOT NULL
WITH DISTINCT t.packageId AS packageId, t.packageManager AS packageManager
MERGE (a:SCIP:Artifact:SemanticCodeIndexInternalArtifact {packageId: packageId, packageManager: packageManager, label: packageId})
RETURN count(*) AS writtenNodes
