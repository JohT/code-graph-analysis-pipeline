// Create index for commit author property (Relate-specific, also compatible with Neo4j).
// The 'author' property is added to :Commit nodes by Add_Author_Property_to_Commits.cypher.
// This index speeds up grouping and filtering by commit author in analysis queries.

CREATE INDEX INDEX_COMMIT_AUTHOR IF NOT EXISTS FOR (n:Commit) ON (n.author)
