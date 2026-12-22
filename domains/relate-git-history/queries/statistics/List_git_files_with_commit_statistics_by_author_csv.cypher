// List git files with commit statistics per author (Relate-compatible version).
// Adapted from domains/git-history/queries/statistics/List_git_files_with_commit_statistics_by_author_csv.cypher
// for use with Relate's native git-to-graph import.
// Requires 'Add_Date_Property_to_Commits.cypher' and 'Add_File_Date_Properties.cypher' enrichment.
//
// Key differences from Neo4j version:
// - Uses git-to-graph native schema: :Commit(:Git:Log), :File(:Git:Log), :Repository(:Git:Log)
// - Removed: percentileDisc() (not in Relate), epoch-based timestamps (not set by git-to-graph)
// - commitHashes: joined with reduce() instead of collect() — avoids JSON-array CSV encoding
// - lastCreationDate / lastModificationDate: taken from file properties set by Add_File_Date_Properties.cypher
//
// Note: deletedAt property is not set by git-to-graph. In CSV imports, deletedAt tracks
// when files were removed from tracked changes. For native git imports, all files in
// CONTAINS_CHANGED are considered active.

MATCH (git_repository:Git:Repository)-[:HAS_FILE]->(git_file:Git:Log:File)
MATCH (git_commit:Git:Log:Commit)-[:CONTAINS_CHANGED]->(git_file)
RETURN git_repository.name + '/' + coalesce(git_file.relativePath, git_file.fileName)                                         AS filePath
      ,git_commit.author                                                                                                        AS author
      ,count(DISTINCT git_commit.hash)                                                                                         AS commitCount
      ,reduce(acc = '', h IN collect(DISTINCT git_commit.hash) | CASE WHEN acc = '' THEN h ELSE acc + ',' + h END)             AS commitHashes
      ,date(max(git_commit.date))                                                                                               AS lastCommitDate
      ,git_file.createdAtDate                                                                                                   AS lastCreationDate
      ,git_file.lastModificationAtDate                                                                                         AS lastModificationDate
      ,duration.inDays(date(max(git_commit.date)), date()).days                                                                 AS daysSinceLastCommit
      ,duration.inDays(git_file.createdAtDate, date()).days                                                                    AS daysSinceLastCreation
      ,duration.inDays(git_file.lastModificationAtDate, date()).days                                                           AS daysSinceLastModification
      ,git_file.maxCommitSha                                                                                                    AS maxCommitSha
ORDER BY commitCount DESCENDING, filePath ASCENDING
LIMIT 1000
