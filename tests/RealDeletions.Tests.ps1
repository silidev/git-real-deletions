$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $repoRoot 'lib\DiffParser.ps1')
. (Join-Path $repoRoot 'lib\DuplicateChecker.ps1')
. (Join-Path $repoRoot 'lib\SimilarityMatcher.ps1')
. (Join-Path $repoRoot 'lib\HtmlRenderer.ps1')

$script:TestFilePath = $PSCommandPath
$script:TestFileName = Split-Path -Leaf $PSCommandPath
$script:Passed = 0
$script:Failed = 0

function Assert-Equals {
    param(
        [string]$TestName,
        $Expected,
        $Actual
    )
    if ($Expected -eq $Actual) {
        $script:Passed++
    } else {
        $script:Failed++
        Write-Error "FAILED [$TestName] in $($script:TestFileName) ($($script:TestFilePath)): Expected '$Expected', got '$Actual'"
    }
}

function Test-ParseColorMovedDiff {
    $esc = [char]27
    $lines = @(
        "diff --git a/notes/a.md b/notes/a.md",
        "index 1111111..2222222 100644",
        "$esc[1m--- a/notes/a.md$esc[m",
        "$esc[1m+++ b/notes/a.md$esc[m",
        "$esc[36m@@ -1,4 +1,2 @@$esc[m",
        " context line",
        "$esc[31m-truly deleted line$esc[m",
        "$esc[2;35m-moved paragraph to b.md$esc[m",
        "$esc[32m+brand new line$esc[m",
        "diff --git a/notes/b.md b/notes/b.md",
        "index 3333333..4444444 100644",
        "$esc[1m--- a/notes/b.md$esc[m",
        "$esc[1m+++ b/notes/b.md$esc[m",
        "$esc[36m@@ -1 +1,2 @@$esc[m",
        "$esc[2;36m+moved paragraph to b.md$esc[m"
    )

    $files = Parse-ColorMovedDiff -Lines $lines
    Assert-Equals -TestName 'Test-ParseColorMovedDiff:FileCount' -Expected 2 -Actual $files.Count
    Assert-Equals -TestName 'Test-ParseColorMovedDiff:FileA_RealRemoved' -Expected 1 -Actual $files[0].realRemoved
    Assert-Equals -TestName 'Test-ParseColorMovedDiff:FileA_RealAdded' -Expected 1 -Actual $files[0].realAdded
    Assert-Equals -TestName 'Test-ParseColorMovedDiff:FileA_MovedOld' -Expected 1 -Actual $files[0].movedOld
    Assert-Equals -TestName 'Test-ParseColorMovedDiff:FileA_OnlyMoved' -Expected $false -Actual $files[0].onlyMoved
    Assert-Equals -TestName 'Test-ParseColorMovedDiff:FileB_MovedNew' -Expected 1 -Actual $files[1].movedNew
    Assert-Equals -TestName 'Test-ParseColorMovedDiff:FileB_OnlyMoved' -Expected $true -Actual $files[1].onlyMoved
}

function Test-MarkRepoDuplicates {
    $esc = [char]27
    $lines = @(
        "diff --git a/old/dup.md b/old/dup.md",
        "deleted file mode 100644",
        "$esc[36m@@ -1,3 +0,0 @@$esc[m",
        "$esc[31m-line already in target.md$esc[m",
        "$esc[31m-line only in deleted file$esc[m"
    )
    $files = Parse-ColorMovedDiff -Lines $lines

    $index = [System.Collections.Generic.Dictionary[string, System.Collections.Generic.List[string]]]::new()
    $list1 = [System.Collections.Generic.List[string]]::new()
    $list1.Add('new/target.md')
    $index['line already in target.md'] = $list1

    $list2 = [System.Collections.Generic.List[string]]::new()
    $list2.Add('old/dup.md')
    $index['line only in deleted file'] = $list2

    $marked = Mark-RepoDuplicates -Files $files -LineIndex $index
    Assert-Equals -TestName 'Test-MarkRepoDuplicates:RealRemoved' -Expected 1 -Actual $marked[0].realRemoved
    Assert-Equals -TestName 'Test-MarkRepoDuplicates:DuplicateRemoved' -Expected 1 -Actual $marked[0].duplicateRemoved
    Assert-Equals -TestName 'Test-MarkRepoDuplicates:Line0Kind' -Expected 'duplicate' -Actual $marked[0].hunks[0].lines[0].kind
    Assert-Equals -TestName 'Test-MarkRepoDuplicates:Line0DuplicateIn' -Expected 'new/target.md' -Actual $marked[0].hunks[0].lines[0].duplicateIn
    Assert-Equals -TestName 'Test-MarkRepoDuplicates:Line1Kind' -Expected 'removed' -Actual $marked[0].hunks[0].lines[1].kind
}

