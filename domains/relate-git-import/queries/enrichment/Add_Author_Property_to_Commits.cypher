// Add author property to :Commit nodes from the :Person node connected via :AUTHORED.
// Enables existing git-history analysis Cypher queries that use git_commit.author.
// Note: Only the first author per commit is used (each git-to-graph commit has exactly one author).

MATCH (p:Person)-[:AUTHORED]->(c:Commit)
SET c.author = p.name
RETURN count(c) AS writtenNodes
