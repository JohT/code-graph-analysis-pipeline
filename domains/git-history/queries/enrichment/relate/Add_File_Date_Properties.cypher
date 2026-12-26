// Add date properties to :File:Git nodes derived from their commit history.
// Enables existing git-history analysis queries that require file date columns.
// createdAtDate = date of the earliest commit to the file (approximates file creation date).
// lastModificationAtDate = date of the latest commit to the file.
// maxCommitSha = lexicographically largest sha among all commits that touched the file.
// Requires 'Add_Date_Property_to_Commits.cypher' to have run first (needs c.date).

MATCH (c:Commit)-[:TOUCHED]->(f:File:Git)
WITH f
    ,min(c.date) AS createdAtDate
    ,max(c.date) AS lastModificationAtDate
    ,max(c.sha)  AS maxCommitSha
SET f.createdAtDate          = createdAtDate
SET f.lastModificationAtDate = lastModificationAtDate
SET f.maxCommitSha           = maxCommitSha
RETURN count(f) AS writtenNodes
