// Reset StronglyConnectedComponent nodes for the given memberType.
// Deletes all component nodes matching the memberType specified by $dependencies_projection_node.
// Used to ensure a clean state before creating new component nodes.
// Mainly intended for manual resets during development or testing.
//
// The dynamic label check: the memberType parameter combined with "Members" suffix
// must match a label on the component node (set by apoc.create.addLabels in CreateNode).

MATCH (component:StronglyConnectedComponent {memberType: $dependencies_projection_node})
DETACH DELETE component