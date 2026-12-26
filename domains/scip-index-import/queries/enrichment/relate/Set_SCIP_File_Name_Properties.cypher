// Set missing fileName property on SCIP:File:SemanticCodeIndexInternalFile nodes.
// Required for cyclic-dependencies queries which use fileName in cycle analysis.
// In Relate, the File node MERGE from Create_SCIP_File_Nodes.cypher may not set all properties.
// This enrichment explicitly computes and sets fileName from the relativePath.

MATCH (f:SCIP:File:SemanticCodeIndexInternalFile)
WHERE f.fileName IS NULL
  AND f.relativePath IS NOT NULL
 WITH f
     ,split(f.relativePath, '/')           AS filePathElements
  WITH f
      ,last(filePathElements)              AS computedFileName
  SET f.fileName = computedFileName
RETURN count(*) AS filesEnrichedWithFileName
