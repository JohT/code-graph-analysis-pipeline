// Create nodes for strongly connected components and connect them to their members.
// All components (including single-member) are created to ensure cycle-free graph structure.
// Optimization: Pre-materialize internal edges per component via COLLECT, eliminating nested EXISTS checks.
// Requires "StronglyConnectedComponent_Write.cypher".

// 1) Select all code units that belong to a strongly connected component
//    and sort by degree (in + out dependencies) for representative naming
MATCH (codeUnit)
WHERE $dependencies_projection_node IN labels(codeUnit)
  AND codeUnit.communityStronglyConnectedComponentId IS NOT NULL
WITH codeUnit,
     COUNT{ (codeUnit)-[:DEPENDS_ON]-() } AS totalDegree
ORDER BY totalDegree DESC

// 2) Group code units by strongly connected component id
WITH codeUnit.communityStronglyConnectedComponentId AS componentId
    ,collect(codeUnit) AS members
    ,count(codeUnit) AS componentSize

// 3) Pre-collect all internal edges (source -> target within component).
//    Eliminates O(n²) nested EXISTS checks from original REDUCE.
WITH componentId
    ,members
    ,componentSize
    ,COLLECT {
       UNWIND members AS member
       MATCH (member)-[d:DEPENDS_ON]->(target)
       WHERE target IN members
       RETURN d
     } AS internalEdges

// 4) Count internal edges for density calculation
WITH componentId
    ,members
    ,componentSize
    ,size(internalEdges) AS internalEdgeCount

// 5) Calculate density: edge_count / (node_count * (node_count - 1))
WITH componentId
    ,members
    ,componentSize
    ,internalEdgeCount
    ,CASE WHEN componentSize * (componentSize - 1) = 0 THEN 0.0
          ELSE toFloat(internalEdgeCount) / (componentSize * (componentSize - 1))
     END AS density

// 6) Calculate cumulative weight across all internal and external dependencies.
//    Use pre-collected internalEdges to avoid redundant MATCH traversals.
WITH componentId
    ,members
    ,componentSize
    ,density
    ,REDUCE(totalWeight = 0, m IN members |
       totalWeight + REDUCE(depsWeight = 0, dep IN [(m)-[d:DEPENDS_ON]->() | d] | depsWeight + coalesce(dep[$dependencies_projection_weight_property], 0))) AS cumulativeWeight

// 7) Score components for complexity: size + density + weight, normalized to 0-1
WITH componentId
    ,members
    ,componentSize
    ,density
    ,cumulativeWeight
    ,CASE WHEN componentSize > 0 THEN toFloat(componentSize - 1) / 10.0 ELSE 0.0
     END AS sizeScore

// 8) Final complexity classification: combine normalized scores
WITH componentId
    ,members
    ,componentSize
    ,density
    ,cumulativeWeight
    ,ROUND((sizeScore * 0.4) + (density * 0.3) + 
           (CASE WHEN cumulativeWeight > 1000 THEN 1.0
                 WHEN cumulativeWeight > 100 THEN 0.5
                 ELSE 0.1
            END) * 0.3, 2) AS complexityScore

// 9) Classify by complexity score
WITH componentId
    ,members
    ,componentSize
    ,CASE WHEN complexityScore < 0.3 THEN 'Simple'
          WHEN complexityScore < 0.6 THEN 'Intermediate'
          ELSE 'Complex'
     END AS complexityClassification
    ,density
    ,cumulativeWeight
    ,complexityScore

// 10) Create the StronglyConnectedComponent node
// Use CREATE instead of MERGE to avoid scanning all existing SCC nodes (NodeByLabelScan bottleneck).
CREATE (component:StronglyConnectedComponent {id: componentId, memberType: $dependencies_projection_node})
WITH *
    ,CASE componentSize WHEN = 1 THEN 'Component ' ELSE 'Cycle group ' END AS componentNamePrefix
CALL apoc.create.addLabels(component, [$dependencies_projection_node + 'Members']) YIELD node
SET component.size = componentSize
   ,component.density = ROUND(density, 3)
   ,component.cumulativeWeight = cumulativeWeight
   ,component.complexityScore = complexityScore
   ,component.classification = complexityClassification
   ,component.name = componentNamePrefix + members[0].name

// 11) Connect members to the component
WITH component, members
UNWIND members AS codeUnit
CREATE (codeUnit)-[:IN_STRONGLY_CONNECTED_COMPONENT]->(component)
