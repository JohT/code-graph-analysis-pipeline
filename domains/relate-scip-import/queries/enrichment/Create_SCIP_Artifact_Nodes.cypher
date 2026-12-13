// Create SCIP:Artifact nodes from symbol package properties.
// Cross-file variant: creates Artifact nodes directly from the packageId and packageManager properties.
// Requires cross-file admin import with packageId and packageManager properties populated.

MATCH (t:SCIP:SemanticCodeIndexInternalSymbol)
WHERE t.packageId IS NOT NULL
WITH DISTINCT t.packageId AS packageId, t.packageManager AS packageManager
MERGE (a:SCIP:Artifact:SemanticCodeIndexInternalArtifact {packageId: packageId, packageManager: packageManager, label: packageId})
RETURN count(*) AS writtenNodes
