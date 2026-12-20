// List git files with commit statistics per author (Relate-compatible version).
// Adapted from domains/git-history/queries/statistics/List_git_files_with_commit_statistics_by_author_csv.cypher
// for use with Relate's native git-to-graph import.
//
// Key differences from Neo4j version:
// - Uses git-to-graph native schema: :Commit(:Git:Log), :File(:Git:Log), :Repository(:Git:Log)
// - Removed: percentileDisc() (not in Relate), epoch-based timestamps (not set by git-to-graph)
// - Removed: duration calculations (not applicable without createdAt/lastModification timestamps)
// - Core metrics retained: commitCount, commitHashes, lastCommitDate per file and author
//
// Note: deletedAt property is not set by git-to-graph. In CSV imports, deletedAt tracks
// when files were removed from tracked changes. For native git imports, all files in
// CONTAINS_CHANGED are considered active.

MATCH (git_repository:Git:Repository)-[:HAS_FILE]->(git_file:Git:Log:File)
MATCH (git_commit:Git:Log:Commit)-[:CONTAINS_CHANGED]->(git_file)
RETURN git_repository.name + '/' + coalesce(git_file.relativePath, git_file.fileName) AS filePath
      ,git_commit.author                                     AS author
      ,count(DISTINCT git_commit.hash)                       AS commitCount
      ,collect(DISTINCT git_commit.hash)                     AS commitHashes
      ,date(max(git_commit.date))                            AS lastCommitDate
ORDER BY commitCount DESCENDING, filePath ASCENDING
LIMIT 1000