function Test-RenderRealDeletionsHtml {
    $esc = [char]27
    $lines = @(
        "diff --git a/a.md b/a.md",
        "$esc[36m@@ -1,2 +1,2 @@$esc[m",
        " ctx <tag>",
        "$esc[31m-deleted <script>$esc[m",
        "$esc[32m+added line$esc[m"
    )
    $files = Parse-ColorMovedDiff -Lines $lines
    $html = Render-RealDeletionsHtml -Files $files -Title 'Test Title' -Subtitle 'Test Sub'

    Assert-Equals -TestName 'Test-RenderHtml:DefaultBodyClasses' -Expected $true -Actual ($html.Contains('class="hide-added hide-moved hide-context hide-duplicates"'))
    Assert-Equals -TestName 'Test-RenderHtml:PreWrapOnDiffLine' -Expected $true -Actual ($html.Contains('.diff-line{padding:1px 14px;white-space:pre-wrap;'))
    Assert-Equals -TestName 'Test-RenderHtml:HtmlEncodedScript' -Expected $true -Actual ($html.Contains('-deleted &lt;script&gt;'))
    Assert-Equals -TestName 'Test-RenderHtml:FourCheckboxes' -Expected $true -Actual ($html.Contains('toggleAdded') -and $html.Contains('toggleMoved') -and $html.Contains('toggleDuplicates') -and $html.Contains('toggleContext'))
    Assert-Equals -TestName 'Test-RenderHtml:NoExcludedNoticeByDefault' -Expected $false -Actual ($html.Contains('Excluded from this report:'))
}

function Test-MatchSimilarLines {
    $esc = [char]27
    $lines = @(
        "diff --git a/notes/doc.md b/notes/doc.md",
        "$esc[36m@@ -1,4 +1,6 @@$esc[m",
        "$esc[31m-- 2026: Store backup codes in the secure draft folder.$esc[m",
        "$esc[31m-- 2026: Recovery only works with a backup code! A code alone is not enough.$esc[m",
        "$esc[31m-- Completely removed unrelated note that disappears.$esc[m",
        "$esc[32m+## Section A$esc[m",
        "$esc[32m+- 2026: Store backup codes in the ==secure draft folder==.$esc[m",
        "$esc[32m+## Section B$esc[m",
        "$esc[32m+- 2026: Recovery only works with a backup code. A code alone is not enough.$esc[m",
        "diff --git a/notes/other.md b/notes/other.md",
        "$esc[36m@@ -1,1 +1,1 @@$esc[m",
        "$esc[31m-- Paragraph moved across files with tiny wording tweak here.$esc[m",
        "diff --git a/notes/dest.md b/notes/dest.md",
        "$esc[36m@@ -1,1 +1,1 @@$esc[m",
        "$esc[32m+- Paragraph moved across files with tiny wording tweak now.$esc[m"
    )
    $files = Parse-ColorMovedDiff -Lines $lines
    $matched = Match-SimilarLines -Files $files

    Assert-Equals -TestName 'Test-MatchSimilarLines:File0RealRemoved' -Expected 1 -Actual $matched[0].realRemoved
    Assert-Equals -TestName 'Test-MatchSimilarLines:File0ModifiedCount' -Expected 2 -Actual $matched[0].modifiedCount
    Assert-Equals -TestName 'Test-MatchSimilarLines:Line0Kind' -Expected 'modified' -Actual $matched[0].hunks[0].lines[0].kind
    Assert-Equals -TestName 'Test-MatchSimilarLines:Line1Kind' -Expected 'modified' -Actual $matched[0].hunks[0].lines[1].kind
    Assert-Equals -TestName 'Test-MatchSimilarLines:Line2StaysRemoved' -Expected 'removed' -Actual $matched[0].hunks[0].lines[2].kind
    Assert-Equals -TestName 'Test-MatchSimilarLines:CrossFileRealRemoved' -Expected 0 -Actual $matched[1].realRemoved
    Assert-Equals -TestName 'Test-MatchSimilarLines:CrossFileModified' -Expected 1 -Actual $matched[1].modifiedCount
    Assert-Equals -TestName 'Test-MatchSimilarLines:CrossFileTarget' -Expected 'notes/dest.md' -Actual $matched[1].hunks[0].lines[0].movedToPath

    $html = Render-RealDeletionsHtml -Files $matched -Title 'Sim Test'
    Assert-Equals -TestName 'Test-MatchSimilarLines:HtmlHasInlineAdd' -Expected $true -Actual ($html.Contains('<ins class="idiff-add">==</ins>'))
    Assert-Equals -TestName 'Test-MatchSimilarLines:HtmlHasInlineDel' -Expected $true -Actual ($html.Contains('<del class="idiff-del">!</del>'))
    Assert-Equals -TestName 'Test-MatchSimilarLines:HtmlHasToggleModified' -Expected $true -Actual ($html.Contains('id="toggleModified" checked'))
}

function Test-ExcludePathsNotice {
    $html = Render-RealDeletionsHtml -Files @() -Title 'Excluded Test' -ExcludedPaths @('docs/internal', '.cache')
    Assert-Equals -TestName 'Test-ExcludePathsNotice:Present' -Expected $true -Actual ($html.Contains('<div class="notice">Excluded from this report: docs/internal, .cache</div>'))
}

Test-ParseColorMovedDiff
Test-MarkRepoDuplicates
Test-MatchSimilarLines
Test-RenderRealDeletionsHtml
Test-ExcludePathsNotice

Write-Output "Tests completed: $($script:Passed) passed, $($script:Failed) failed."
if ($script:Failed -gt 0) { exit 1 }
