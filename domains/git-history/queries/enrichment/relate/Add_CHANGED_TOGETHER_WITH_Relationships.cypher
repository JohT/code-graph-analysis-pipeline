// Connect git files that were changed together frequently with "CHANGED_TOGETHER_WITH".
// Relate variant of Add_CHANGED_TOGETHER_WITH_relationships_to_git_log_files.cypher with the same filters and metrics.
// It builds file pairs with two UNWINDs because apoc.coll.combinations() is not available in Relate.
// The CO_CHANGED relationships of git-to-graph aren't used since they only provide the pair count.
// Requires HAS_FILE relationships, "isManualCommit" on commits and "Set_number_of_git_log_file_update_commits.cypher".

// Determine global file count threshold (filter out refactoring commits) and global update commits
MATCH (git_commit_global:Git:Log:Commit)-[:CONTAINS_CHANGED]->(git_file_global:Git:Log:File)
WHERE git_commit_global.isManualCommit
  AND NOT git_commit_global.isMergeCommit
 WITH git_commit_global, count(DISTINCT git_file_global) AS commitFileCount
 WITH percentileDisc(commitFileCount, 0.95) AS globalFileCountThreshold
     ,count(git_commit_global)              AS globalUpdateCommitCount
// Main section
MATCH (git_commit:Git:Log:Commit)-[:CONTAINS_CHANGED]->(git_file:Git:Log:File)
WHERE git_commit.isManualCommit
  AND NOT git_commit.isMergeCommit
MATCH (:Git&Repository)-[:HAS_FILE]->(git_file)
 WITH globalFileCountThreshold
     ,globalUpdateCommitCount
     ,git_commit
     ,collect(DISTINCT git_file) AS filesInCommit
// Limit the file count to min. 2 (changed together) and filter out large refactorings
WHERE size(filesInCommit) >= 2
  AND size(filesInCommit) <= globalFileCountThreshold
// Collect distinct pairs of files, (fileA, fileB) without (fileB, fileA)
UNWIND filesInCommit AS firstFile
UNWIND filesInCommit AS secondFile
 WITH globalUpdateCommitCount, git_commit, firstFile, secondFile
WHERE elementId(firstFile) < elementId(secondFile)
 WITH globalUpdateCommitCount
     ,firstFile
     ,secondFile
     ,count(DISTINCT git_commit.hash) AS updateCommitCount
// Filter out file pairs that weren't changed very often together
WHERE updateCommitCount > 2
 WITH *
     // Get the lowest number of git update commits of both files (file pair)
     ,CASE WHEN firstFile.updateCommitCount < secondFile.updateCommitCount
           THEN firstFile.updateCommitCount
           ELSE secondFile.updateCommitCount
      END AS minUpdateCommitCount
      // Expected likelihood that the first and the second file change together given complete randomness
     ,(toFloat(firstFile.updateCommitCount)  / globalUpdateCommitCount)
    * (toFloat(secondFile.updateCommitCount) / globalUpdateCommitCount) AS expectedCoUpdateSupport
MERGE (firstFile)-[pairwiseChange:CHANGED_TOGETHER_WITH]-(secondFile)
  SET pairwiseChange.updateCommitCount             = updateCommitCount
     ,pairwiseChange.updateCommitMinConfidence     = toFloat(updateCommitCount) / minUpdateCommitCount
     ,pairwiseChange.updateCommitSupport           = toFloat(updateCommitCount) / globalUpdateCommitCount
     ,pairwiseChange.updateCommitLift              = toFloat(updateCommitCount) / (globalUpdateCommitCount * expectedCoUpdateSupport)
     ,pairwiseChange.updateCommitJaccardSimilarity = toFloat(updateCommitCount) / (firstFile.updateCommitCount + secondFile.updateCommitCount - updateCommitCount)
RETURN count(pairwiseChange) AS writtenRelationships
