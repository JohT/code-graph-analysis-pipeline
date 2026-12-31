// Classify :Commit nodes like Set_commit_classification_properties.cypher does for the CSV-imported git log schema.
// Sets isMergeCommit, isBotAuthor, isMavenCommit, isAutomatedCommit and isManualCommit.
// git-to-graph skips merge commits by design, so every imported commit is not a merge commit.
// Requires "Add_Author_Property_to_Commits.cypher" and "Add_Date_Property_to_Commits.cypher" (author and message).

MATCH (c:Commit)
WITH c
    ,coalesce(c.author, '')  CONTAINS '[bot]'    AS isBotAuthor
    ,coalesce(c.message, '') STARTS WITH '[maven' AS isMavenCommit
SET c.isMergeCommit     = false
   ,c.isBotAuthor       = isBotAuthor
   ,c.isMavenCommit     = isMavenCommit
   ,c.isAutomatedCommit = (isBotAuthor OR isMavenCommit)
   ,c.isManualCommit    = NOT (isBotAuthor OR isMavenCommit)
RETURN count(c) AS writtenNodes
