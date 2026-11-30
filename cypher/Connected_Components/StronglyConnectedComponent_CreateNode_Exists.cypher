// Check if StronglyConnectedComponent nodes have already been created.
// Returns a sample component node if any exist, otherwise returns empty result.
// Used by execute_cypher_queries_until_results to skip CreateNode if already done.
//
// Note: This kind of idempotency check helps avoid creating duplicate component nodes,
// but is not safe for concurrent operations, as new nodes could be created after this check but before the actual creation step.
// This is unlikely to happen in practice since one analysis uses one database.
// 
// The dynamic label check: the memberType parameter combined with "Members" suffix
// must match a label on the component node (set by apoc.create.addLabels in CreateNode).

MATCH (component:StronglyConnectedComponent {memberType: $dependencies_projection_node})
WHERE component.name IS NOT NULL
      AND component.size IS NOT NULL
RETURN component.name AS componentName
      ,component.size AS componentSize
      ,component.density AS componentDensity
      ,component.classification AS componentClassification
      ,component.memberType AS memberType
LIMIT 1
