// Add updateCommitCount property to :File:Git nodes counting how many commits touched each file.
// Enables the co-change rate calculation in List_git_files_that_were_changed_together_with_another_file.cypher.
// Note: Counts all TOUCHED relationships including those for files in multiple repositories.

MATCH (c:Commit)-[:TOUCHED]->(f:File:Git)
WITH f, count(c) AS updateCommitCount
SET f.updateCommitCount = updateCommitCount
RETURN count(f) AS writtenNodes
