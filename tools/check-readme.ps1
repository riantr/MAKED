# Check the claims in README.md against the tree.
#
#   .\tools\check-readme.ps1
#
# A document that states a number is a claim about the tree, and a claim
# that is not checked is a claim that rots. This README carried 389 backend
# tests, 112 frontend tests, 320 integration checks, 120 backend mutations,
# 44 frontend mutations and 180 anchors -- every one of them stale, and
# every one of them wrong in the same direction. A reader who checks the
# tree against the document finds the document wrong, and a project whose
# document is wrong is a project whose numbers cannot be used.
#
# So the check is an invariant, not a snapshot: **what the document states
# IS what the tree has**. The expected value is read from the document
# under audit; the actual value is derived from the tree; the two are
# compared. Adding a test then requires updating the document, and
# forgetting to is a red gate rather than a quiet lie.
#
# There are four kinds of claim here now, and each is checked in the way
# that fits it:
#
# The NUMBERS -- the test, mutation, anchor and gate counts -- are read out
# of the document and compared with counts derived from the tree.
#
# The COUNTS IN WORDS -- "seven tools", "ten pages", "Six jobs" -- are read
# the same way, because a count written as a word is a count like any other,
# and a gate that only reads digits lets the words rot.
#
# The LISTING -- the project structure -- has to name every source file, and
# a name has to appear as many times as the tree has files with that name.
#
# The VARIABLES -- the environment variables the server reads, and the
# defaults they have -- are derived from the code and compared with the
# table the document states, because that table is the first thing a reader
# copies from.
#
# It reads only. It never writes to the source tree, so it is safe to run
# at any time -- including while a mutation suite is running, though the
# answer is then only true between mutations.
#
# Exit codes:
#   0  every claim in the document matches the tree
#   1  a claim in the document does not match the tree
#
# A claim the document states in ONE place: the expected value from the tree,
# the stated value from the document, and the two compared.
function Test-Claim($label, $expected, $stated) {
  if ($null -eq $stated -or "$stated" -eq '') {
    Write-Output ("  {0,-20} the document does not state it" -f $label)
    Write-Output "*** FAIL ***"
    $script:failures++
    return
  }
  if ("$stated" -ne "$expected") {
    Write-Output ("  {0,-20} the tree has {1}, the document says {2}" -f $label, $expected, $stated)
    Write-Output "*** FAIL ***"
    $script:failures++
    return
  }
  Write-Output ("  ok      {0,-20} {1}" -f $label, $expected)
}

# The integration-check count is deliberately NOT derived here. It is the
# number of checks the integration suite actually ran, and some of its
# assertions sit in loops, so it cannot be derived from the script's text.
# The suite checks it against the document itself, at the end of a run,
# where it knows the count -- see the tail of tools/integration-test.ps1.

Set-Location (Split-Path -Parent (Split-Path -Parent $PSCommandPath))

$ErrorActionPreference = 'Continue'
$enc = New-Object System.Text.UTF8Encoding($false)

# The counter of the claims that do not match. It is set here, before
# anything can fail, because a check that ran before it was set would have
# its failure counted into a variable that is about to be reset.
$failures = 0

$readmePath = Join-Path $PWD 'README.md'
if (-not (Test-Path $readmePath)) {
  Write-Output "README.md is missing -- there is nothing to check."
  exit 1
}
# Read the document as UTF-8 whatever the console's code page is. The
# document carries Chinese, and a document read as ANSI is a document read
# as a different document.
$readme = [System.IO.File]::ReadAllText($readmePath, $enc)

# --- how the tree is counted -----------------------------------------------

# A MoonBit test is a `test "name" {` block or an `async test "name" {`
# one. Both shapes exist in this tree, and a counter that reads only the
# first one undercounts by the number of async tests -- which is how the
# stale 389 was produced in the first place.
#
# The pattern is anchored at the start of a line and requires the opening
# brace on the same line, so a doc comment that quotes a test declaration
# is not counted. The count this produces is the count `moon test`
# reports.
function Count-TestBlocks($dir) {
  $pattern = '(?m)^[ \t]*(async[ \t]+)?test[ \t]+"[^"\r\n]*"[ \t]*\{'
  $total = 0
  foreach ($f in (Get-ChildItem (Join-Path $PWD $dir) -Filter '*.mbt' -File)) {
    $text = [System.IO.File]::ReadAllText($f.FullName, $enc)
    $total += ([regex]::Matches($text, $pattern)).Count
  }
  $total
}

# A mutation is one `@{ name = ...; file = ...; old = ...; new = ... }`
# block in a mutation suite. The `name =` line is what identifies one, and
# there is exactly one per block.
function Count-Mutations($file) {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD $file), $enc)
  ([regex]::Matches($text, '(?m)^[ \t]*name[ \t]*=')).Count
}

# An anchor is one `old =` line. Every mutation has exactly one, so the
# anchors in a suite and the mutations in it are the same number -- which
# is what makes the anchor checker and the suite agree.
function Count-Anchors($file) {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD $file), $enc)
  ([regex]::Matches($text, '(?m)^[ \t]*old[ \t]*=')).Count
}

# The CI gates are the `gate "name"` calls in ci.sh's default case. The
# other two cases (--quick, --unit-only) run fewer, so the default arm is
# the one that is counted: the README says "CI gates", and the full run
# is the full run.
function Count-CiGates {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'ci.sh'), $enc)
  $lines = $text -split "`n"
  $start = -1
  for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match '^[ \t]*\*\)[ \t]*$') { $start = $i }
  }
  if ($start -lt 0) { return -1 }
  $count = 0
  for ($i = $start; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match '^[ \t]*esac[ \t]*$') { break }
    if ($lines[$i] -match '^[ \t]*gate[ \t]+"') { $count++ }
  }
  $count
}

# The project-structure listing.
#
# The README tells a reader what the project is made of, and the listing is
# the map. A file that is in the tree and not in the listing is a file the
# reader cannot find: the listing carried eleven of them, including the
# workspace -- the thing the reader is supposed to bring their own work
# into -- and the ring logo.
#
# So every source file has to be NAMED in the listing. Not merely the
# directory: a file listed by its directory alone is still a file the
# reader cannot point at.
#
# The listing is a fenced block, and only that block is searched. The
# document mentions file names in prose as well -- in the tools table, in
# the discussion of a gate -- and a mention there is not a place in the map.
function Get-StructureListing {
  $m = [regex]::Match($readme, '(?s)## Project Structure.*?```(.*?)```')
  if ($m.Success) { $m.Groups[1].Value } else { '' }
}

# The entries of the map that name test files.
#
# The scope is the name of the directory the map puts the entry in, and the
# count is the number of tests the entry claims.  An entry that claims no
# count has an empty count, and the gate says so.
#
# A glob is a name too: "*_test.mbt" names every file of that shape in the
# directory the entry sits in.
function Get-DocTestEntries($listing) {
  $entries = @()
  if ([string]::IsNullOrEmpty($listing)) { return $entries }
  $scope = ''
  foreach ($line in ($listing -split "`n")) {
    # the name is the first word after the drawing
    $rest = $line -replace '^[^A-Za-z0-9_*]+', ''
    if ($rest -eq '') { continue }
    # the comment is what follows the hash
    $comment = ''
    $hash = $rest.IndexOf('#')
    if ($hash -ge 0) {
      $comment = $rest.Substring($hash + 1)
      $rest = $rest.Substring(0, $hash)
    }
    $rest = $rest -replace '[ \t]+$', ''
    $name = ($rest -split '[ \t]+')[0]
    if ($name -eq '') { continue }
    # a directory is the scope of the entries that follow it
    if ($name.EndsWith('/')) {
      $scope = $name.Substring(0, $name.Length - 1)
      continue
    }
    # only the entries that name test files are read
    if (-not $name.EndsWith('test.mbt')) { continue }
    $stated = ''
    $m = [regex]::Match($comment, '[0-9]+[ \t]+tests')
    if ($m.Success) {
      $stated = ($m.Value -replace '[ \t].*$', '')
    }
    $entries += [pscustomobject]@{ scope = $scope; name = $name; count = $stated }
  }
  $entries
}

# The tree's files of tests.
#
# A file of tests is a file whose name ends in "_test.mbt" or "_wbtest.mbt".
# The scope is the name of the directory the file is in -- the name, and not
# the path, because the map names its directories by their own name too.
function Get-CodeTestFiles {
  $files = @()
  $pattern = '(?m)^[ \t]*(async[ \t]+)?test[ \t]+"[^"\r\n]*"[ \t]*\{'
  foreach ($tracked in @(& git ls-files 2>$null)) {
    $path = "$tracked"
    if ($path -notmatch '(_test|_wbtest)\.mbt$') { continue }
    $text = [System.IO.File]::ReadAllText((Join-Path $PWD $path), $enc)
    $held = ([regex]::Matches($text, $pattern)).Count
    $name = $path -replace '^.*/', ''
    $scope = ''
    if ($path -match '/') {
      $scope = $path -replace '/[^/]*$', ''
      $scope = $scope -replace '^.*/', ''
    }
    $files += [pscustomobject]@{ scope = $scope; name = $name; count = $held }
  }
  $files
}

# The total the map states for one directory.
#
# The map may name a directory's tests in more than one group -- the blackbox
# files and the whitebox ones -- and the total is the sum of the groups.
function Get-ListingScopeTotal($entries, $want) {
  $total = 0
  $found = $false
  foreach ($entry in $entries) {
    if ($entry.scope -ne $want) { continue }
    if ("$($entry.count)" -eq '') { continue }
    $total += [int]$entry.count
    $found = $true
  }
  if (-not $found) { return $null }
  $total
}

$structureListing = Get-StructureListing
$docTestEntries = @(Get-DocTestEntries $structureListing)
$codeTestFiles = @(Get-CodeTestFiles)
$backendListingTests = Get-ListingScopeTotal $docTestEntries 'backend'

# --- what the document says ------------------------------------------------
#
# Each check names two places in the document: the row of the count table
# in "Development Status", and the comment on the file in "Project
# Structure". Two places, one number, and both are checked -- a table
# that says 426 while the tree says 426 is no more right than a table that
# says 426 while the tree says 389.
function Get-DocumentNumber($pattern) {
  $m = [regex]::Match($readme, $pattern)
  if ($m.Success) { [int]$m.Groups[1].Value } else { $null }
}

function New-Check($label, $tablePattern, $treePattern, $actual) {
  [pscustomobject]@{
    label  = $label
    table  = Get-DocumentNumber $tablePattern
    tree   = Get-DocumentNumber $treePattern
    actual = $actual
  }
}

# A check whose second place in the document is a VALUE and not a pattern:
# the map may name a directory's tests in more than one group, and the total
# is the sum of the groups.
function New-CheckValue($label, $tablePattern, $treeValue, $actual) {
  [pscustomobject]@{
    label  = $label
    table  = Get-DocumentNumber $tablePattern
    tree   = $treeValue
    actual = $actual
  }
}

$backendTests = Count-TestBlocks 'backend'
$frontendTests = Count-TestBlocks 'frontend'
$backendMutations = Count-Mutations 'tools/mutate-backend.ps1'
$frontendMutations = Count-Mutations 'tools/mutate-frontend.ps1'
$loopMutations = Count-Mutations 'tools/mutate-loop.ps1'
$allAnchors = (Count-Anchors 'tools/mutate-backend.ps1') +
              (Count-Anchors 'tools/mutate-frontend.ps1') +
              (Count-Anchors 'tools/mutate-loop.ps1')
$ciGates = Count-CiGates

$checks = @(
  (New-CheckValue 'Backend tests' `
    '(?m)^\|\s*Backend tests\s*\|\s*(\d+)\s*\|' `
    $backendListingTests `
    $backendTests)
  (New-Check 'Frontend tests' `
    '(?m)^\|\s*Frontend tests\s*\|\s*(\d+)\s*\|' `
    'frontend_test\.mbt\s+#\s*(\d+)\s+tests' `
    $frontendTests)
  (New-Check 'Backend mutations' `
    '(?m)^\|\s*Backend mutations\s*\|\s*(\d+)\s*\|' `
    'mutate-backend\.ps1\s+#\s*(\d+)\s+mutations' `
    $backendMutations)
  (New-Check 'Frontend mutations' `
    '(?m)^\|\s*Frontend mutations\s*\|\s*(\d+)\s*\|' `
    'mutate-frontend\.ps1\s+#\s*(\d+)\s+mutations' `
    $frontendMutations)
  (New-Check 'Loop mutations' `
    '(?m)^\|\s*Loop mutations\s*\|\s*(\d+)\s*\|' `
    'mutate-loop\.ps1\s+#\s*(\d+)\s+mutations' `
    $loopMutations)
  (New-Check 'Mutation anchors' `
    '(?m)^\|\s*Mutation anchors\s*\|\s*(\d+)\s*\|' `
    'check-mutation-anchors\.ps1\s+#\s*(\d+)\s+anchors' `
    $allAnchors)
  (New-Check 'CI gates' `
    '(?m)^\|\s*CI gates\s*\|\s*(\d+)\s*\|' `
    'ci\.sh\s+#\s*(\d+)\s+gates' `
    $ciGates)
)

# The integration-check count is checked by the integration suite itself,
# because only a run knows how many checks it made. What is checked here
# is that the two places the document states it -- the count table and
# the project structure -- agree with each other. A document that says 359
# in one place and 320 in another is wrong in the same way a document
# that says 359 where the tree says 320 is wrong.
$integrationTable = Get-DocumentNumber '(?m)^\|\s*Integration checks\s*\|\s*(\d+)\s*\|'
$integrationTree = Get-DocumentNumber 'integration-test\.ps1\s+#\s*(\d+)\s+checks'

# --- the comparison --------------------------------------------------------
#
# One marker, `*** FAIL ***`, and the summary does not repeat it -- so a
# counter that counts the marker counts the failures once and once only.
foreach ($c in $checks) {
  $label = $c.label
  $actual = $c.actual
  $table = $c.table
  $tree = $c.tree
  if ($null -eq $actual -or $actual -lt 0) {
    Write-Output ("  {0,-20} could not be derived from the tree" -f $label)
    Write-Output "*** FAIL ***"
    $failures++
    continue
  }
  if ($null -eq $table) {
    Write-Output ("  {0,-20} the count table has no row for it" -f $label)
    Write-Output "*** FAIL ***"
    $failures++
    continue
  }
  if ($null -eq $tree) {
    Write-Output ("  {0,-20} the project structure has no count for it" -f $label)
    Write-Output "*** FAIL ***"
    $failures++
    continue
  }
  if ($table -ne $actual -or $tree -ne $actual) {
    Write-Output ("  {0,-20} the tree has {1}, the table says {2}, the structure says {3}" -f $label, $actual, $table, $tree)
    Write-Output "*** FAIL ***"
    $failures++
    continue
  }
  Write-Output ("  ok      {0,-20} {1}" -f $label, $actual)
}

# The mutation accounting: how many mutations there are, and what became of
# them. The headline says that every one of them has to be accounted for --
# all but one killed by the tests, and the one that was not deliberately
# equivalent.
#
# The three suites' counts are derived above. The total is their sum, the
# expected-equivalent mutations are the ones the suites mark as such, and
# the killed ones are the rest. A mutation the harness does not kill and
# does not expect to survive is a survivor, and a survivor is a failure the
# suite reports -- so the two numbers have to add up to the total.
function Count-EquivalentMutations {
  $total = 0
  foreach ($f in @('tools/mutate-backend.ps1', 'tools/mutate-frontend.ps1', 'tools/mutate-loop.ps1')) {
    $text = [System.IO.File]::ReadAllText((Join-Path $PWD $f), $enc)
    $total += ([regex]::Matches($text, '(?m)^[ \t]*equivalent = \$true[ \t]*\r?$')).Count
  }
  $total
}

$equivalentMutations = Count-EquivalentMutations
$totalMutations = $backendMutations + $frontendMutations + $loopMutations
$killedMutations = $totalMutations - $equivalentMutations

Test-Claim 'Mutation total' $totalMutations (Get-DocumentNumber '\*\*([0-9]+) mutations\*\*')
# The number is read with a character in front of it that is not a digit, so
# that the capture cannot start in the middle of the number and take the
# last digit of it. The bash twin uses the same pattern.
Test-Claim 'Mutation killed' $killedMutations (Get-DocumentNumber '[^0-9]([0-9]+) killed by the tests')

if ($null -eq $integrationTable -or $null -eq $integrationTree) {
  Write-Output ("  {0,-20} the document does not state it in both places" -f 'Integration checks')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($integrationTable -ne $integrationTree) {
  Write-Output ("  {0,-20} the table says {1} and the structure says {2}" -f 'Integration checks', $integrationTable, $integrationTree)
  Write-Output "*** FAIL ***"
  $failures++
} else {
  Write-Output ("  ok      {0,-20} {1} (the suite checks it at the end of a run)" -f 'Integration checks', $integrationTable)
}

# --- the project-structure listing ------------------------------------------
#
# Every source file has to be named in the listing, because the listing is
# the map a reader navigates by. A file that is in the tree and not in the
# listing is a file the reader cannot find.
#
# The test files are the exception: they are listed by their GLOB
# (`*_test.mbt`), which is a complete statement about them -- the listing
# says every test file in that directory is there. So the source files are
# the ones checked one by one.

$listing = $structureListing
if ([string]::IsNullOrEmpty($listing)) {
  Write-Output ("  {0,-20} the document has no project-structure listing" -f 'Structure listing')
  Write-Output "*** FAIL ***"
  $failures++
} else {
  $missing = @()
  $sourceFiles = @()
  # The directories are searched RECURSIVELY and the list does not name a
  # directory inside another one it already names: `research` covers
  # `research/notes`, and naming both would count the note twice and ask
  # the listing for it twice.
  foreach ($dir in @('backend', 'frontend', 'cmd', 'models', 'research', 'tools')) {
    $path = Join-Path $PWD $dir
    if (-not (Test-Path $path)) { continue }
    foreach ($f in (Get-ChildItem $path -File -Recurse | Where-Object { $_.Extension -in @('.mbt', '.json', '.yaml', '.yml', '.md', '.ps1', '.sh') })) {
      # The tools are listed individually with their own comments, and the
      # test files are covered by the glob, so neither is checked here.
      if ($f.Extension -in @('.ps1', '.sh')) { continue }
      if ($f.Name -match 'test') { continue }
      $sourceFiles += $f.Name
    }
  }
  # A NAME alone is not enough to say a file is listed: `entries.mbt` is in
  # both the backend and the frontend, and a listing that named only the
  # backend's would still contain the string "entries.mbt". So the name has
  # to appear at least as many times in the listing as the tree has files
  # with that name. That is what makes the check about the FILES rather
  # than about the strings.
  #
  # Both counts are of LINES, so the bash twin counts the same way.
  $listingLines = $listing -split "`n"
  $names = $sourceFiles | Sort-Object -Unique
  foreach ($name in $names) {
    $inTree = ($sourceFiles | Where-Object { $_ -eq $name }).Count
    $inListing = ($listingLines | Where-Object { $_.Contains($name) }).Count
    if ($inListing -lt $inTree) { $missing += $name }
  }
  if ($missing.Count -gt 0) {
    Write-Output ("  {0,-20} the listing does not name {1} file(s): {2}" -f 'Structure listing', $missing.Count, ($missing -join ', '))
    Write-Output "*** FAIL ***"
    $failures++
  } else {
    Write-Output ("  ok      {0,-20} {1} files, all named" -f 'Structure listing', $names.Count)
  }
}

# --- the test files the map names --------------------------------------------
#
# The map is a map of the tree, and the files of tests are part of the tree.
# The map states how many tests each group of test files holds, and the group
# is the name it writes -- a glob for the blackbox files, a glob for the
# whitebox ones.
#
# Nothing watched that.  The measurement: the backend's group was given a
# second entry of its own that held no tests at all, the total the map states
# for the backend stayed the same, and not one gate went red.  The map can
# say anything at all about a group, and a file of tests can be missing from
# the map entirely -- and the two whitebox test files were.
#
# The claim is read by its own shape.  An entry of the map that names test
# files -- a name that ends in "test.mbt", a glob or not -- states how many
# tests those files hold, and the number is the tree's.  The files an entry
# covers are the tree's files of tests in the directory the map puts the entry
# in, whose name the entry's own name matches.
#
# The count table's row is checked against the map's total as well, so the two
# places the document states the backend's total keep agreeing.

$testFilesBad = $false
$testFilesChecked = 0

# Does a name of the map cover the name of a file?  A glob covers every name
# it matches.
function Test-EntryCovers($name, $base) {
  if ($name -eq $base) { return $true }
  if (-not $name.Contains('*')) { return $false }
  $pattern = [regex]::Escape($name).Replace('\*', '.*')
  return [regex]::IsMatch($base, ('^' + $pattern + '$'))
}

if ($docTestEntries.Count -eq 0) {
  Write-Output ("  {0,-20} the map names no file of tests" -f 'Test files')
  Write-Output "*** FAIL ***"
  $failures++
} else {
  foreach ($testEntry in $docTestEntries) {
    $testTotal = 0
    foreach ($testFile in $codeTestFiles) {
      if ($testFile.scope -ne $testEntry.scope) { continue }
      if (-not (Test-EntryCovers $testEntry.name $testFile.name)) { continue }
      $testTotal += $testFile.count
    }
    $testFilesChecked++
    if ("$($testEntry.count)" -eq '') {
      Write-Output ("  {0,-20} the map says nothing about how many tests {1} holds" -f 'Test files', $testEntry.name)
      Write-Output "*** FAIL ***"
      $failures++
      $testFilesBad = $true
    } elseif ([int]$testEntry.count -ne $testTotal) {
      Write-Output ("  {0,-20} the map says {1} holds {2} tests, the tree has {3}" -f 'Test files', $testEntry.name, $testEntry.count, $testTotal)
      Write-Output "*** FAIL ***"
      $failures++
      $testFilesBad = $true
    }
  }
  foreach ($testFile in $codeTestFiles) {
    $testCovered = $false
    foreach ($testEntry in $docTestEntries) {
      if ($testEntry.scope -ne $testFile.scope) { continue }
      if (Test-EntryCovers $testEntry.name $testFile.name) { $testCovered = $true }
    }
    if (-not $testCovered) {
      Write-Output ("  {0,-20} the map does not name {1}/{2}" -f 'Test files', $testFile.scope, $testFile.name)
      Write-Output "*** FAIL ***"
      $failures++
      $testFilesBad = $true
    }
  }
}

if (-not $testFilesBad) {
  Write-Output ("  ok      {0,-20} {1} groups, all accounted for" -f 'Test files', $testFilesChecked)
}

# --- the variable table -----------------------------------------------------
#
# The README tells a reader which environment variables the server reads and
# what each one defaults to. That is a claim about the code, and it is the
# one a reader acts on first: it is the table they copy from.
#
# The variables are derived from the code -- the server's own settings, the
# files the backend reads, and the port the agent's server speaks on -- and
# the table has to list exactly those, with the default the code has. A
# variable the code reads and the table does not name is a setting nobody
# can turn; a default the table states and the code does not have is a
# setting that does something else.
#
# A variable with no default in the code is written `*(unset)*` in the
# document, because that is what it is: the code falls back to the built-in
# one, and the document says so.

# A set, in ONE order: the ordinal one, which is the order the bytes are
# in. The bash twin sorts with LC_ALL=C, which is the same order, so the
# two twins print the same message when a set does not match.
function Sort-Set($items) {
  [string[]]$out = @($items | Where-Object { $_ -ne '' })
  if ($out.Count -gt 1) {
    [Array]::Sort($out, [System.StringComparer]::Ordinal)
    $unique = @()
    foreach ($item in $out) {
      if ($unique.Count -eq 0 -or $unique[-1] -cne $item) { $unique += $item }
    }
    $out = $unique
  }
  $out
}

# Two lists compared by MEMBERSHIP: the same members and the same size.
# Comparing sorted strings would make the twins disagree the moment one of
# them sorted differently, and a message that differs between the twins is a
# message nobody can trust.
function Test-SameMembers($a, $b) {
  $e = @($a | Where-Object { $_ -ne '' })
  $s = @($b | Where-Object { $_ -ne '' })
  if ($e.Count -ne $s.Count) { return $false }
  foreach ($item in $e) {
    if ($s -cnotcontains $item) { return $false }
  }
  return $true
}

function Get-CodeVariables {
  $out = @()
  foreach ($file in @('cmd/server/main.mbt', 'cmd/mcp/main.mbt')) {
    $text = [System.IO.File]::ReadAllText((Join-Path $PWD $file), $enc)
    foreach ($m in [regex]::Matches($text, 'env_or\("(MAKED_[A-Z_]+)", "([^"]*)"\)')) {
      # An empty default is an unset one.
      $default = if ($m.Groups[2].Value -eq '') { 'unset' } else { $m.Groups[2].Value }
      $out += ("{0} {1}" -f $m.Groups[1].Value, $default)
    }
  }
  # The files the backend reads. They have no default: unset means the
  # built-in one.
  foreach ($f in (Get-ChildItem (Join-Path $PWD 'backend') -Filter '*.mbt' -File)) {
    $text = [System.IO.File]::ReadAllText($f.FullName, $enc)
    foreach ($m in [regex]::Matches($text, 'get_env_var\("(MAKED_[A-Z_]+)"\)')) {
      $out += ("{0} unset" -f $m.Groups[1].Value)
    }
  }
  Sort-Set $out
}

# The same, as the README's table states them.
function Get-DocVariables {
  $out = @()
  foreach ($line in ($readme -split "`r?`n")) {
    $m = [regex]::Match($line, '^\|\s*`(MAKED_[A-Z_]+)`\s*\|\s*([^|]*)\|')
    if ($m.Success) {
      $default = $m.Groups[2].Value.Trim().Replace('`', '')
      if ($default -eq '*(unset)*') { $default = 'unset' }
      $out += ("{0} {1}" -f $m.Groups[1].Value, $default)
    }
  }
  Sort-Set $out
}

# The files the README's own example commands point at. A reader copies
# those commands; a path that is not there is a command that fails on the
# first try.
function Get-DocExamplePaths {
  $out = @()
  foreach ($m in [regex]::Matches($readme, 'MAKED_(?:MODEL|RESEARCH|SOCIETY|CORPUS)=([^ \\\r\n]+)')) {
    $out += $m.Groups[1].Value
  }
  Sort-Set $out
}

$codeVariables = Get-CodeVariables
$docVariables = Get-DocVariables

if ($codeVariables.Count -eq 0) {
  Write-Output ("  {0,-20} no environment variable could be derived from the code" -f 'Variables')
  Write-Output "*** FAIL ***"
  $failures++
} elseif (Test-SameMembers $codeVariables $docVariables) {
  Write-Output ("  ok      {0,-20} {1}" -f 'Variables', $codeVariables.Count)
} else {
  Write-Output ("  {0,-20} the tree says [{1}], the table says [{2}]" -f 'Variables', ($codeVariables -join ' '), ($docVariables -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
}

$examplePaths = Get-DocExamplePaths
$missingPaths = @()
foreach ($path in $examplePaths) {
  if (-not (Test-Path (Join-Path $PWD $path))) { $missingPaths += $path }
}
if ($missingPaths.Count -gt 0) {
  Write-Output ("  {0,-20} the example commands name files that are not there: {1}" -f 'Example paths', ($missingPaths -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
} else {
  Write-Output ("  ok      {0,-20} {1}" -f 'Example paths', $examplePaths.Count)
}

# --- the slots the examples agree on -----------------------------------------
#
# The README shows a machine and a mapping table, and a reader copies both.
# The server refuses a table that drives a slot the machine does not have --
# "a rule that names a slot the running machine does not have is refused at
# start-up" -- so the two examples have to fit each other, or the reader is
# refused by the very rule the document quotes.
#
# Nothing watched it.  The measurement: the example table's fallback was
# pointed at a slot that nothing in the document defines, and all four gate
# suites went on saying that every claim in the documents matches the tree.
#
# The claim is read by its own shape.  The machine is the fenced block that
# carries the model's format, and the slots it defines are the ids in its
# "slots" array.  The table is the fenced block that carries the mapping
# table's format, and the slots it drives are the ones its rules name -- the
# fallback's slot among them.
#
# The comparison is the one the docs pair already holds the shipped pair to:
# the example machine's slots and the example table's slots are the same set.
# The server refuses a table that drives a slot the machine does not have,
# and a slot the table never reaches is an example that does not fit itself
# -- so both halves have to name the same slots.

# The blocks of the document: a line that starts with a fence opens one and
# the next fence closes it.  The bash twin reads the blocks the same way.
function Get-DocBlocks {
  $blocks = @()
  $inside = $false
  $buf = @()
  foreach ($line in ($readme -split "`r?`n")) {
    if ($line -match '^```') {
      if ($inside) { $blocks += ,($buf -join "`n") } else { $blocks += ,'' }
      $inside = -not $inside
      $buf = @()
      continue
    }
    if ($inside) { $buf += $line }
  }
  $blocks
}

# The slots the example machine defines.
function Get-DocExampleSlots {
  $out = @()
  foreach ($block in (Get-DocBlocks)) {
    if ($block -notmatch 'maked\.model\.v1') { continue }
    $inSlots = $false
    foreach ($line in ($block -split "`n")) {
      if ($line -match '"slots"') { $inSlots = $true; continue }
      if ($inSlots -and $line -match '^\s*\]') { $inSlots = $false; continue }
      if ($inSlots -and $line -match '"id":\s*"([^"]+)"') { $out += $Matches[1] }
    }
  }
  Sort-Set $out
}

# The slots the example table drives.
function Get-DocExampleTableSlots {
  $out = @()
  foreach ($block in (Get-DocBlocks)) {
    if ($block -notmatch 'maked\.research\.v1') { continue }
    foreach ($line in ($block -split "`n")) {
      if ($line -match 'slot:\s*([A-Za-z0-9_]+)') { $out += $Matches[1] }
    }
  }
  Sort-Set $out
}

$exampleSlots = @(Get-DocExampleSlots)
$exampleTableSlots = @(Get-DocExampleTableSlots)
$exampleSlotBad = $false
$exampleSlotChecked = 0
if ($exampleTableSlots.Count -eq 0) {
  Write-Output ("  {0,-20} the example table drives no slot at all" -f 'Example slots')
  Write-Output "*** FAIL ***"
  $failures++
  $exampleSlotBad = $true
} elseif (-not (Test-SameMembers $exampleSlots $exampleTableSlots)) {
  Write-Output ("  {0,-20} the example machine says [{1}], the example table says [{2}]" -f 'Example slots', ($exampleSlots -join ' '), ($exampleTableSlots -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
  $exampleSlotBad = $true
} else {
  $exampleSlotChecked = $exampleSlots.Count
}
if (-not $exampleSlotBad) {
  Write-Output ("  ok      {0,-20} {1} slots, the machine and the table agree" -f 'Example slots', $exampleSlotChecked)
}

# --- the record the document shows ---------------------------------------------
#
# The workspace is the one part of the server a reader is meant to change, and the
# README shows a record going in. The server reads three fields and writes two
# of its own, and a record whose field names are wrong is the quietest failure
# in the project: the server does not refuse it, it stores an empty body and
# answers 201, and the reader is left with a record that lost what they wrote.
#
# Nothing watched it. The measurement: the document was given a record with a
# field the server does not read, and the server was given a field the
# document does not send, and all four gate suites went on saying that every
# claim in the documents matches the tree.
#
# The claim is read by its own shape. The tree's claim is the function that
# reads a submitted record, and the constants that say how long a title and a
# body may be. The document's claim is the block that posts a record, and the
# sentence that says what the server refuses.
#
# The comparison is by MEMBERSHIP: the order the fields are written in says
# nothing, and a message that differs between the twins is a message nobody
# can trust.

# The fields the server reads out of a submitted record.
function Get-CodeEntryFields {
  $out = @()
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/entries.mbt'), $enc)
  $inside = $false
  foreach ($line in ($text -split "`r?`n")) {
    if ($line -match '^pub fn Entry::from_json') { $inside = $true; continue }
    if ($inside -and $line -match '^\}') { $inside = $false }
    if ($inside) {
      foreach ($m in [regex]::Matches($line, 'json_string\(json, "(?<f>[^"]+)"\)')) {
        $out += $m.Groups['f'].Value
      }
    }
  }
  Sort-Set $out
}

# The domain letters a record may carry.
function Get-CodeEntryDomains {
  $out = @()
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/entries.mbt'), $enc)
  $inside = $false
  foreach ($line in ($text -split "`r?`n")) {
    if ($line -match '^pub fn entry_domains\(\)') { $inside = $true; continue }
    if ($inside -and $line -match '^\}') { $inside = $false }
    if ($inside) {
      foreach ($m in [regex]::Matches($line, '"(?<d>[A-Z])"')) {
        $out += $m.Groups['d'].Value
      }
    }
  }
  Sort-Set $out
}

# The limits a title and a body are held to.
function Get-CodeEntryLimits {
  $out = @()
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/entries.mbt'), $enc)
  foreach ($m in [regex]::Matches($text, 'pub const MAX_ENTRY_(?<w>[A-Z]+) : Int32 = (?<n>[0-9]+)')) {
    $out += ($m.Groups['w'].Value.ToLowerInvariant() + ' ' + $m.Groups['n'].Value)
  }
  $out
}

# The block that posts a record: the fenced block that names the route.
function Get-DocEntryBlock {
  $out = ''
  $inside = $false
  $block = @()
  foreach ($line in ($readme -split "`r?`n")) {
    if ($line -match '^```') {
      if ($inside) {
        $text = $block -join "`n"
        if ($text -match '/api/entries') { $out = $text }
        $block = @()
      } else {
        $block = @()
      }
      $inside = -not $inside
      continue
    }
    if ($inside) { $block += $line }
  }
  $out
}

# The fields the document's record sends.
function Get-DocEntryFields {
  $out = @()
  foreach ($m in [regex]::Matches((Get-DocEntryBlock), '"(?<f>[a-z_]+)":')) {
    $out += $m.Groups['f'].Value
  }
  Sort-Set $out
}

# The domain the document's record carries.
function Get-DocEntryDomain {
  $m = [regex]::Match((Get-DocEntryBlock), '"domain": "(?<d>[^"]*)"')
  if (-not $m.Success) { return '' }
  $m.Groups['d'].Value
}

# The limits the document says a record is refused over.
function Get-DocEntryLimits {
  $out = @()
  $text = $readme -replace "`r`n", "`n"
  $title = [regex]::Match($text, 'the title is longer than (?<n>[0-9,]+)')
  if ($title.Success) { $out += ('title ' + ($title.Groups['n'].Value -replace ',', '')) }
  $body = [regex]::Match($text, 'the body is longer than (?<n>[0-9,]+)')
  if ($body.Success) { $out += ('body ' + ($body.Groups['n'].Value -replace ',', '')) }
  $out
}

$codeEntryFields = @(Get-CodeEntryFields)
$codeEntryDomains = @(Get-CodeEntryDomains)
$codeEntryLimits = @(Get-CodeEntryLimits)
$docEntryFields = @(Get-DocEntryFields)
$docEntryDomain = Get-DocEntryDomain
$docEntryLimits = @(Get-DocEntryLimits)
$entryRecordBad = $false
$entryRecordClaims = 0
if ($codeEntryFields.Count -eq 0) {
  Write-Output ("  {0,-20} no field could be derived from the server" -f 'Entry record')
  Write-Output "*** FAIL ***"
  $failures++
  $entryRecordBad = $true
} elseif ($docEntryFields.Count -eq 0) {
  Write-Output ("  {0,-20} the document sends no record at all" -f 'Entry record')
  Write-Output "*** FAIL ***"
  $failures++
  $entryRecordBad = $true
} elseif (-not (Test-SameMembers $codeEntryFields $docEntryFields)) {
  Write-Output ("  {0,-20} the server reads [{1}], the document sends [{2}]" -f 'Entry record', ($codeEntryFields -join ' '), ($docEntryFields -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
  $entryRecordBad = $true
} else {
  $entryRecordClaims++
}
if (-not $entryRecordBad) {
  if (-not $docEntryDomain) {
    Write-Output ("  {0,-20} the document sends no domain at all" -f 'Entry record')
    Write-Output "*** FAIL ***"
    $failures++
    $entryRecordBad = $true
  } elseif ($codeEntryDomains -cnotcontains $docEntryDomain) {
    Write-Output ("  {0,-20} the document sends the domain {1}, which is not one of [{2}]" -f 'Entry record', $docEntryDomain, ($codeEntryDomains -join ' '))
    Write-Output "*** FAIL ***"
    $failures++
    $entryRecordBad = $true
  } else {
    $entryRecordClaims++
  }
}
if (-not $entryRecordBad) {
  $entryLimitBad = $false
  foreach ($pair in $codeEntryLimits) {
    $parts = $pair -split ' '
    $what = $parts[0]
    $treeLimit = $parts[1]
    $docLimit = ''
    foreach ($d in $docEntryLimits) {
      $dparts = $d -split ' '
      if ($dparts[0] -eq $what) { $docLimit = $dparts[1] }
    }
    if (-not $treeLimit -or -not $docLimit) {
      Write-Output ("  {0,-20} the {1} limit is not stated on both sides" -f 'Entry record', $what)
      Write-Output "*** FAIL ***"
      $failures++
      $entryLimitBad = $true
      break
    }
    if ($treeLimit -ne $docLimit) {
      Write-Output ("  {0,-20} the {1} limit is {2}, the document says {3}" -f 'Entry record', $what, $treeLimit, $docLimit)
      Write-Output "*** FAIL ***"
      $failures++
      $entryLimitBad = $true
      break
    }
    $entryRecordClaims++
  }
  if ($entryLimitBad) { $entryRecordBad = $true }
}
if (-not $entryRecordBad) {
  Write-Output ("  ok      {0,-20} {1} claims" -f 'Entry record', $entryRecordClaims)
}

# --- the links the document carries -------------------------------------------
#
# A link that points at a file that is not there sends the reader to nothing,
# and the reader cannot tell that the link is broken -- it looks exactly like
# a link that works. The example paths above are the paths a reader copies
# into a shell; these are the paths a reader clicks.
#
# A link is RELATIVE when it does not begin with a scheme, so a link to a
# page on the web is left alone. A fragment is dropped: `page.md#section`
# points at a place inside a file, and it is the file that has to be there.
#
# The link is resolved against the directory the document is in, which is
# where a reader's browser resolves it from.

$readmeDir = [System.IO.Path]::GetDirectoryName('README.md')
if ([string]::IsNullOrEmpty($readmeDir)) { $readmeDir = '.' }

$brokenLinks = @()
$linkCount = 0
foreach ($m in [regex]::Matches($readme, '\]\(([^)]+)\)')) {
  $link = $m.Groups[1].Value
  # A link may carry a title after the path: `page.md "the title"`. The path
  # is what has to be there.
  if ($link -notmatch '^\s*(\S*)') { continue }
  $link = $Matches[1]
  if ($link.StartsWith('#')) { continue }
  if ($link -match '^[a-zA-Z][a-zA-Z0-9+.-]*:') { continue }
  $hash = $link.IndexOf('#')
  if ($hash -ge 0) { $link = $link.Substring(0, $hash) }
  if ($link -eq '') { continue }
  $linkCount++
  $target = Join-Path (Join-Path $PWD $readmeDir) $link
  if (-not (Test-Path $target)) {
    $brokenLinks += ("{0} -> {1}" -f 'README.md', $link)
  }
}
if ($brokenLinks.Count -gt 0) {
  Write-Output ("  {0,-20} these links point at files that are not there: {1}" -f 'Document links', ($brokenLinks -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
} else {
  Write-Output ("  ok      {0,-20} {1}" -f 'Document links', $linkCount)
}

# --- the commands the document names -------------------------------------------
#
# The README's first commands are the ones a reader runs before anything
# else: `moon run --release --target native cmd/server`, and the same for
# the agent's server. A command that names a package the tree does not have
# fails on the first try, with an error about a directory that is not there.
#
# The packages are the ones under cmd/ that carry a manifest of their own.
# The document may name fewer of them than there are -- the browser app is
# served by the same process as the API and has no command of its own -- but
# every package it names has to be there.

function Get-CodeCmdPackages {
  $out = @()
  foreach ($dir in @(Get-ChildItem -Path (Join-Path $PWD 'cmd') -Directory)) {
    if (Test-Path (Join-Path $dir.FullName 'moon.pkg')) {
      $out += ('cmd/' + $dir.Name)
    }
  }
  Sort-Set $out
}

# The command packages the README names.
function Get-DocCmdPackages {
  $out = @()
  foreach ($m in [regex]::Matches($readme, 'cmd/[a-z][a-z0-9_-]*')) { $out += $m.Groups[0].Value }
  Sort-Set $out
}

$codeCmds = @(Get-CodeCmdPackages)
$docCmds = @(Get-DocCmdPackages)
if ($codeCmds.Count -eq 0) {
  Write-Output ("  {0,-20} no command package could be derived from the tree" -f 'Commands')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($docCmds.Count -eq 0) {
  Write-Output ("  {0,-20} the document names no command" -f 'Commands')
  Write-Output "*** FAIL ***"
  $failures++
} else {
  $missingCmd = @()
  foreach ($pkg in $docCmds) {
    if ($codeCmds -cnotcontains $pkg) { $missingCmd += $pkg }
  }
  if ($missingCmd.Count -gt 0) {
    Write-Output ("  {0,-20} the document names commands the tree does not have: {1}" -f 'Commands', ($missingCmd -join ' '))
    Write-Output "*** FAIL ***"
    $failures++
  } else {
    Write-Output ("  ok      {0,-20} {1}" -f 'Commands', $docCmds.Count)
  }
}

# --- the compile targets the document states ---------------------------------
#
# The first commands in the README are the ones a reader runs before anything
# else: `moon run --release --target native cmd/server`, and the same for the
# agent's server. A target the package does not declare fails on the first
# try, with an error from the toolchain -- and not a word from the document
# that sent them there.
#
# The claim is read by its own shape. The target is the argument of
# "--target", and the package is the path that follows it. A path that names a
# file is the package that holds the file. A command with no package after the
# target speaks for the module, and the module declares its own targets.
#
# The packages are the tree's own: a directory that carries a manifest. The
# targets are the five the toolchain knows.

# The targets each package of the tree declares.
function Get-CodePkgTargets {
  $out = @{}
  foreach ($rel in @(& git ls-files 2>$null)) {
    if ($rel -notmatch '(^|/)moon\.pkg$') { continue }
    if ($rel -ceq 'moon.pkg') { continue }
    $pkg = ($rel -replace '/moon\.pkg$', '')
    $file = Join-Path $PWD $rel
    if (-not (Test-Path $file)) { continue }
    $text = [System.IO.File]::ReadAllText($file, $enc)
    $m = [regex]::Match($text, 'supported_targets\s*=\s*"([^"]*)"')
    if (-not $m.Success) { continue }
    $out[$pkg] = $m.Groups[1].Value
  }
  $out
}

# The targets the module declares.
function Get-ModuleTargets {
  $file = Join-Path $PWD 'moon.mod'
  if (-not (Test-Path $file)) { return '' }
  $text = [System.IO.File]::ReadAllText($file, $enc)
  $m = [regex]::Match($text, 'supported_targets\s*=\s*"([^"]*)"')
  if (-not $m.Success) { return '' }
  $m.Groups[1].Value
}

# The package a path names: the path itself when it carries a manifest, and
# the directory that carries it when the path names a file.
function Get-PathPackage($path) {
  if ($path -eq '') { return '' }
  $dir = $path
  while ($dir -ne '' -and $dir -ne '/') {
    if (Test-Path (Join-Path $PWD ($dir + '/moon.pkg'))) { return $dir }
    $slash = $dir.LastIndexOf('/')
    if ($slash -lt 0) { break }
    $dir = $dir.Substring(0, $slash)
  }
  ''
}

# The claims the document makes about a target: the line, the target, and the
# path that follows it. The path is empty when the command names no package.
#
# A comment is not part of the command.
function Get-DocTargetClaims {
  $out = @()
  $lines = [System.IO.File]::ReadAllLines($readmePath, $enc)
  for ($i = 0; $i -lt $lines.Length; $i++) {
    $text = $lines[$i]
    $hash = $text.IndexOf('#')
    if ($hash -ge 0) { $text = $text.Substring(0, $hash) }
    $rest = $text
    while ($rest.Contains('--target ')) {
      $rest = $rest.Substring($rest.IndexOf('--target ') + 9)
      $m = [regex]::Match($rest, '^(\S+)(.*)$')
      if (-not $m.Success) { break }
      $target = $m.Groups[1].Value
      $rest = $m.Groups[2].Value
      if ($target -cnotin @('wasm-gc', 'wasm', 'native', 'js', 'all')) { continue }
      $pm = [regex]::Match($rest, '^\s*([A-Za-z0-9_./-]+)')
      $path = ''
      if ($pm.Success) { $path = $pm.Groups[1].Value }
      $out += [pscustomobject]@{ line = ($i + 1); target = $target; path = $path }
    }
  }
  $out
}

$script:pkgTargets = Get-CodePkgTargets
$script:moduleTargets = Get-ModuleTargets

$script:targetClaimCount = 0
$script:targetBad = $false
foreach ($claim in @(Get-DocTargetClaims)) {
  $target = $claim.target
  $path = $claim.path
  if ($path -ne '') {
    $pkg = Get-PathPackage $path
    if ($pkg -eq '') { continue }
    if (-not $script:pkgTargets.ContainsKey($pkg)) { continue }
    $declared = $script:pkgTargets[$pkg]
    $scope = $pkg
  } else {
    if ($script:moduleTargets -eq '') { continue }
    $declared = $script:moduleTargets
    $scope = 'the module'
  }
  $script:targetClaimCount++
  $has = $false
  if ($target -ceq 'all') {
    # "all" is the toolchain's own word for every target a scope supports.
    if ($declared -ne '') { $has = $true }
  } else {
    foreach ($part in (@($declared -split '\+'))) {
      if ($part -ceq $target) { $has = $true; break }
    }
  }
  if (-not $has) {
    Write-Output ("  {0,-20} {1} line {2} says {3} is built for {4}, but the tree says {5}" -f 'Compile target', 'README.md', $claim.line, $scope, $target, $declared)
    Write-Output "*** FAIL ***"
    $failures++
    $script:targetBad = $true
  }
}

if ($script:pkgTargets.Count -eq 0) {
  Write-Output ("  {0,-20} no package target could be derived from the tree" -f 'Compile target')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($script:targetClaimCount -eq 0) {
  Write-Output ("  {0,-20} the document states no compile target at all" -f 'Compile target')
  Write-Output "*** FAIL ***"
  $failures++
} elseif (-not $script:targetBad) {
  Write-Output ("  ok      {0,-20} {1} claims" -f 'Compile target', $script:targetClaimCount)
}

# --- the platforms the document labels a package with ------------------------
#
# The README labels the packages with the platform they are built for: the
# backend package is native, the frontend package is js. A label the package
# does not carry sends a reader to the wrong platform.
#
# The claim is read by its own shape: a path that names a package, and a
# platform in parentheses on the same line. The path comes before the label,
# and it is a path -- it carries a slash.
#
# The platform qualifies one of two paths, and the two are read one at a
# time. A path that comes right before the parentheses qualifies them, as in
# "`riantr/MAKED/backend` (native". And a path in a line that has a comment
# qualifies a platform in that comment, as in "backend/   # the loop (native)".
#
# The paths are the tree's own, and a path may carry the module's name in
# front of it: "riantr/MAKED/backend" is the package "backend".

# The module's name, so that a path may carry it in front.
function Get-ModuleName {
  $file = Join-Path $PWD 'moon.mod'
  if (-not (Test-Path $file)) { return '' }
  $text = [System.IO.File]::ReadAllText($file, $enc)
  $m = [regex]::Match($text, '(?m)^name\s*=\s*"([^"]*)"')
  if (-not $m.Success) { return '' }
  $m.Groups[1].Value
}

# The package a labelled path names: the module's name is taken off the front
# and a trailing slash off the end, and the rest is a path of the tree.
function Get-LabelPackage($path) {
  if ($path -eq '') { return '' }
  $p = $path
  if ($script:moduleName -ne '' -and $p.StartsWith($script:moduleName + '/')) {
    $p = $p.Substring($script:moduleName.Length + 1)
  }
  if ($p.EndsWith('/')) { $p = $p.Substring(0, $p.Length - 1) }
  Get-PathPackage $p
}

# The path a label names, in the text before it: the last word of that text,
# and the path at the end of that word.
#
# The path is the trailing run of path characters, because a graph writes it
# inside a quoted label: label="backend/ (native)".
function Get-LabelPath($text) {
  if ($text -eq '') { return '' }
  $t = $text.TrimEnd()
  if ($t -eq '') { return '' }
  $m = [regex]::Match($t, '(\S+)$')
  if (-not $m.Success) { return '' }
  $word = $m.Groups[1].Value
  # The backticks are the tree's own quoting, and they are not part of the
  # path.
  $word = $word -replace '`', ''
  $pm = [regex]::Match($word, '([A-Za-z0-9_./-]+)$')
  if (-not $pm.Success) { return '' }
  $path = $pm.Groups[1].Value
  if ($path -notmatch '/') { return '' }
  $path
}

# The claims the document makes about a platform: the line, the package, and
# the platform the label gives it.
function Get-DocPlatformClaims {
  $out = @()
  $lines = [System.IO.File]::ReadAllLines($readmePath, $enc)
  $re = [regex]'\((wasm-gc|wasm|native|js|all)([^A-Za-z0-9_-]|$)'
  for ($i = 0; $i -lt $lines.Length; $i++) {
    $scan = $lines[$i]
    while ($true) {
      $m = $re.Match($scan)
      if (-not $m.Success) { break }
      $platform = $m.Groups[1].Value
      $prefix = $scan.Substring(0, $m.Index)
      $hash = $prefix.IndexOf('#')
      if ($hash -ge 0) {
        # The label is in a comment, and the path is the one before it.
        $path = Get-LabelPath $prefix.Substring(0, $hash)
      } else {
        $path = Get-LabelPath $prefix
      }
      if ($path -ne '') {
        $pkg = Get-LabelPackage $path
        if ($pkg -ne '') {
          $out += [pscustomobject]@{ line = ($i + 1); pkg = $pkg; platform = $platform }
        }
      }
      $scan = $scan.Substring($m.Index + $m.Length)
    }
  }
  $out
}

$script:moduleName = Get-ModuleName

$script:platformClaimCount = 0
$script:platformBad = $false
foreach ($claim in @(Get-DocPlatformClaims)) {
  if (-not $script:pkgTargets.ContainsKey($claim.pkg)) { continue }
  $declared = $script:pkgTargets[$claim.pkg]
  $script:platformClaimCount++
  $has = $false
  if ($claim.platform -ceq 'all') {
    if ($declared -ne '') { $has = $true }
  } else {
    foreach ($part in (@($declared -split '\+'))) {
      if ($part -ceq $claim.platform) { $has = $true; break }
    }
  }
  if (-not $has) {
    Write-Output ("  {0,-20} {1} line {2} labels {3} as {4}, but the tree says {5}" -f 'Package platform', 'README.md', $claim.line, $claim.pkg, $claim.platform, $declared)
    Write-Output "*** FAIL ***"
    $failures++
    $script:platformBad = $true
  }
}

if ($script:platformClaimCount -eq 0) {
  Write-Output ("  {0,-20} the document labels no package with a platform" -f 'Package platform')
  Write-Output "*** FAIL ***"
  $failures++
} elseif (-not $script:platformBad) {
  Write-Output ("  ok      {0,-20} {1} claims" -f 'Package platform', $script:platformClaimCount)
}

# --- the API map ------------------------------------------------------------
#
# The README carries a table of every route the server registers, and that
# table is the map a reader navigates by. A route the table does not name is
# a route nobody can find, and a row the server does not serve is a promise
# the server does not keep.
#
# The routes are derived from the registrations in backend/api.mbt -- the
# same derivation the documents gate uses -- and the two sets are compared.
#
# The README's OTHER mentions of a path are checked as well. A path in
# prose carries a concrete value where the route has a parameter, as in
# /api/loop/reset/knowledge, and it has to resolve to a route that takes a
# parameter there.

function Get-TreeRoutes {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/api.mbt'), $enc)
  $flat = $text -replace "`r?`n", ' '
  $out = @()
  foreach ($m in [regex]::Matches($flat, 'app\.(get|post|put|delete|patch)\(\s*"([^"]+)"')) {
    $out += ("{0} {1}" -f $m.Groups[1].Value.ToUpper(), $m.Groups[2].Value)
  }
  Sort-Set $out
}

# The README's API table, as "METHOD path".
function Get-DocApiTable {
  $out = @()
  foreach ($line in ($readme -split "`r?`n")) {
    $m = [regex]::Match($line, '^\|\s*`(GET|POST|PUT|DELETE|PATCH)`\s*\|\s*`(/api/[^`]+)`')
    if ($m.Success) {
      $out += ("{0} {1}" -f $m.Groups[1].Value, $m.Groups[2].Value)
    }
  }
  Sort-Set $out
}

# Every path the README mentions, wherever it mentions it.
function Get-DocApiPaths {
  $out = @()
  foreach ($m in [regex]::Matches($readme, '/api/[A-Za-z0-9/:_.-]*')) {
    $path = $m.Groups[0].Value
    $path = $path -replace '[.,)]+$', ''
    $path = $path -replace '\?.*$', ''
    $out += $path
  }
  Sort-Set $out
}

$treeRoutes = Get-TreeRoutes
$docApiTable = Get-DocApiTable

if ($treeRoutes.Count -eq 0) {
  Write-Output ("  {0,-20} no route could be derived from the code" -f 'API routes')
  Write-Output "*** FAIL ***"
  $failures++
} elseif (Test-SameMembers $treeRoutes $docApiTable) {
  Write-Output ("  ok      {0,-20} {1}" -f 'API routes', $treeRoutes.Count)
} else {
  Write-Output ("  {0,-20} the tree has [{1}], the table has [{2}]" -f 'API routes', ($treeRoutes -join ' '), ($docApiTable -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
}

# The routes as patterns, so that a concrete value in a path can match the
# parameter of a route. A parameter becomes "any segment but the slash".
$routePatterns = @()
foreach ($route in $treeRoutes) {
  $path = $route.Substring($route.IndexOf(' ') + 1)
  $routePatterns += [regex]::Replace($path, ':[A-Za-z_]+', '[^/]+')
}

$unresolved = @()
foreach ($path in (Get-DocApiPaths)) {
  $matched = $false
  foreach ($pattern in $routePatterns) {
    if ($path -cmatch "^$pattern$") { $matched = $true; break }
  }
  if (-not $matched) { $unresolved += $path }
}
if ($unresolved.Count -gt 0) {
  Write-Output ("  {0,-20} the document names paths the server does not serve: {1}" -f 'API paths', ($unresolved -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
} else {
  Write-Output ("  ok      {0,-20} {1}" -f 'API paths', (Get-DocApiPaths).Count)
}

# --- the method a document names next to a path --------------------------------
#
# The README names a method and a path together in its prose -- "GET
# /api/loop/status" -- and the gate above holds the PATH.  The METHOD was not
# held at all: a README that said "POST /api/model" would have gone unnoticed,
# and a reader writing a client against the document would have posted to a
# route the server only answers with a GET.
#
# The tree is the source: the routes the server registers, and the method each
# one is registered under.  A path can be registered under more than one method
# -- /api/entries is a GET and a POST -- so the method is part of the route and
# not a decoration on the path.
#
# The claim is found by its own shape: a method, and a path that starts with
# /api/.  The path may carry a query ("?lang=zh"), a concrete value where the
# tree has a parameter ("/api/pages/model"), or a star that names a family
# ("/api/loop/*").  Each of those is a claim about a route, and each of them is
# held to the tree.
#
# The comparison is one way: the document names the routes a reader is meant to
# call, and the server may serve more.
#
# The gate prints the SET the document names and not its size: a count cannot
# see two twins reading two different sets of the same size.

# The methods the document names next to a path, as "METHOD path".
#
# The URL of a command is not part of the claim -- "POST
# http://127.0.0.1:8080/api/entries" is a claim about the method and the path,
# and the host it names is the reader's, not the server's -- so the host is
# taken off before the claim is read.
function Get-DocApiMethods {
  $out = @()
  $re = '(GET|POST|PUT|DELETE|PATCH)(\|(GET|POST|PUT|DELETE|PATCH))*\s+(https?://[^/\s`"\\]*)?/api/[A-Za-z0-9_:/.~*-]+'
  foreach ($m in [regex]::Matches($readme, $re)) {
    $text = $m.Value
    $text = [regex]::Replace($text, 'https?://[^/\s]*', '')
    $text = [regex]::Replace($text, '\s+', ' ')
    $text = [regex]::Replace($text, '\.$', '')
    $parts = $text -split ' '
    $methods = $parts[0] -split '\|'
    $path = $parts[1]
    foreach ($method in $methods) {
      if ($method -ne '') { $out += ("{0} {1}" -f $method, $path) }
    }
  }
  Sort-Set $out
}

# The methods the tree serves at a path.  A path that ends in a star names a
# family, and a family is served by the routes under it.
function Get-ApiMethodsAt($path, $routes) {
  $out = @()
  $family = $false
  $prefix = $path
  if ($path.EndsWith('*')) {
    $family = $true
    $prefix = $path.Substring(0, $path.Length - 1).TrimEnd('/')
  } elseif ($path.EndsWith('/')) {
    $family = $true
    $prefix = $path.TrimEnd('/')
  }
  foreach ($route in $routes) {
    $rmethod = $route.Substring(0, $route.IndexOf(' '))
    $rpath = $route.Substring($route.IndexOf(' ') + 1)
    if ($family) {
      if ($rpath -ceq $prefix -or $rpath.StartsWith($prefix + '/')) { $out += $rmethod }
    } else {
      $pattern = [regex]::Replace($rpath, ':[A-Za-z_]+', '[^/]+')
      if ($path -cmatch "^$pattern$") { $out += $rmethod }
    }
  }
  Sort-Set $out
}

$docApiMethods = Get-DocApiMethods
$apiMethodsBad = $false
if ($docApiMethods.Count -eq 0) {
  Write-Output ("  {0,-20} the document names no method next to a path" -f 'API methods')
  Write-Output "*** FAIL ***"
  $failures++
  $apiMethodsBad = $true
} else {
  foreach ($claim in $docApiMethods) {
    $method = $claim.Substring(0, $claim.IndexOf(' '))
    $path = $claim.Substring($claim.IndexOf(' ') + 1)
    $served = Get-ApiMethodsAt $path $treeRoutes
    $want = ($served -join ' ')
    if ($want -eq '') { $want = 'nothing' }
    if (-not ($served -ccontains $method)) {
      Write-Output ("  {0,-20} the document names [{1}], and the tree serves that path with [{2}]" -f 'API methods', $claim, $want)
      Write-Output "*** FAIL ***"
      $failures++
      $apiMethodsBad = $true
    }
  }
}
if (-not $apiMethodsBad) {
  Write-Output ("  ok      {0,-20} {1}" -f 'API methods', ($docApiMethods -join ' '))
}

# The entry point the discovery document names, and the one the document
# states. An agent that calls the wrong one gets nowhere, so the method the
# server tells it to call and the method the README tells it to call have to
# be the same.
function Get-CodeEntryPoint {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/agent.mbt'), $enc)
  $m = [regex]::Match($text, '"entry_point": "([^"]+)"')
  if ($m.Success) { $m.Groups[1].Value } else { '' }
}

# The entry point the document states. The sentence is found by its own
# shape -- "entry point is" -- so a method named in some other part of the
# document is not read as a claim about this one. The lines are joined
# first, because the sentence can wrap.
function Get-DocEntryPoint {
  $flat = ($readme -replace "`r?`n", ' ') -replace ' +', ' '
  $m = [regex]::Match($flat, 'entry point is `([^`]+)`')
  if ($m.Success) { $m.Groups[1].Value } else { '' }
}
# --- the protocol version ---------------------------------------------------
#
# The README states which version of the Model Context Protocol MAKED speaks,
# in a sentence and in three example commands. All of them have to be the
# version the server answers to: an agent that reads a version the server
# does not speak cannot call it.

function Get-CodeProtocol {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/agent.mbt'), $enc)
  $m = [regex]::Match($text, '"mcp": "(\d{4}-\d{2}-\d{2})"')
  if (-not $m.Success) { return '' }
  $m.Groups[1].Value
}

function Get-DocProtocols {
  $out = @()
  foreach ($m in [regex]::Matches($readme, '\d{4}-\d{2}-\d{2}')) {
    $out += $m.Groups[0].Value
  }
  Sort-Set $out
}

$entryPoint = Get-CodeEntryPoint
$docEntryPoint = Get-DocEntryPoint
if ([string]::IsNullOrEmpty($entryPoint)) {
  Write-Output ("  {0,-20} the tree does not name an entry point" -f 'Entry point')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ([string]::IsNullOrEmpty($docEntryPoint)) {
  Write-Output ("  {0,-20} the document does not state the entry point" -f 'Entry point')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($entryPoint -cne $docEntryPoint) {
  Write-Output ("  {0,-20} the tree says {1}, the document says {2}" -f 'Entry point', $entryPoint, $docEntryPoint)
  Write-Output "*** FAIL ***"
  $failures++
} else {
  Write-Output ("  ok      {0,-20} {1}" -f 'Entry point', $entryPoint)
}

$protocol = Get-CodeProtocol
if ([string]::IsNullOrEmpty($protocol)) {
  Write-Output ("  {0,-20} the tree does not name a protocol version" -f 'Protocol version')
  Write-Output "*** FAIL ***"
  $failures++
} else {
  $wrong = @(Get-DocProtocols | Where-Object { $_ -cne $protocol })
  if ($wrong.Count -gt 0) {
    Write-Output ("  {0,-20} the document names [{1}], the tree names {2}" -f 'Protocol version', ($wrong -join ' '), $protocol)
    Write-Output "*** FAIL ***"
    $failures++
  } else {
    Write-Output ("  ok      {0,-20} {1}" -f 'Protocol version', $protocol)
  }
}

# --- the versions the document names ---------------------------------------
#
# The README names the versions of the libraries MAKED is built on, with a
# link to each one, and it names its own version. A library version the
# manifest does not pin is a version the reader would install, and it is not
# the one this project runs; a version of MAKED's own that is not the
# manifest's is a version that was never published.
#
# The module path decides which of the two it is: a path under the module's
# own name is MAKED, and anything else is a library.

function Get-DocVersions {
  $out = @()
  foreach ($m in [regex]::Matches($readme, '[A-Za-z_][A-Za-z0-9_./-]*@[0-9]+\.[0-9]+\.[0-9]+')) {
    # The link's own prefix is not part of the module path.
    $out += ($m.Groups[0].Value -replace '^mooncakes\.io/docs/', '')
  }
  Sort-Set $out
}

$moonMod = [System.IO.File]::ReadAllText((Join-Path $PWD 'moon.mod'), $enc)
$moduleName = [regex]::Match($moonMod, '(?m)^name = "([^"]+)"').Groups[1].Value
$moduleVersion = [regex]::Match($moonMod, '(?m)^version = "([^"]+)"').Groups[1].Value
$dependencyPins = @()
foreach ($m in [regex]::Matches($moonMod, '(?m)^ *"([^"]+)@([^"]+)"')) {
  $dependencyPins += ("{0} {1}" -f $m.Groups[1].Value, $m.Groups[2].Value)
}

$wrongVersion = @()
foreach ($stated in (Get-DocVersions)) {
  $parts = $stated -split '@'
  $module = $parts[0]
  $version = $parts[1]
  if ($module -eq $moduleName -or $module.StartsWith("$moduleName/")) {
    if ($version -cne $moduleVersion) { $wrongVersion += $stated }
  } else {
    if ($dependencyPins -cnotcontains "$module $version") { $wrongVersion += $stated }
  }
}
if ($wrongVersion.Count -gt 0) {
  Write-Output ("  {0,-20} the document names versions the manifest does not pin: {1}" -f 'Referenced versions', ($wrongVersion -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
} else {
  Write-Output ("  ok      {0,-20} {1}" -f 'Referenced versions', (Get-DocVersions).Count)
}

# --- the release the document names ------------------------------------------
#
# The README tells a reader which release they are looking at, and it says so
# twice: once at the top of the document and once at the foot of it. The
# number it prints there is the module's own version -- the one in moon.mod --
# and it is written with a leading "v", the way a release is named everywhere
# else.
#
# The "referenced versions" check above reads the versions the document names
# in the `name@version` form, so the mooncakes link and the package pin are
# covered by it. The bare `v0.1.9` is not: a release name is not a reference
# to a module, and a README that names a release the module never had is a
# README a reader cannot install from.
#
# The claim is found by its own shape -- the words "current release" -- so a
# library version mentioned somewhere else in the document is not read as a
# claim about MAKED's own release. Every line that makes the claim has to
# name the module's version, so the two lines that make it agree with each
# other as well as with the tree.

function Get-DocReleaseVersions {
  $out = @()
  foreach ($line in ($readme -split "`r?`n")) {
    if ($line -imatch 'current release') {
      foreach ($m in [regex]::Matches($line, 'v[0-9]+\.[0-9]+\.[0-9]+([-+][0-9A-Za-z.+-]+)?')) {
        $out += ($m.Groups[0].Value -replace '^v', '')
      }
    }
  }
  Sort-Set $out
}

$docReleaseVersions = @(Get-DocReleaseVersions)
if ($docReleaseVersions.Count -eq 0) {
  Write-Output ("  {0,-20} the document does not name the current release" -f 'Release version')
  Write-Output "*** FAIL ***"
  $failures++
} else {
  $wrongRelease = @($docReleaseVersions | Where-Object { $_ -cne $moduleVersion })
  if ($wrongRelease.Count -gt 0) {
    Write-Output ("  {0,-20} the document names [{1}], the module has {2}" -f 'Release version', ($wrongRelease -join ' '), $moduleVersion)
    Write-Output "*** FAIL ***"
    $failures++
  } else {
    Write-Output ("  ok      {0,-20} {1}" -f 'Release version', $moduleVersion)
  }
}

# --- the assets the release carries -------------------------------------------
#
# The README's table of the ready-to-run builds names three files, and the
# release workflow is what builds them. The names have to be the same: a
# reader who downloads "maked-0.1.9-linux-x86_64.tar.gz" from a release
# that carried "maked-0.1.9-linux-amd64.tar.gz" is a reader with a 404.
#
# The workflow's matrix is the source: each entry says which platform the
# binary is for and how it is archived, and the asset is the two of them
# with the version in the middle. The matrix is read as pairs -- a target
# and the archive that goes with it -- because a target without its
# archive is not an asset.

function Get-CodeReleaseAssets {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD '.github/workflows/publish.yml'), $enc)
  $out = @()
  $target = ''
  $archive = ''
  foreach ($line in ($text -split "`r?`n")) {
    if ($line -match '^\s*- os:') {
      if ($target -ne '' -and $archive -ne '') { $out += ("maked-<version>-{0}.{1}" -f $target, $archive) }
      $target = ''
      $archive = ''
    } elseif ($line -match '^\s*target:\s*(\S+)') {
      $target = $Matches[1]
    } elseif ($line -match '^\s*archive:\s*(\S+)') {
      $archive = $Matches[1]
    }
  }
  if ($target -ne '' -and $archive -ne '') { $out += ("maked-<version>-{0}.{1}" -f $target, $archive) }
  Sort-Set $out
}

# The assets the README's table names.
function Get-DocReleaseAssets {
  $out = @()
  foreach ($m in [regex]::Matches($readme, 'maked-<version>[a-z0-9._-]+')) { $out += $m.Groups[0].Value }
  Sort-Set $out
}

$codeAssets = @(Get-CodeReleaseAssets)
$docAssets = @(Get-DocReleaseAssets)
if ($codeAssets.Count -eq 0) {
  Write-Output ("  {0,-20} no asset could be derived from the workflow" -f 'Release assets')
  Write-Output "*** FAIL ***"
  $failures++
} elseif (Test-SameMembers $codeAssets $docAssets) {
  Write-Output ("  ok      {0,-20} {1}" -f 'Release assets', $codeAssets.Count)
} else {
  Write-Output ("  {0,-20} the workflow says [{1}], the document says [{2}]" -f 'Release assets', ($codeAssets -join ' '), ($docAssets -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
}

# --- what the release carries -------------------------------------------------
#
# The release carries the web server, the browser bundle and the agent's
# server, and the document says so.  The release workflow is what decides
# whether the agent's server is shipped, so the workflow and the document
# have to say the same thing -- and the workflow has THREE facts to say, not
# one: it has to BUILD the agent's server, and it has to put it in the
# archive on EVERY platform it builds for.  A workflow that builds it and
# does not ship it spends three minutes compiling a binary nobody
# receives; a workflow that ships it on one platform and not on the others
# ships a release that is right on a third of the platforms.
#
# The paths the workflow copies are what the archive has.  A path it only
# MENTIONS is not a path the archive has: the executable is made executable
# with a chmod, and a chmod names a file the archive does not have.
#
# The document's side is the negation, not the phrase.  A sentence that says
# the server IS in the release carries the same words as one that says it is
# not, and only the negation tells the two apart; a rule that looked for the
# phrase alone would read a document that says the opposite as a document
# that says nothing, and let the claim through.  So the count of the
# un-negated phrase is the total minus the negated one, and a document that
# says neither is a document that does not say.
function Get-PublishedCopies {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD '.github/workflows/publish.yml'), $enc)
  $out = @()
  foreach ($m in [regex]::Matches($text, '(?m)(^|\s)(cp|Copy-Item)\s[^\r\n|]*stage[/\\]maked[/\\][A-Za-z0-9_.-]+')) {
    $path = [regex]::Match($m.Value, 'stage[/\\]maked[/\\][A-Za-z0-9_.-]+').Value
    $out += ($path -replace '\\', '/')
  }
  Sort-Set $out
}
$releasePublishText = [System.IO.File]::ReadAllText((Join-Path $PWD '.github/workflows/publish.yml'), $enc)
$releaseBuildsMcp = ([regex]::Matches($releasePublishText, 'moon build [^\r\n]*cmd/mcp')).Count
$publishCopies = Get-PublishedCopies
$unixStagesMcp = ($publishCopies -ccontains 'stage/maked/mcp')
$windowsStagesMcp = ($publishCopies -ccontains 'stage/maked/mcp.exe')
$releaseClaimTotal = ([regex]::Matches($readme, 'in the published release artifacts')).Count
$releaseClaimNot = ([regex]::Matches($readme, 'not[^.\r\n]{0,8}in the published release artifacts')).Count
$releaseClaimYes = $releaseClaimTotal - $releaseClaimNot

# The platforms the agent's server is missing from, as a SET: a count says
# how many are gone and not which.
$missingStaged = @()
if (-not $unixStagesMcp) { $missingStaged += 'stage/maked/mcp' }
if (-not $windowsStagesMcp) { $missingStaged += 'stage/maked/mcp.exe' }
$releaseStagesMcp = 0
if ($unixStagesMcp -or $windowsStagesMcp) { $releaseStagesMcp = 1 }

if ($releaseBuildsMcp -eq 0 -and $releaseStagesMcp -eq 1) {
  Write-Output ("  {0,-20} the release puts the agent server in the archive but does not build it" -f 'Release claim')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($releaseBuildsMcp -gt 0 -and $missingStaged.Count -gt 0) {
  Write-Output ("  {0,-20} the release does not put the agent server in the archive on every platform; these are missing: {1}" -f 'Release claim', ($missingStaged -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($releaseBuildsMcp -gt 0) {
  if ($releaseClaimYes -gt 0) {
    Write-Output ("  ok      {0,-20} {1}" -f 'Release claim', 'the release carries the agent server')
  } elseif ($releaseClaimNot -gt 0) {
    Write-Output ("  {0,-20} the document says the agent server is not released, and the release workflow builds it" -f 'Release claim')
    Write-Output "*** FAIL ***"
    $failures++
  } else {
    Write-Output ("  {0,-20} the document does not say whether the agent server is in the release" -f 'Release claim')
    Write-Output "*** FAIL ***"
    $failures++
  }
} else {
  if ($releaseClaimNot -gt 0) {
    Write-Output ("  ok      {0,-20} {1}" -f 'Release claim', 'the agent server is not in the release')
  } elseif ($releaseClaimYes -gt 0) {
    Write-Output ("  {0,-20} the document says the agent server is released, and the release workflow does not build it" -f 'Release claim')
    Write-Output "*** FAIL ***"
    $failures++
  } else {
    Write-Output ("  {0,-20} the release does not build the agent server, and the document does not say so" -f 'Release claim')
    Write-Output "*** FAIL ***"
    $failures++
  }
}
# --- the executables the CI compiles -------------------------------------------
#
# The module has three executables and the CI has to compile every one of
# them.  A job that builds the web server and never builds the agent's
# server cannot tell a broken agent's server from a working one -- and this
# file's table of the six jobs says the native job builds both, so the claim
# and the tree have to agree.
#
# The module's side is the tree itself: a directory under cmd/ whose package
# says it is an executable.  The CI's side is what the workflow builds.  The
# two are compared as sets, and both sets are printed when they differ: a
# count says how many are wrong and not which.
$codeExecutables = @()
foreach ($dir in (Get-ChildItem -Path (Join-Path $PWD 'cmd') -Directory)) {
  $pkg = Join-Path $dir.FullName 'moon.pkg'
  if (Test-Path $pkg) {
    $pkgText = [System.IO.File]::ReadAllText($pkg, $enc)
    if ($pkgText -cmatch 'pkgtype\(kind: "executable"\)') {
      $codeExecutables += ('cmd/' + $dir.Name)
    }
  }
}
$codeExecutables = Sort-Set $codeExecutables
$ciText = [System.IO.File]::ReadAllText((Join-Path $PWD '.github/workflows/ci.yml'), $enc)
$ciBuilt = @()
foreach ($m in [regex]::Matches($ciText, 'moon build [^\r\n]*cmd/[a-z]+')) {
  $ciBuilt += ([regex]::Match($m.Value, 'cmd/[a-z]+$')).Value
}
$ciBuilt = Sort-Set $ciBuilt
if ($codeExecutables.Count -eq 0) {
  Write-Output ("  {0,-20} no executable could be derived from the module" -f 'CI executables')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($ciBuilt.Count -eq 0) {
  Write-Output ("  {0,-20} no build could be derived from the workflow" -f 'CI executables')
  Write-Output "*** FAIL ***"
  $failures++
} elseif (Test-SameMembers $codeExecutables $ciBuilt) {
  Write-Output ("  ok      {0,-20} {1}" -f 'CI executables', ($codeExecutables -join ' '))
} else {
  Write-Output ("  {0,-20} the module has [{1}], the CI builds [{2}]" -f 'CI executables', ($codeExecutables -join ' '), ($ciBuilt -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
}

# --- the container image ------------------------------------------------------
#
# The README's `docker run` names the image the release publishes, and the
# publish workflow is what pushes it. The two have to be the same image: a
# reader who runs "docker run ghcr.io/riantr/maked:latest" against a
# registry that holds no such image gets a manifest error and no idea why.
#
# The workflow's tags are the source, and only the PATH of a tag is read.
# The workflow pushes the image under the release's own version and under
# "latest", so every tag it pushes is one a reader can ask for, and the
# tag in the document is not the thing that can be wrong. The path is: it
# has to be lower case, and it has to be the package the release pushed.

function Get-CodeImages {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD '.github/workflows/publish.yml'), $enc)
  $out = @()
  foreach ($line in ($text -split "`r?`n")) {
    if ($line -match 'ghcr\.io/') {
      $value = $line.Trim()
      $value = $value -replace ':.*$', ''
      $out += $value
    }
  }
  Sort-Set $out
}

# The images the README names.
function Get-DocImages {
  $out = @()
  foreach ($m in [regex]::Matches($readme, 'ghcr\.io/[a-z0-9/_.-]+')) { $out += $m.Groups[0].Value }
  Sort-Set $out
}

$codeImages = @(Get-CodeImages)
$docImages = @(Get-DocImages)
if ($codeImages.Count -eq 0) {
  Write-Output ("  {0,-20} no image could be derived from the workflow" -f 'Container image')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($docImages.Count -eq 0) {
  Write-Output ("  {0,-20} the document names no image" -f 'Container image')
  Write-Output "*** FAIL ***"
  $failures++
} elseif (Test-SameMembers $codeImages $docImages) {
  Write-Output ("  ok      {0,-20} {1}" -f 'Container image', $codeImages.Count)
} else {
  Write-Output ("  {0,-20} the workflow says [{1}], the document says [{2}]" -f 'Container image', ($codeImages -join ' '), ($docImages -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
}

# --- the volume the container command names -----------------------------------
#
# The README's `docker run` mounts a volume, and that volume is where the
# reader's records live: the database is written into it, and it is what
# survives the container being replaced. A volume the tree does not have is a
# container that starts with an empty directory -- and a reader who finds out
# on the next restart.
#
# The tree's volumes are the ones docker-compose.yml declares: the mapping
# "name:path" under the service. The document's volume is the "-v name:path"
# of its container command.
#
# The comparison is ONE-WAY: the compose file may mount more than the
# document names, and every volume the document names has to be one the
# compose file mounts.

# The volume mappings the compose file declares, as "name:path".
function Get-CodeVolumes {
  $out = @()
  $file = Join-Path $PWD 'docker-compose.yml'
  if (-not (Test-Path $file)) { return $out }
  $lines = [System.IO.File]::ReadAllLines($file, $enc)
  $inList = $false
  foreach ($line in $lines) {
    if ($line -match '^[\s]*volumes:[\s]*$') { $inList = $true; continue }
    if (-not $inList) { continue }
    if ($line -match '^[\s]*-[\s]*([A-Za-z0-9_.-]+:[A-Za-z0-9_./-]+)[\s]*$') {
      $out += $Matches[1]
      continue
    }
    if ($line -match '^\S') { $inList = $false }
  }
  Sort-Set $out
}

# The volume mappings the document's container command names.
function Get-DocVolumes {
  $out = @()
  foreach ($m in [regex]::Matches($readme, '-v ([A-Za-z0-9_.-]+:[A-Za-z0-9_./-]+)')) {
    $out += $m.Groups[1].Value
  }
  Sort-Set $out
}

$codeVolumes = @(Get-CodeVolumes)
$docVolumes = @(Get-DocVolumes)
if ($codeVolumes.Count -eq 0) {
  Write-Output ("  {0,-20} no volume could be derived from the compose file" -f 'Container volume')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($docVolumes.Count -eq 0) {
  Write-Output ("  {0,-20} the document names no volume" -f 'Container volume')
  Write-Output "*** FAIL ***"
  $failures++
} else {
  $missingVol = @()
  foreach ($vol in $docVolumes) {
    if ($codeVolumes -cnotcontains $vol) { $missingVol += $vol }
  }
  if ($missingVol.Count -gt 0) {
    Write-Output ("  {0,-20} these volumes the document names the tree does not mount: {1}" -f 'Container volume', ($missingVol -join ' '))
    Write-Output "*** FAIL ***"
    $failures++
  } else {
    Write-Output ("  ok      {0,-20} {1}" -f 'Container volume', $docVolumes.Count)
  }
}

# --- the license the document names -------------------------------------------
#
# The README says which license the project is under, and the manifest says
# the same thing in the form the registry reads. The two have to be the same
# license: a reader who reads the README and assumes a license that is not
# the one the package carries is wrong about the thing they most need to be
# right about.
#
# The LICENSE file is the text of that license, and it has to name it. A
# LICENSE file that carries somebody else's license is a project that says
# one thing and ships another.
#
# The claim is found by its own shape -- the "## License" heading and the
# "<id> License" that follows it -- so a license named in some other part of
# the document is not read as a claim about this one.

function Get-CodeLicense {
  $moonMod = [System.IO.File]::ReadAllText((Join-Path $PWD 'moon.mod'), $enc)
  [regex]::Match($moonMod, '(?m)^license = "([^"]+)"').Groups[1].Value
}

function Get-DocLicense {
  $lines = $readme -split "`r?`n"
  $inside = $false
  $section = @()
  foreach ($line in $lines) {
    if (-not $inside) {
      if ($line -match '^## License\s*$') { $inside = $true }
      continue
    }
    if ($line -match '^#') { break }
    $section += $line
  }
  if (-not $inside) { return '' }
  $found = [regex]::Match(($section -join "`n"), '[A-Za-z0-9.+-]+ License')
  if (-not $found.Success) { return '' }
  $found.Value -replace ' License$', ''
}

# Whether the LICENSE file names the license, as a WORD. "limitations" is not
# the MIT license, even though it carries the letters.
function Test-LicenseFile($id) {
  $name = $id
  if ($id.Contains('-')) { $name = $id.Substring(0, $id.IndexOf('-')) }
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'LICENSE'), $enc).ToLowerInvariant()
  [regex]::IsMatch($text, '(?<![a-z0-9_])' + [regex]::Escape($name.ToLowerInvariant()) + '(?![a-z0-9_])')
}

$moduleLicense = Get-CodeLicense
$docLicense = Get-DocLicense
if ([string]::IsNullOrEmpty($moduleLicense)) {
  Write-Output ("  {0,-20} the manifest does not declare a license" -f 'License')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ([string]::IsNullOrEmpty($docLicense)) {
  Write-Output ("  {0,-20} the document does not state the license" -f 'License')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($docLicense -cne $moduleLicense) {
  Write-Output ("  {0,-20} the manifest says {1}, the document says {2}" -f 'License', $moduleLicense, $docLicense)
  Write-Output "*** FAIL ***"
  $failures++
} else {
  Write-Output ("  ok      {0,-20} {1}" -f 'License', $moduleLicense)
}

if (-not (Test-Path (Join-Path $PWD 'LICENSE'))) {
  Write-Output ("  {0,-20} LICENSE is not there" -f 'License file')
  Write-Output "*** FAIL ***"
  $failures++
} elseif (Test-LicenseFile $moduleLicense) {
  Write-Output ("  ok      {0,-20} {1}" -f 'License file', $moduleLicense)
} else {
  Write-Output ("  {0,-20} the LICENSE file does not name {1}" -f 'License file', $moduleLicense)
  Write-Output "*** FAIL ***"
  $failures++
}

# --- the license the container image carries -----------------------------------
#
# The project's license is stated in four places: the manifest, the README,
# the LICENSE file, and the label on the container image the release pushes.
# The first three are held together above. The fourth was not held at all,
# and when the project changed to MIT the image kept saying Apache-2.0 --
# so the published image told the registry one thing and the manifest told
# the reader another.
#
# The label is read from the release workflow, because that is the thing
# that decides what the published image says about itself. A label that is
# missing is a FAIL and not a pass: an image with no license label says
# nothing about its license, and "says nothing" is not "says MIT".

function Get-ImageLicenses {
  $out = @()
  $path = Join-Path $PWD '.github/workflows/publish.yml'
  if (Test-Path $path) {
    $text = [System.IO.File]::ReadAllText($path, $enc)
    foreach ($line in ($text -split "`r?`n")) {
      if ($line -match '^\s*org\.opencontainers\.image\.licenses\s*=\s*(\S+)\s*$') {
        $out += $Matches[1]
      }
    }
  }
  Sort-Set $out
}

$imageLicenses = @(Get-ImageLicenses)
$imageLicenseSet = ($imageLicenses -join ' ')
if ($imageLicenses.Count -eq 0) {
  Write-Output ("  {0,-20} the container image carries no license label" -f 'License image')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ([string]::IsNullOrEmpty($moduleLicense)) {
  Write-Output ("  {0,-20} the manifest does not declare a license, so the image cannot agree with it" -f 'License image')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($imageLicenseSet -cne $moduleLicense) {
  Write-Output ("  {0,-20} the manifest says {1}, the image says {2}" -f 'License image', $moduleLicense, $imageLicenseSet)
  Write-Output "*** FAIL ***"
  $failures++
} else {
  Write-Output ("  ok      {0,-20} {1}" -f 'License image', $imageLicenseSet)
}

# --- the dependency index the CI refreshes -------------------------------------
#
# `moon update` refreshes the registry index: it makes the versions the
# registry has NOW visible to the toolchain.  A job that resolves against a
# stale index is a job that builds against a version of the registry that no
# longer exists, and it does so quietly -- the build succeeds and the number in
# the manifest is not the number anybody can fetch.
#
# Every job that installs the MoonBit toolchain refreshes the index.  The
# container job is not in this rule: it has no toolchain, so there is nothing
# for it to refresh, and a rule that asked it to would be asking for a
# ceremony.
#
# The missing facts are printed as a SET -- the jobs, named one by one -- and
# an empty set is a FAIL.  "A job" is not a thing a reader can go and look at.

# The CI jobs that install the toolchain and do NOT refresh the index.
function Get-CiStaleJobs {
  $out = @()
  $path = Join-Path $PWD '.github/workflows/ci.yml'
  if (-not (Test-Path $path)) { return $out }
  $text = [System.IO.File]::ReadAllText($path, $enc)
  $inJobs = $false
  $job = ''
  $toolchain = $false
  $refreshed = $false
  foreach ($line in ($text -split "`r?`n")) {
    if ($line -cmatch '^jobs:') { $inJobs = $true; continue }
    if ($inJobs -and $line -cmatch '^  ([A-Za-z0-9_-]+):') {
      if ($job -ne '' -and $toolchain -and -not $refreshed) { $out += $job }
      $job = $Matches[1]
      $toolchain = $false
      $refreshed = $false
      continue
    }
    if ($job -eq '') { continue }
    if ($line -cmatch 'cli\.moonbitlang\.com/install') { $toolchain = $true }
    if ($line -cmatch '^[\s]*moon update[\s]*$') { $refreshed = $true }
  }
  if ($job -ne '' -and $toolchain -and -not $refreshed) { $out += $job }
  Sort-Set $out
}

$ciStaleJobs = @(Get-CiStaleJobs)
if ($ciStaleJobs.Count -gt 0) {
  Write-Output ("  {0,-20} these CI jobs install the toolchain but do not refresh the dependency index: {1}" -f 'Dependency refresh', ($ciStaleJobs -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
} else {
  Write-Output ("  ok      {0,-20} {1}" -f 'Dependency refresh', 'every job with the toolchain refreshes the index')
}

# --- the release's dependency check ---------------------------------------------
#
# A release is the one thing that puts a build in front of users, and a build
# that ships a dependency the registry has already moved past is a build
# nobody chose.  The ordinary CI keeps the dependency check as a WARNING -- a
# push should not go red because somebody published a new version of a
# dependency an hour ago -- and the release makes it a FAILURE.
#
# Nothing held that apart.  The check existed, it reported what it found, and
# it always exited 0 -- so a release could ship a dependency the registry had
# already moved past, and the run said nothing about it.
#
# The rule is two things:
#
#   - the release workflow runs the check in its STRICT mode;
#   - the strict mode really fails: a dependency that has moved ends the run.
#
# The second one is the half that matters.  A `--strict` flag the script
# ignores is a flag that says nothing, and the release would go on shipping
# exactly what the warning found.
#
# The missing facts are printed as a SET, not as a count.

# Does the release workflow run the check in its strict mode?
function Test-ReleaseDepStrict {
  $path = Join-Path $PWD '.github/workflows/publish.yml'
  if (-not (Test-Path $path)) { return $false }
  $text = [System.IO.File]::ReadAllText($path, $enc)
  foreach ($line in ($text -split "`r?`n")) {
    if ($line -cmatch 'dep-check\.sh.*--strict') { return $true }
  }
  return $false
}

# Does the strict mode fail the run?  The block is read with its own if/fi
# depth, because the exit that matters is the one under the strict guard and
# not some other exit in the file.
#
# The guard is found by its SHAPE and not by its spelling: the line is read
# with its whitespace taken out, and the guard is the line that reads
# if["$STRICT"-eq1];then.  A rule that matched on a regular expression with a
# whitespace class in it would be a rule whose two twins could disagree -- one
# of them reads "tab" and the other reads the letter "t" -- and a pair of twins
# that can disagree is not a pair of twins.
function Test-DepStrictFails {
  $path = Join-Path $PWD 'tools/dep-check.sh'
  if (-not (Test-Path $path)) { return $false }
  $text = [System.IO.File]::ReadAllText($path, $enc)
  $inside = $false
  $depth = 0
  $found = $false
  foreach ($line in ($text -split "`r?`n")) {
    $compact = ($line -replace '\s', '')
    if ($compact.Contains('if["$STRICT"-eq1];then')) { $inside = $true; $depth = 1; continue }
    if (-not $inside) { continue }
    if ($line -cmatch '^[\s]*fi[\s]*$') {
      $depth = $depth - 1
      if ($depth -eq 0) { $inside = $false }
      continue
    }
    if ($line -cmatch '^[\s]*if[\s]') { $depth = $depth + 1 }
    if ($line -cmatch 'exit 1') { $found = $true }
  }
  return $found
}

$releaseDepMissing = @()
if (-not (Test-ReleaseDepStrict)) {
  $releaseDepMissing += 'the-release-does-not-run-the-check-in-its-strict-mode'
}
if (-not (Test-DepStrictFails)) {
  $releaseDepMissing += 'the-strict-mode-does-not-fail-the-run'
}
$releaseDepSet = ($releaseDepMissing -join ' ')
if ($releaseDepMissing.Count -gt 0) {
  Write-Output ("  {0,-20} a release must ship the dependencies it names; these are missing: {1}" -f 'Release dependencies', $releaseDepSet)
  Write-Output "*** FAIL ***"
  $failures++
} else {
  Write-Output ("  ok      {0,-20} {1}" -f 'Release dependencies', 'the release fails when a dependency has moved')
}

# --- the logo the README shows ------------------------------------------------
#
# The README opens with the logo, and the registry serves that file out of the
# release's own tree -- so a logo that is not TRACKED is a logo that is not
# shipped, and the docs page shows a broken image.  That was the state of the
# artwork: it sat in the tree and was not in git, and the registry answered 404
# for it.
#
# The house shape is TWO files.  `tesseract@0.1.15` publishes `tesseract.png`
# (438 px, the README logo) and `tesseract_Logo.png` (1024 px, the same mark at
# full resolution), and so does MAKED: `maked.png` and `maked_Logo.png`.  The
# README names the small one; the twin is what somebody links to when they
# want the mark at full size.
#
# So the rule is five things, and each one has a way of going wrong:
#
#   - the README names a logo, and the file is in the tree;
#   - that file is TRACKED by git, because that is what the release ships;
#   - it is a PNG no wider than 512 px, because a full-resolution raster in the
#     README renders as a page-sized block of pixels -- which is what the docs
#     page showed;
#   - the full-resolution twin exists, and is tracked too;
#   - the twin is WIDER than the logo, so the pair really is a pair.
#
# The width is read out of the PNG's own header, because a PNG says its size in
# its first twenty-four bytes.  A file that is not a PNG has no width to read,
# and a logo whose size cannot be read is not a logo this rule can pass.

# The logo the README names: the first image reference in the document.
function Get-DocLogo($text) {
  $m = [regex]::Match($text, '!\[[^\]]*\]\(([^)]+)\)')
  if ($m.Success) { return $m.Groups[1].Value }
  return ''
}

# The width of a PNG in pixels, or nothing at all when the file is not a PNG.
function Get-PngWidth($path) {
  if ([string]::IsNullOrEmpty($path)) { return '' }
  if (-not (Test-Path $path)) { return '' }
  try {
    $bytes = [System.IO.File]::ReadAllBytes($path)
  } catch {
    return ''
  }
  if ($bytes.Length -lt 24) { return '' }
  $magic = ''
  for ($i = 0; $i -lt 8; $i++) { $magic += $bytes[$i].ToString('x2') }
  if ($magic -ne '89504e470d0a1a0a') { return '' }
  return (([int]$bytes[16] * 16777216) + ([int]$bytes[17] * 65536) + ([int]$bytes[18] * 256) + [int]$bytes[19])
}

# The full-resolution twin of a logo: the same stem with `_Logo.png` beside it.
function Get-LogoTwin($path) {
  $dir = [System.IO.Path]::GetDirectoryName($path)
  $stem = [System.IO.Path]::GetFileNameWithoutExtension($path)
  if ([string]::IsNullOrEmpty($dir)) { return "${stem}_Logo.png" }
  return $dir + '/' + "${stem}_Logo.png"
}

# Is the file in git's index?  The release ships what is tracked, so this is
# the difference between a logo the reader sees and a 404.
function Test-LogoTracked($path) {
  if ([string]::IsNullOrEmpty($path)) { return $false }
  & git ls-files --error-unmatch -- $path 2>$null | Out-Null
  return ($LASTEXITCODE -eq 0)
}

$logo = Get-DocLogo $readme
$logoWidth = Get-PngWidth $logo
$twin = ''
if (-not [string]::IsNullOrEmpty($logo)) { $twin = Get-LogoTwin $logo }
$twinWidth = Get-PngWidth $twin

if ([string]::IsNullOrEmpty($logo)) {
  Write-Output ("  {0,-20} the README names no logo" -f 'Logo files')
  Write-Output "*** FAIL ***"
  $failures++
} elseif (-not (Test-Path $logo)) {
  Write-Output ("  {0,-20} the logo the README names is not in the tree: {1}" -f 'Logo files', $logo)
  Write-Output "*** FAIL ***"
  $failures++
} elseif (-not (Test-LogoTracked $logo)) {
  Write-Output ("  {0,-20} the logo the README names is not tracked, so the release does not ship it: {1}" -f 'Logo files', $logo)
  Write-Output "*** FAIL ***"
  $failures++
} elseif ([string]::IsNullOrEmpty($logoWidth)) {
  Write-Output ("  {0,-20} the logo the README names is not a PNG, so its width cannot be read: {1}" -f 'Logo files', $logo)
  Write-Output "*** FAIL ***"
  $failures++
} elseif ([int]$logoWidth -gt 512) {
  Write-Output ("  {0,-20} the README logo is {1} px wide; a README-sized logo is at most 512 px, and the mark at full size belongs in {2}" -f 'Logo files', $logoWidth, $twin)
  Write-Output "*** FAIL ***"
  $failures++
} elseif (-not (Test-Path $twin)) {
  Write-Output ("  {0,-20} the logo has no full-resolution twin: {1}" -f 'Logo files', $twin)
  Write-Output "*** FAIL ***"
  $failures++
} elseif (-not (Test-LogoTracked $twin)) {
  Write-Output ("  {0,-20} the logo twin is not tracked, so the release does not ship it: {1}" -f 'Logo files', $twin)
  Write-Output "*** FAIL ***"
  $failures++
} elseif ([string]::IsNullOrEmpty($twinWidth)) {
  Write-Output ("  {0,-20} the logo twin is not a PNG, so its width cannot be read: {1}" -f 'Logo files', $twin)
  Write-Output "*** FAIL ***"
  $failures++
} elseif ([int]$twinWidth -le [int]$logoWidth) {
  Write-Output ("  {0,-20} the logo twin is {1} px wide, which is not wider than the logo itself ({2} px)" -f 'Logo files', $twinWidth, $logoWidth)
  Write-Output "*** FAIL ***"
  $failures++
} else {
  Write-Output ("  ok      {0,-20} {1} ({2} px), {3} ({4} px)" -f 'Logo files', $logo, $logoWidth, $twin, $twinWidth)
}

# --- the shape of the document ------------------------------------------------
#
# The README follows the shape the sibling modules publish: the logo and the
# badges, then Features, What you get, Install, the domain sections, Running
# it, and -- at the end -- Quick Start, Example, Gates and drift detectors,
# Used By and Attribution.  `riantr/tesseract` is the reference, and MAKED's
# own sections (The five domains, the API reference, the project structure,
# the tips and the pitfalls) sit inside that shape rather than beside it.
#
# The check is ONE-WAY: the document has to HAVE these sections, and it is
# free to have others.  A shape that only the person who wrote it remembers is
# a shape the next change undoes, and the reader is the one who notices.
#
# The missing sections are printed as a SET, not as a count: a count says how
# many are gone and not which, and "two sections are missing" is a worse
# message than the two names.

function Get-DocSections($text) {
  $out = @()
  foreach ($line in ($text -split "`n")) {
    if ($line -match '^## (.+?)[ \t\r]*$') { $out += $Matches[1] }
  }
  return $out
}

$requiredSections = @(
  'Features', 'What you get', 'Install', 'Running it', 'Quick Start',
  'Example', 'Gates and drift detectors', 'Used By', 'Attribution',
  'Project Structure', 'License'
)

$docSections = @(Get-DocSections $readme)
$missingSections = @()
foreach ($section in $requiredSections) {
  if ($docSections -cnotcontains $section) { $missingSections += $section }
}

if ($missingSections.Count -gt 0) {
  Write-Output ("  {0,-20} the document is missing these sections: {1}" -f 'README sections', (($missingSections -join ' ')))
  Write-Output "*** FAIL ***"
  $failures++
} else {
  Write-Output ("  ok      {0,-20} {1}" -f 'README sections', ($docSections -join ' '))
}

# --- the ports the document names ----------------------------------------------
#
# The README tells the reader which port to open, and it says so in seven
# places: the URL after `docker compose up`, the URL after the server is
# started, the URL in two curl commands, and the mapping in the `docker run`
# command. Those are the ports the reader types, and they have to be the
# port the server actually listens on.
#
# The agent's server is a different server, and its port is the one the
# README itself sets: MAKED_MCP_PORT=8735. So a port the README writes is
# allowed when it is the server's default port or the port the README sets
# for the agent's server -- and for nothing else.
#
# The server's default port comes from the code, the same place the
# environment-variable table gets it from.

function Get-CodeDefaultPort {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'cmd/server/main.mbt'), $enc)
  $m = [regex]::Match($text, 'env_or\("MAKED_PORT", "([0-9]+)"\)')
  if ($m.Success) { $m.Groups[1].Value } else { '' }
}

# The ports the README sets for the agent's server.
function Get-DocMcpPorts {
  $out = @()
  foreach ($m in [regex]::Matches($readme, 'MAKED_MCP_PORT=([0-9]+)')) { $out += $m.Groups[1].Value }
  $out
}

# Every port the README writes: the ones in its URLs and the two sides of
# the mapping in its docker command.
function Get-DocPorts {
  $out = @()
  foreach ($m in [regex]::Matches($readme, '127\.0\.0\.1:([0-9]+)')) { $out += $m.Groups[1].Value }
  foreach ($m in [regex]::Matches($readme, '\-p ([0-9]+):([0-9]+)')) {
    $out += $m.Groups[1].Value
    $out += $m.Groups[2].Value
  }
  $out
}

$defaultPort = Get-CodeDefaultPort
$allowedPorts = @($defaultPort) + @(Get-DocMcpPorts)
$wrongPort = @()
foreach ($port in (Get-DocPorts)) {
  if ($allowedPorts -cnotcontains $port) { $wrongPort += $port }
}
if ([string]::IsNullOrEmpty($defaultPort)) {
  Write-Output ("  {0,-20} the server does not name a default port" -f 'Port')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($wrongPort.Count -gt 0) {
  Write-Output ("  {0,-20} these are not the ports the project uses: {1}" -f 'Port', ($wrongPort -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
} else {
  Write-Output ("  ok      {0,-20} {1}" -f 'Port', $defaultPort)
}
# --- the path the agent's server speaks on -------------------------------------
#
# The agent's server is a second server: it speaks the Model Context Protocol
# over HTTP, and it does so on a path of its own. The README's curl for it
# names that path, and a path the server does not serve is a request that
# comes back as nothing.
#
# The path is the code's -- cmd/mcp hands it to the server -- and the port is
# the README's: the one it gives the agent's server. So the paths the README
# writes on that port are the agent server's paths, and they have to be the
# ones the code serves.
#
# The two sets are compared by MEMBERSHIP: the order they are written in says
# nothing about it, and a message that differs between the twins is a message
# nobody can trust.

function Get-CodeAgentPaths {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'cmd/mcp/main.mbt'), $enc)
  $out = @()
  foreach ($m in [regex]::Matches($text, 'run_http\([^)]*path="([^"]+)"')) {
    $out += $m.Groups[1].Value
  }
  Sort-Set $out
}

function Get-DocAgentPaths {
  $out = @()
  foreach ($port in @(Get-DocMcpPorts | Sort-Object -Unique)) {
    $pattern = 'http://127\.0\.0\.1:' + $port + '(/[A-Za-z0-9_./-]*)'
    foreach ($m in [regex]::Matches($readme, $pattern)) {
      $out += $m.Groups[1].Value
    }
  }
  Sort-Set $out
}

$codeAgentPaths = @(Get-CodeAgentPaths)
$docAgentPaths = @(Get-DocAgentPaths)
$codeAgentText = ($codeAgentPaths -join ' ')
$docAgentText = ($docAgentPaths -join ' ')
if ($codeAgentPaths.Count -eq 0) {
  Write-Output ("  {0,-20} no path could be derived from the server" -f 'Agent path')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($docAgentPaths.Count -eq 0) {
  Write-Output ("  {0,-20} the document names no path for the agent server" -f 'Agent path')
  Write-Output "*** FAIL ***"
  $failures++
} elseif (Test-SameMembers $codeAgentPaths $docAgentPaths) {
  Write-Output ("  ok      {0,-20} {1}" -f 'Agent path', $codeAgentText)
} else {
  Write-Output ("  {0,-20} the tree says [{1}], the document says [{2}]" -f 'Agent path', $codeAgentText, $docAgentText)
  Write-Output "*** FAIL ***"
  $failures++
}

# --- the file formats and the corpus kinds -----------------------------------
#
# The README has a table of the files a reader can change, and every row names
# the format that file is written in. Those formats are the code's: a file
# written in another one is refused at start-up, so a reader who copied the
# wrong format out of the document finds out at the worst possible moment --
# when the server refuses to start and says the format is not one it knows.
#
# The corpus's sentence says which kinds a source can have, and the code
# decides that too: a kind the code does not know is a corpus the server
# refuses to read.
#
# Both are compared by MEMBERSHIP: the order the two sets are written in says
# nothing, and a message that differs between the twins is a message nobody
# can trust.

# The formats the code defines. Each is a constant in the backend, and the
# constant is what a file's "format" field is compared against.
function Get-CodeFormats {
  $out = @()
  foreach ($file in @(Get-ChildItem (Join-Path $PWD 'backend') -Filter '*.mbt' -File)) {
    $text = [System.IO.File]::ReadAllText($file.FullName, $enc)
    foreach ($m in [regex]::Matches($text, 'pub const [A-Z_]+_FORMAT : String = "([^"]+)"')) {
      $out += $m.Groups[1].Value
    }
  }
  Sort-Set $out
}

# The formats the document names, in the tables of the files a reader can
# change. The rows are the TABLE ROWS that name a format, so a format
# mentioned in an example elsewhere in the document -- a fenced block, not a
# row -- is not read as a claim about the tables.
#
# The rows are not found by the environment variable they name. The analyser's
# policy is named by the request that asks for it and not by a variable, and it
# has a table of its own: a filter that looked for the four variables would
# read the tree as having four formats and the document as having four, and
# the fifth -- the one the tree added -- would be in neither set, which is a
# gate that cannot see the thing it was written for.
function Get-DocFormats {
  $out = @()
  foreach ($line in ($readme -split "`r?`n")) {
    if ($line -notmatch '^\|.*maked\.[a-z]+\.v[0-9]+') { continue }
    foreach ($m in [regex]::Matches($line, 'maked\.[a-z]+\.v[0-9]+')) {
      $out += $m.Value
    }
  }
  Sort-Set $out
}

# The formats the code declares, paired with the variable that names the file
# they are for, as "variable format".
#
# Each backend file owns ONE format constant and reads ONE environment
# variable, so the pair is read from the file that holds both: the model file
# declares the format a model is written in and is the file MAKED_MODEL names.
# A file that owns more than one of either is not paired -- the gate would
# rather say it cannot tell than guess.
function Get-CodeFileFormats {
  $out = @()
  foreach ($file in @(Get-ChildItem (Join-Path $PWD 'backend') -Filter '*.mbt' -File)) {
    $text = [System.IO.File]::ReadAllText($file.FullName, $enc)
    $formats = @()
    foreach ($m in [regex]::Matches($text, 'pub const [A-Z_]+_FORMAT : String = "([^"]+)"')) {
      $formats += $m.Groups[1].Value
    }
    $vars = @()
    foreach ($m in [regex]::Matches($text, 'get_env_var\("(MAKED_[A-Z_]+)"\)')) {
      $vars += $m.Groups[1].Value
    }
    $vars = @($vars | Sort-Object -Unique)
    if ($formats.Count -eq 1 -and $vars.Count -eq 1) {
      $out += ("{0} {1}" -f $vars[0], $formats[0])
    }
  }
  Sort-Set $out
}

# The formats the document names, paired with the variable that names the
# file, as "variable format".
#
# The formats on their own are checked above, and a set of four formats does
# not say which file is written in which. A table that gives the machine the
# corpus's format still holds all four formats, and a reader who follows it
# writes a file the server refuses to read.
#
# The row is read as a pair: the variable names the file, and the format in
# the same row is the one that file has to be written in.
function Get-DocFileFormats {
  $out = @()
  foreach ($line in ($readme -split "`r?`n")) {
    if ($line -notmatch '^\|.*MAKED_(MODEL|RESEARCH|SOCIETY|CORPUS)') { continue }
    $cells = $line -split '\|'
    $variable = ''
    $format = ''
    foreach ($cell in $cells) {
      if ($cell -match 'MAKED_(MODEL|RESEARCH|SOCIETY|CORPUS)') { $variable = $Matches[0] }
      if ($cell -match 'maked\.[a-z]+\.v[0-9]+') { $format = $Matches[0] }
    }
    if ($variable -ne '' -and $format -ne '') { $out += ("{0} {1}" -f $variable, $format) }
  }
  Sort-Set $out
}
# The kinds the code accepts for a corpus, as they are written in a file. The
# function that renders a kind is the one place the code says what the words
# are.
function Get-CodeCorpusKinds {
  $out = @()
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/corpus.mbt'), $enc)
  $inside = $false
  foreach ($line in ($text -split "`r?`n")) {
    if ($line -match '^pub fn corpus_kind_text') { $inside = $true; continue }
    if ($inside -and $line -match '^\}') { $inside = $false }
    if ($inside -and $line -match '=>') {
      $m = [regex]::Match($line, '"([^"]+)"')
      if ($m.Success) { $out += $m.Groups[1].Value }
    }
  }
  Sort-Set $out
}

# The kinds the document names, in the sentence that says what a kind can be.
function Get-DocCorpusKinds {
  $out = @()
  foreach ($m in [regex]::Matches($readme, '`kind` is ([^.]*)')) {
    foreach ($k in [regex]::Matches($m.Groups[1].Value, '`([^`]+)`')) {
      $out += $k.Groups[1].Value
    }
  }
  Sort-Set $out
}

# The extensions the local corpus reader accepts.  The function that decides
# it is the one place the code says what a local corpus may hold, so the set
# is read from that function and not from the file around it.
function Get-CodeCorpusExtensions {
  $out = @()
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/corpus_sources.mbt'), $enc)
  $inside = $false
  foreach ($line in ($text -split "`r?`n")) {
    if ($line -match '^fn is_readable_extension') { $inside = $true; continue }
    if ($inside -and $line -match '^\}') { $inside = $false }
    if ($inside) {
      foreach ($m in [regex]::Matches($line, '"(\.[a-zA-Z0-9]+)"')) {
        $out += $m.Groups[1].Value
      }
    }
  }
  Sort-Set $out
}

# The sets of file types the document attaches to the corpus.  A claim is a
# list item or a paragraph, and every claim that mentions the corpus and names
# file types has to name the tree's whole set: a claim that names three of
# the five types is a claim that tells a reader something the tree does not.
function Get-CorpusExtensionSet($text) {
  if ([string]::IsNullOrEmpty($text)) { return $null }
  if ($text -notmatch '(?i)corpus') { return $null }
  $exts = @()
  $seen = @{}
  foreach ($m in [regex]::Matches($text, '`(\.[a-zA-Z0-9]+)`')) {
    $e = $m.Groups[1].Value
    if (-not $seen.ContainsKey($e)) {
      $seen[$e] = $true
      $exts += $e
    }
  }
  if ($exts.Count -eq 0) { return $null }
  ($exts -join ' ')
}

function Get-DocCorpusExtensionSets {
  $out = @()
  $block = @()
  foreach ($line in ($readme -split "`r?`n")) {
    if ($line.Trim() -eq '') {
      $set = Get-CorpusExtensionSet ($block -join "`n")
      $block = @()
      if ($set) { $out += $set }
      continue
    }
    if ($line -match '^[[:space:]]*- ' -or $line -match '^#') {
      $set = Get-CorpusExtensionSet ($block -join "`n")
      $block = @()
      if ($set) { $out += $set }
    }
    $block += $line
  }
  $set = Get-CorpusExtensionSet ($block -join "`n")
  if ($set) { $out += $set }
  $out
}

$codeFormats = @(Get-CodeFormats)
$docFormats = @(Get-DocFormats)
if ($codeFormats.Count -eq 0) {
  Write-Output ("  {0,-20} no file format could be derived from the code" -f 'File formats')
  Write-Output "*** FAIL ***"
  $failures++
} elseif (Test-SameMembers $codeFormats $docFormats) {
  Write-Output ("  ok      {0,-20} {1}" -f 'File formats', $codeFormats.Count)
} else {
  Write-Output ("  {0,-20} the tree says [{1}], the table says [{2}]" -f 'File formats', ($codeFormats -join ' '), ($docFormats -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
}

$codeFileFormats = @(Get-CodeFileFormats)
$docFileFormats = @(Get-DocFileFormats)
if ($codeFileFormats.Count -eq 0) {
  Write-Output ("  {0,-20} no file and format could be derived from the code" -f 'File pairings')
  Write-Output "*** FAIL ***"
  $failures++
} elseif (Test-SameMembers $codeFileFormats $docFileFormats) {
  Write-Output ("  ok      {0,-20} {1}" -f 'File pairings', $codeFileFormats.Count)
} else {
  Write-Output ("  {0,-20} the tree says [{1}], the table says [{2}]" -f 'File pairings', ($codeFileFormats -join ' '), ($docFileFormats -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
}

# The names the discovery document gives the files, each with the variable
# that names it, as "name variable".
#
# The document is what the server ANSWERS with, so the name it gives a file is
# the name the server gives it.  A document that calls the society vocabulary
# something else calls it something the server does not.
function Get-CodeFileNames {
  $out = @()
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/agent.mbt'), $enc)
  $flat = $text -replace "`r?`n", ' '
  foreach ($m in [regex]::Matches($flat, '"what": "([^"]+)", *"variable": "(MAKED_[A-Z_]+)"')) {
    $out += (($m.Groups[1].Value).ToLower() + ' ' + $m.Groups[2].Value)
  }
  Sort-Set $out
}

# The same names, as README.md's table gives them.
#
# The row is read as a pair: the first column names the file, and the
# variable in the third column is the one that points at it.  The table has a
# format column between them, and the format is checked on its own above.
function Get-DocFileNames {
  $out = @()
  foreach ($m in [regex]::Matches($readme, '(?m)^\| ([^|]+) \| [^|]+ \| `(MAKED_[A-Z_]+)` \|')) {
    $out += (($m.Groups[1].Value.Trim()).ToLower() + ' ' + $m.Groups[2].Value)
  }
  Sort-Set $out
}

$codeFileNames = @(Get-CodeFileNames)
$docFileNames = @(Get-DocFileNames)
if ($codeFileNames.Count -eq 0) {
  Write-Output ("  {0,-20} no file name could be derived from the discovery document" -f 'File names')
  Write-Output "*** FAIL ***"
  $failures++
} elseif (Test-SameMembers $codeFileNames $docFileNames) {
  Write-Output ("  ok      {0,-20} {1}" -f 'File names', $codeFileNames.Count)
} else {
  Write-Output ("  {0,-20} the tree says [{1}], the table says [{2}]" -f 'File names', ($codeFileNames -join ' '), ($docFileNames -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
}

# --- the extensions that are read as YAML --------------------------------------
#
# A data file is read as YAML when its name ends in one of two extensions, and
# as JSON otherwise. One function decides it -- is_yaml_path -- and both the
# reader and the writer ask that function, so the tree has one rule. The README
# states the rule in one sentence: a `.yaml` or `.yml` file is read as YAML, and
# every other file is read as JSON.
#
# Nothing compared them. The measurement: the tree was made to stop accepting
# the .yml extension, and the README was made to stop naming it, and all four
# gate suites went on saying that every claim in the documents matches the
# tree. A reader who was told a .yml file is read as JSON would write one, and
# the server would read it as YAML -- or, the other way round, would read it as
# JSON and refuse it, with a message about syntax.
#
# The document's extensions are read from the clause that states the rule and
# not from the whole document: the document names other extensions elsewhere
# -- the corpus takes .txt and .pdf -- and those are other claims.
#
# The two sets are compared in lower case: the tree matches a name without
# regard to its case, so a document that writes `.YAML` is saying the same
# thing as one that writes `.yaml`, and the comparison must not fail a
# document for the case of a letter.

# The extensions the tree reads as YAML.
function Get-CodeYamlExtensions {
  $out = @()
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/datafile.mbt'), $enc)
  $inside = $false
  foreach ($line in ($text -split "`r?`n")) {
    if ($line -match '^pub fn is_yaml_path\(') { $inside = $true; continue }
    if ($inside -and $line -match '^\}') { $inside = $false }
    if ($inside) {
      foreach ($m in [regex]::Matches($line, '"(?<e>\.[a-zA-Z0-9]+)"')) {
        $out += $m.Groups['e'].Value
      }
    }
  }
  Sort-Set @($out | ForEach-Object { $_.ToLowerInvariant() })
}

# The extensions the document says are read as YAML: the ones named in the
# clause that states the rule. The clause is the paragraph that holds it, up
# to the words "read as YAML" -- the sentence is wrapped, and the extensions
# are named before the phrase that says what happens to them.
function Get-DocYamlExtensions {
  $out = @()
  $block = @()
  $head = ''
  foreach ($line in ($readme -split "`r?`n")) {
    if ($line.Trim() -eq '') { $block = @(); continue }
    $block += $line
    if ($head -eq '' -and $line.Contains('read as YAML')) {
      $text = ($block -join ' ')
      $at = $text.IndexOf('read as YAML')
      if ($at -ge 0) { $head = $text.Substring(0, $at) }
      break
    }
  }
  foreach ($m in [regex]::Matches($head, '`(?<e>\.[a-zA-Z0-9]+)`')) {
    $out += $m.Groups['e'].Value
  }
  Sort-Set @($out | ForEach-Object { $_.ToLowerInvariant() })
}

$codeYamlExtensions = @(Get-CodeYamlExtensions)
$docYamlExtensions = @(Get-DocYamlExtensions)
if ($codeYamlExtensions.Count -eq 0) {
  Write-Output ("  {0,-20} no extension could be derived from the tree" -f 'YAML extensions')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($docYamlExtensions.Count -eq 0) {
  Write-Output ("  {0,-20} the document does not state the rule" -f 'YAML extensions')
  Write-Output "*** FAIL ***"
  $failures++
} elseif (Test-SameMembers $codeYamlExtensions $docYamlExtensions) {
  Write-Output ("  ok      {0,-20} {1}" -f 'YAML extensions', ($codeYamlExtensions -join ' '))
} else {
  Write-Output ("  {0,-20} the tree says [{1}], the document says [{2}]" -f 'YAML extensions', ($codeYamlExtensions -join ' '), ($docYamlExtensions -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
}

$codeCorpusKinds = @(Get-CodeCorpusKinds)
$docCorpusKinds = @(Get-DocCorpusKinds)
if ($codeCorpusKinds.Count -eq 0) {
  Write-Output ("  {0,-20} no corpus kind could be derived from the code" -f 'Corpus kinds')
  Write-Output "*** FAIL ***"
  $failures++
} elseif (Test-SameMembers $codeCorpusKinds $docCorpusKinds) {
  Write-Output ("  ok      {0,-20} {1}" -f 'Corpus kinds', $codeCorpusKinds.Count)
} else {
  Write-Output ("  {0,-20} the tree says [{1}], the document says [{2}]" -f 'Corpus kinds', ($codeCorpusKinds -join ' '), ($docCorpusKinds -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
}

# --- the file types a local corpus may hold -----------------------------------
#
# A local corpus is a folder of the reader's own files, and the reader reads
# the ones whose extension it knows.  The document says which files those are,
# and the code says the same thing in the function that decides it.  A reader
# who puts a Zotero export in the folder and is not told it is read has no way
# of knowing; a reader who is told a type is read and it is not has a folder
# that comes back empty.
#
# Nothing watched it.  The measurement: the document named fewer types than
# the reader takes, and the reader was given a type the document did not name,
# and all four gate suites went on saying that every claim in the documents
# matches the tree.
#
# The claim is read by its own shape.  The document's claim is every list
# item and every paragraph that mentions the corpus and names file types, and
# it quotes the extensions the way the tree writes them.  The tree's claim is
# the function that decides which files the reader reads.
#
# The comparison is the same one the corpus kinds are held to: the two sets
# are the same set.

$codeCorpusExtensions = @(Get-CodeCorpusExtensions)
$docCorpusSets = @(Get-DocCorpusExtensionSets)
$corpusFilesBad = $false
if ($codeCorpusExtensions.Count -eq 0) {
  Write-Output ("  {0,-20} no file type could be derived from the local reader" -f 'Corpus files')
  Write-Output "*** FAIL ***"
  $failures++
  $corpusFilesBad = $true
} elseif ($docCorpusSets.Count -eq 0) {
  Write-Output ("  {0,-20} the document names no file type for a local corpus" -f 'Corpus files')
  Write-Output "*** FAIL ***"
  $failures++
  $corpusFilesBad = $true
} else {
  foreach ($claim in $docCorpusSets) {
    $list = @($claim -split ' ')
    if (-not (Test-SameMembers $codeCorpusExtensions $list)) {
      Write-Output ("  {0,-20} the tree says [{1}], the document says [{2}]" -f 'Corpus files', ($codeCorpusExtensions -join ' '), $claim)
      Write-Output "*** FAIL ***"
      $failures++
      $corpusFilesBad = $true
      break
    }
  }
}
if (-not $corpusFilesBad) {
  Write-Output ("  ok      {0,-20} {1}" -f 'Corpus files', $codeCorpusExtensions.Count)
}

# --- the keys a corpus file has ------------------------------------------------
#
# The README shows a corpus file of the reader's own, and the loader reads
# certain keys out of it.  The KINDS the file may name are watched; the KEYS
# the file is written with are not.  A key the loader no longer reads is a
# corpus file the reader wrote from the README that comes back empty, and
# nothing says so.
#
# Nothing watched it.  The measurement: the tree was made to call the corpus
# file's folder key something else -- everywhere the tree writes or reads it,
# so the tree stayed coherent -- and the README's own example was made to call
# it something the loader does not read, and all four gate suites went on
# saying that every claim in the documents matches the tree.
#
# The tree's keys are the ones the loader reads out of a corpus file.  The
# document's keys are the ones its own example is written with, and the
# example is found by the format string it carries, so that the block read is
# the corpus file's block and not some other example's.
#
# The comparison is ONE-WAY: the example is a LOCAL corpus, so it need not name
# the keys the other kinds use -- a document is free to show fewer keys than
# the loader reads.
function Get-CodeCorpusKeys {
  $out = @()
  $lines = [System.IO.File]::ReadAllLines((Join-Path $PWD 'backend/corpus.mbt'), $enc)
  $inside = $false
  foreach ($line in $lines) {
    if ($line -cmatch 'pub fn CorpusConfig::from_json') { $inside = $true; continue }
    if ($inside -and $line -ceq '}') { $inside = $false; continue }
    if (-not $inside) { continue }
    if ($line -cmatch 'json_(string|field|array)\([^,]*,\s*"([a-z_]+)"\)') { $out += $Matches[2]; continue }
    if ($line -cmatch '\.get\("([a-z_]+)"\)') { $out += $Matches[1] }
  }
  Sort-Set $out
}

function Get-DocCorpusKeys {
  $out = @()
  $text = [System.IO.File]::ReadAllText($readmePath, $enc)
  $lines = $text -split "`r?`n"
  $inside = $false
  $hit = $false
  $block = @()
  foreach ($line in $lines) {
    if ($line -cmatch '^```') {
      if ($inside) {
        if ($hit) {
          foreach ($row in $block) {
            if ($row -cmatch '^\s*([a-z_]+):') { $out += $Matches[1] }
          }
        }
        $inside = $false
        $hit = $false
        $block = @()
      } else {
        $inside = $true
        $block = @()
      }
      continue
    }
    if ($inside) {
      $block += $line
      if ($line -cmatch 'maked\.corpus\.v1') { $hit = $true }
    }
  }
  Sort-Set $out
}

$codeCorpusKeys = @(Get-CodeCorpusKeys)
$docCorpusKeys = @(Get-DocCorpusKeys)

if ($codeCorpusKeys.Count -eq 0) {
  Write-Output ("  {0,-20} no corpus key could be derived from the loader" -f 'Corpus keys')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($docCorpusKeys.Count -eq 0) {
  Write-Output ("  {0,-20} the document names no key for a corpus file" -f 'Corpus keys')
  Write-Output "*** FAIL ***"
  $failures++
} else {
  $corpusKeysUnread = @($docCorpusKeys | Where-Object { $codeCorpusKeys -cnotcontains $_ })
  if ($corpusKeysUnread.Count -gt 0) {
    Write-Output ("  {0,-20} the example names keys the loader does not read [{1}]" -f 'Corpus keys', ($corpusKeysUnread -join ' '))
    Write-Output "*** FAIL ***"
    $failures++
  } else {
    Write-Output ("  ok      {0,-20} {1}" -f 'Corpus keys', ($docCorpusKeys -join ' '))
  }
}

# --- the keys a mapping table has ----------------------------------------------
#
# The README shows a mapping table of the reader's own, and the loader reads
# certain keys out of it.  The SLOTS the table drives are watched; the KEYS the
# table is written with are not.  A key the loader no longer reads is a
# mapping table the reader wrote from the README whose rules never fire, and
# nothing says so.
#
# This is the mapping table's claim, and not the corpus file's: the corpus
# file's keys are held by the gate above, and this one is a different file
# with a different loader.
#
# Nothing watched it.  The measurement: the tree was made to call the table's
# note key something else -- everywhere the tree writes or reads it, so the
# tree stayed coherent -- and the README's own table was made to call it
# something the loader does not read, and all four gate suites went on saying
# that every claim in the documents matches the tree.
#
# The tree's keys are the ones the loader reads out of a mapping table.  The
# document's keys are the ones its own example is written with, and the
# example is found by the format string it carries, so that the block read is
# the mapping table's block and not some other example's.
#
# A rule of the table is a LIST ITEM, so its key can sit behind a dash: a key
# is read the same way whether or not it is.
#
# The comparison is TWO-WAY: the example is the whole table, so a key the
# loader reads that the example does not show is a key the reader does not
# know about, and a key the example shows that the loader does not read is a
# key the reader wrote for nothing.
function Get-CodeMappingKeys {
  $out = @()
  $lines = [System.IO.File]::ReadAllLines((Join-Path $PWD 'backend/research_config.mbt'), $enc)
  $inside = $false
  foreach ($line in $lines) {
    if ($line -cmatch 'pub fn ResearchConfig::from_json') { $inside = $true; continue }
    if ($inside -and $line -ceq '}') { $inside = $false; continue }
    if (-not $inside) { continue }
    if ($line -cmatch 'json_(strings|string|field|array)\([^,]*,\s*"([a-z_]+)"\)') { $out += $Matches[2]; continue }
    if ($line -cmatch '\.get\("([a-z_]+)"\)') { $out += $Matches[1] }
  }
  Sort-Set $out
}

function Get-DocMappingKeys {
  $out = @()
  $text = [System.IO.File]::ReadAllText($readmePath, $enc)
  $lines = $text -split "`r?`n"
  $inside = $false
  $hit = $false
  $block = @()
  foreach ($line in $lines) {
    if ($line -cmatch '^```') {
      if ($inside) {
        if ($hit) {
          foreach ($row in $block) {
            if ($row -cmatch '^\s*(-[ \t]+)?([a-z_]+):') { $out += $Matches[2] }
          }
        }
        $inside = $false
        $hit = $false
        $block = @()
      } else {
        $inside = $true
        $block = @()
      }
      continue
    }
    if ($inside) {
      $block += $line
      if ($line -cmatch 'maked\.research\.v1') { $hit = $true }
    }
  }
  Sort-Set $out
}

$codeMappingKeys = @(Get-CodeMappingKeys)
$docMappingKeys = @(Get-DocMappingKeys)

if ($codeMappingKeys.Count -eq 0 -or $docMappingKeys.Count -eq 0) {
  Write-Output ("  {0,-20} the mapping table keys could not be found on both sides" -f 'Mapping keys')
  Write-Output "*** FAIL ***"
  $failures++
} elseif (Test-SameMembers $codeMappingKeys $docMappingKeys) {
  Write-Output ("  ok      {0,-20} {1}" -f 'Mapping keys', ($docMappingKeys -join ' '))
} else {
  Write-Output ("  {0,-20} the tree says [{1}], the document says [{2}]" -f 'Mapping keys', ($codeMappingKeys -join ' '), ($docMappingKeys -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
}

# --- the keys a machine file has -----------------------------------------------
#
# The README shows a machine of the reader's own, and the loader reads certain
# keys out of it.  The SLOTS the machine drives are watched; the KEYS the
# machine is written with are not.  A key the loader no longer reads is a
# machine file the reader wrote from the README whose domain starts nowhere,
# and nothing says so.
#
# This is the machine file's claim, and not the mapping table's or the corpus
# file's: those are held by the gates before it, and this one is a different
# file with a different loader.
#
# Nothing watched it.  The measurement: the tree was made to call the machine
# file's anchor key something else -- everywhere the tree writes or reads it,
# so the tree stayed coherent -- and the README's own machine was made to call
# it something the loader does not read, and all four gate suites went on
# saying that every claim in the documents matches the tree.
#
# The tree's keys are the ones the loader reads out of a machine file, and the
# ones it writes back out again: the two are the same file, and a key the
# reader may write is a key the loader knows.  The document's keys are the
# ones its own example is written with, and the example is found by the format
# string it carries, so that the block read is the machine file's block and
# not some other example's.
#
# The comparison is ONE-WAY: the example is a SMALL machine, so it need not
# name the keys the loader reads for the parts a small machine does not have
# -- the Chinese names, the continuations, the outcome words, the edge names.
function Get-CodeMachineKeys {
  $out = @()
  $lines = [System.IO.File]::ReadAllLines((Join-Path $PWD 'backend/model.mbt'), $enc)
  foreach ($line in $lines) {
    foreach ($m in [regex]::Matches($line, 'json_(strings|string|field|array)\([^,]*,\s*"([a-z_]+)"\)')) { $out += $m.Groups[2].Value }
    foreach ($m in [regex]::Matches($line, 'model_int\([^,]*,\s*"([a-z_]+)"\)')) { $out += $m.Groups[1].Value }
  }
  Sort-Set $out
}

function Get-DocMachineKeys {
  $out = @()
  $text = [System.IO.File]::ReadAllText($readmePath, $enc)
  $lines = $text -split "`r?`n"
  $inside = $false
  $hit = $false
  $block = @()
  foreach ($line in $lines) {
    if ($line -cmatch '^```') {
      if ($inside) {
        if ($hit) {
          foreach ($row in $block) {
            foreach ($m in [regex]::Matches($row, '"([a-z_]+)":')) { $out += $m.Groups[1].Value }
          }
        }
        $inside = $false
        $hit = $false
        $block = @()
      } else {
        $inside = $true
        $block = @()
      }
      continue
    }
    if ($inside) {
      $block += $line
      if ($line -cmatch 'maked\.model\.v1') { $hit = $true }
    }
  }
  Sort-Set $out
}

$codeMachineKeys = @(Get-CodeMachineKeys)
$docMachineKeys = @(Get-DocMachineKeys)

if ($codeMachineKeys.Count -eq 0) {
  Write-Output ("  {0,-20} no machine key could be derived from the loader" -f 'Machine keys')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($docMachineKeys.Count -eq 0) {
  Write-Output ("  {0,-20} the document names no key for a machine file" -f 'Machine keys')
  Write-Output "*** FAIL ***"
  $failures++
} else {
  # The comparison is ONE-WAY, so it is made here: every key the document
  # names has to be one the loader reads, and the loader is free to read more
  # than the document shows.
  $machineKeysUnread = @($docMachineKeys | Where-Object { $codeMachineKeys -cnotcontains $_ })
  if ($machineKeysUnread.Count -gt 0) {
    Write-Output ("  {0,-20} the example names keys the loader does not read [{1}]" -f 'Machine keys', ($machineKeysUnread -join ' '))
    Write-Output "*** FAIL ***"
    $failures++
  } else {
    Write-Output ("  ok      {0,-20} {1}" -f 'Machine keys', ($docMachineKeys -join ' '))
  }
}

# --- the tools the agent's server offers -------------------------------------
#
# The README has a table of the seven tools, and the arguments each one takes.
# Those are the discovery document's: it is what the server answers with, and
# a tool the document does not offer is a tool an agent cannot call.
#
# The arguments are read from the schema each tool uses. The tool says which
# schema it has, and the schema says which arguments it has, so the two are
# followed rather than copied.
#
# A tool that takes no arguments says so with a dash, and a tool that takes
# one says so with its name. The arguments are compared as PAIRS -- a tool
# and an argument -- so a table that drops one argument from one tool is
# caught, and a table that moves an argument to another tool is caught too.

# The tools the discovery document declares. The `name:` field is what makes
# a tool a tool.
function Get-CodeTools {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/agent.mbt'), $enc)
  $out = @()
  foreach ($m in [regex]::Matches($text, 'name: "(maked_[a-z_]+)"')) {
    $out += $m.Groups[1].Value
  }
  Sort-Set $out
}

# The arguments each tool takes, as "tool argument" pairs.
#
# The schema functions come first in the file and the tool specs after, so
# one pass is enough: the schemas are collected as they are met, and the
# tool specs are answered from what was collected.
function Get-CodeToolArgs {
  $out = @()
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/agent.mbt'), $enc)
  $props = @{}
  $tool = ''
  $fn = ''
  $inside = $false
  foreach ($line in ($text -split "`r?`n")) {
    if ($line -match '^fn (agent_[a-z_]*)\(\) -> Json \{') {
      $fn = $Matches[1]
      $inside = $true
      $props[$fn] = @()
      continue
    }
    if ($inside -and $line -match '^\}') { $inside = $false }
    if ($inside -and $line -match '^      "([a-z_]+)": \{$') {
      $props[$fn] += $Matches[1]
      continue
    }
    if ($line -match '^      name: "(maked_[a-z_]+)",') { $tool = $Matches[1]; continue }
    if ($line -match '^      arguments: (agent_[a-z_]*)\(\),') {
      $schema = $Matches[1]
      foreach ($arg in @($props[$schema])) { $out += ("{0} {1}" -f $tool, $arg) }
    }
  }
  Sort-Set $out
}

# The tools the README's table gives them. A tool row starts with the tool
# name in backticks.
function Get-DocTools {
  $out = @()
  foreach ($m in [regex]::Matches($readme, '(?m)^\| `(maked_[a-z_]+)`')) {
    $out += $m.Groups[1].Value
  }
  Sort-Set $out
}

# The arguments the README's table gives each tool, as "tool argument" pairs.
# The arguments sit in the second column, and a tool that takes none says so
# with a dash rather than with an empty cell.
function Get-DocToolArgs {
  $out = @()
  foreach ($m in [regex]::Matches($readme, '(?m)^\| `(maked_[a-z_]+)` \| ([^|]*)\|')) {
    $tool = $m.Groups[1].Value
    foreach ($a in [regex]::Matches($m.Groups[2].Value, '`([^`]+)`')) {
      $out += ("{0} {1}" -f $tool, $a.Groups[1].Value)
    }
  }
  Sort-Set $out
}

$codeTools = @(Get-CodeTools)
$docTools = @(Get-DocTools)
if ($codeTools.Count -eq 0) {
  Write-Output ("  {0,-20} no tool could be derived from the discovery document" -f 'Agent tools')
  Write-Output "*** FAIL ***"
  $failures++
} elseif (Test-SameMembers $codeTools $docTools) {
  Write-Output ("  ok      {0,-20} {1}" -f 'Agent tools', $codeTools.Count)
} else {
  Write-Output ("  {0,-20} the tree says [{1}], the table says [{2}]" -f 'Agent tools', ($codeTools -join ' '), ($docTools -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
}

$codeToolArgs = @(Get-CodeToolArgs)
$docToolArgs = @(Get-DocToolArgs)
if ($codeToolArgs.Count -eq 0) {
  Write-Output ("  {0,-20} no tool argument could be derived from the discovery document" -f 'Agent arguments')
  Write-Output "*** FAIL ***"
  $failures++
} elseif (Test-SameMembers $codeToolArgs $docToolArgs) {
  Write-Output ("  ok      {0,-20} {1}" -f 'Agent arguments', $codeToolArgs.Count)
} else {
  Write-Output ("  {0,-20} the tree says [{1}], the table says [{2}]" -f 'Agent arguments', ($codeToolArgs -join ' '), ($docToolArgs -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
}

# --- the tools the document names as taking a language -------------------------
#
# The README names the tools that accept a language in a sentence, after the
# table that gives every tool its arguments.  Each name in that sentence is a
# claim about the server: it says the tool takes the language and answers in
# it.  A tool that takes no such argument refuses the call instead -- the
# request comes back as an error, and the caller has learned nothing.
#
# The table beside it is held to the tree already, tool by tool.  The sentence
# is a second place that says the same thing, and a place that says it is a
# place that can be wrong on its own.
#
# Nothing watched it.  The measurement: the sentence named a tool that takes
# no language, and the tool the sentence names stopped taking one -- with both
# tables changed to match the tree, so that the sentence was the only place
# left that said what the tool took -- and all four gate suites went on saying
# that every claim in the documents matches the tree.
#
# The comparison is ONE-WAY: the sentence is free to name fewer tools than the
# tree has, and the table is where the whole list is.

# The tools the tree's schemas give a language argument.
function Get-CodeLanguageTools {
  $out = @()
  foreach ($pair in $codeToolArgs) {
    $parts = $pair -split ' '
    if ($parts.Count -ge 2 -and $parts[1] -eq 'lang') { $out += $parts[0] }
  }
  Sort-Set $out
}

# The sentence that names them, flattened so that a sentence the editor
# wrapped is still one sentence to a matcher.  The sentence is found by its
# opening -- the one that says the language is an argument -- and not by its
# closing words, so that a change of wording at the end of it does not take
# the check with it.
$docLanguageSentences = @([regex]::Matches(($readme -replace "`n", ' '),
  'takes the same switch as an argument:[^.]*'))
$docLanguageTools = @()
foreach ($langSentence in $docLanguageSentences) {
  foreach ($langTool in [regex]::Matches($langSentence.Value, 'maked_[a-z_]+')) {
    $docLanguageTools += $langTool.Value
  }
}
$docLanguageTools = @(Sort-Set $docLanguageTools)

$codeLanguageTools = @(Get-CodeLanguageTools)

$languageToolsUnnamed = @()
foreach ($langTool in $docLanguageTools) {
  if ($codeLanguageTools -cnotcontains $langTool) { $languageToolsUnnamed += $langTool }
}

if ($codeLanguageTools.Count -eq 0) {
  Write-Output ("  {0,-20} no tool could be derived that takes a language" -f 'Agent language tools')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($docLanguageSentences.Count -eq 0) {
  Write-Output ("  {0,-20} the document does not name the tools that take a language" -f 'Agent language tools')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($docLanguageSentences.Count -gt 1) {
  Write-Output ("  {0,-20} the document names the tools that take a language more than once" -f 'Agent language tools')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($languageToolsUnnamed.Count -gt 0) {
  Write-Output ("  {0,-20} the document names tools that do not take a language: {1}" -f 'Agent language tools', ($languageToolsUnnamed -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
} else {
  Write-Output ("  ok      {0,-20} {1}" -f 'Agent language tools', $docLanguageTools.Count)
}

# --- the counts the document spells out -------------------------------------
#
# The README says some of its counts in words -- "seven tools", "ten pages",
# "Six jobs" -- and a gate that reads only digits lets those rot. A count
# written as a word is a claim like any other: the tree has a number, the
# document has a word, and the two have to be the same number.
#
# The counts are derived from the tree:
#
#   the domains    the ring's domains, from backend/pages.mbt
#   the tools      the agent's server, from backend/agent.mbt
#   the files      the MAKED_* variables the backend reads
#   the pages      the pages the server seeds
#   the packages   the library packages -- the ones that are not executables
#   the platforms  the release matrix
#   the jobs       the jobs in the CI workflow
#   the suites     the mutation suites
#   the languages  the variants of the Lang enum
#   the example    the example machine that ships, section by section
#
# A word that is not a number -- "of tools", "own positions" -- is not a
# count, and it is passed over: the pattern is here to find the count, not to
# police the prose around it.

# The word and the number it stands for.
$wordNumbers = @{
  'one' = 1; 'two' = 2; 'three' = 3; 'four' = 4; 'five' = 5; 'six' = 6
  'seven' = 7; 'eight' = 8; 'nine' = 9; 'ten' = 10; 'eleven' = 11
  'twelve' = 12; 'thirteen' = 13; 'fourteen' = 14; 'fifteen' = 15
  'sixteen' = 16; 'seventeen' = 17; 'eighteen' = 18; 'nineteen' = 19
  'twenty' = 20
}

# The ring's domains, and the names it gives them.
function Get-RingDomains {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/pages.mbt'), $enc)
  $m = [regex]::Match($text, '(?s)pub fn ring_domains\(\)[^{]*\{.*?\n\}')
  if (-not $m.Success) { return @() }
  $out = @()
  foreach ($d in [regex]::Matches($m.Value, '\("([a-z]+)",')) { $out += $d.Groups[1].Value }
  $out
}

# The tools the agent's server offers.
function Get-ToolCount {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/agent.mbt'), $enc)
  ([regex]::Matches($text, 'name: "maked_[a-z_]+"')).Count
}

# The files the backend reads.
function Get-FileCount {
  $seen = @{}
  $count = 0
  foreach ($f in (Get-ChildItem (Join-Path $PWD 'backend') -Filter '*.mbt' -File)) {
    $text = [System.IO.File]::ReadAllText($f.FullName, $enc)
    foreach ($m in [regex]::Matches($text, 'get_env_var\("(MAKED_[A-Z_]+)"\)')) {
      $name = $m.Groups[1].Value
      if (-not $seen.ContainsKey($name)) { $seen[$name] = $true; $count++ }
    }
  }
  $count
}

# The pages the server holds: the ring's pages, the utility pages, the index
# and the not-found page.
function Get-PageShape {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/pages.mbt'), $enc)
  $static = ([regex]::Matches($text, '(?m)^        "[a-z0-9-]+",[ \t]*$')).Count
  $fixed = ([regex]::Matches($text, 'slug: "(index|404)"')).Count
  @($static, $fixed)
}

# The library packages -- the ones that are not executables. The executables
# are applications; the packages are what a reader can depend on. The
# module's own manifest is not a package either.
#
# The vendored trees are pruned: .mooncakes/ and .repos/ are other people's
# source, re-fetched on demand, and a package in either of them is not a
# package of this module. Counting them made the tree hold 163 packages
# where it holds two, and the document was right and the gate was wrong.
function Get-PackageCount {
  $count = 0
  foreach ($dir in (Get-ChildItem $PWD -Directory)) {
    if ($dir.Name -in @('_build', '.mooncakes', '.repos', '.git')) { continue }
    foreach ($m in (Get-ChildItem $dir.FullName -Filter 'moon.pkg' -File -Recurse)) {
      $text = [System.IO.File]::ReadAllText($m.FullName, $enc)
      if ($text -notmatch 'pkgtype\(kind: "executable"\)') { $count++ }
    }
  }
  $count
}

# The platforms a release is built for.
function Get-PlatformCount {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD '.github/workflows/publish.yml'), $enc)
  ([regex]::Matches($text, '(?m)^[ \t]*- os: ')).Count
}

# The mutation suites.
function Get-SuiteCount {
  (Get-ChildItem (Join-Path $PWD 'tools') -Filter 'mutate-*.ps1' -File).Count
}

# The languages the backend answers in.
function Get-LanguageCount {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/i18n.mbt'), $enc)
  $m = [regex]::Match($text, '(?s)pub enum Lang \{.*?\n\}')
  if (-not $m.Success) { return 0 }
  $body = $m.Value -replace '(?s)^pub enum Lang \{', '' -replace '(?s)\n\}$', ''
  $count = 0
  foreach ($line in ($body -split "`n")) {
    if ($line -match '^[ \t]*(//|$)') { continue }
    $count++
  }
  $count
}

# The measures a session's report carries: the metric constructors the report
# builds for itself.
function Get-MeasureCount {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/metrics.mbt'), $enc)
  $out = @()
  $inside = $false
  foreach ($line in ($text -split "`r?`n")) {
    if ($line -match 'let metrics : Array\[Metric\] = \[') { $inside = $true; continue }
    if ($inside -and $line -match '^\s*\]') { $inside = $false }
    if ($inside) {
      foreach ($m in [regex]::Matches($line, '_metric\(')) { $out += 1 }
    }
  }
  $out.Count
}

# The example machine that ships with the repository, section by section.
function Get-ExampleShape {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'models/product-iteration.json'), $enc)
  $section = ''
  $counts = @{}
  foreach ($line in ($text -split "`n")) {
    if ($line -match '^  "([a-z]+)": \[') {
      $section = $Matches[1]
      if (-not $counts.ContainsKey($section)) { $counts[$section] = 0 }
      continue
    }
    if ($line -match '^    \{' -and $counts.ContainsKey($section)) { $counts[$section]++ }
  }
  @((Get-CountOrZero $counts 'domains'),
    (Get-CountOrZero $counts 'positions'),
    (Get-CountOrZero $counts 'slots'))
}

function Get-CountOrZero($table, $key) {
  if ($table.ContainsKey($key)) { return $table[$key] }
  0
}

$ringDomains = @(Get-RingDomains)
$domainCount = $ringDomains.Count
$domainNames = $ringDomains
$toolCount = Get-ToolCount
$fileCount = Get-FileCount
$pageShape = Get-PageShape
$pageCount = $domainCount + $pageShape[0] + $pageShape[1]
$packageCount = Get-PackageCount
$platformCount = Get-PlatformCount
$suiteCount = Get-SuiteCount
$languageCount = Get-LanguageCount
$measureCount = Get-MeasureCount
$exampleShape = Get-ExampleShape

# The claims, the counts the tree has, and the patterns that find the counts
# in the document. A pattern is the text before the number word and the text
# after it, with a bar between the two.
#
# The claims are read back in the order they are written here, and the
# patterns of a claim are read in the order they are written too, so that the
# two twins see the words in the same order and print the same message.
$claims = @(
  [pscustomobject]@{ label = 'Domains';           expected = $domainCount;        patterns = @('|-domain ring', 'the | domains in ring order', 'the | domain in ring order', 'The | domains are') }
  [pscustomobject]@{ label = 'Tools';             expected = $toolCount;          patterns = @('| tool') }
  [pscustomobject]@{ label = 'Files';             expected = $fileCount;          patterns = @('| files MAKED runs on', '| file MAKED runs on', '### The | files', '### The | file') }
  [pscustomobject]@{ label = 'Pages';             expected = $pageCount;          patterns = @('the | pages the server holds', 'the | page the server holds', 'the | public pages', 'the | public page') }
  [pscustomobject]@{ label = 'Packages';          expected = $packageCount;       patterns = @('ships | packages', 'ships | package') }
  [pscustomobject]@{ label = 'Platforms';         expected = $platformCount;      patterns = @('build for | platforms', 'build for | platform') }
  [pscustomobject]@{ label = 'Suites';            expected = $suiteCount;         patterns = @('across the | suites', 'across the | suite') }
  [pscustomobject]@{ label = 'Languages';         expected = $languageCount;      patterns = @('| languages', '| language') }
  [pscustomobject]@{ label = 'Measures';          expected = $measureCount;       patterns = @('session carries | measures') }
  [pscustomobject]@{ label = 'Example domains';   expected = $exampleShape[0];    patterns = @('| domains,') }
  [pscustomobject]@{ label = 'Example positions'; expected = $exampleShape[1];    patterns = @('| positions,') }
  [pscustomobject]@{ label = 'Example slots';     expected = $exampleShape[2];    patterns = @('| slots', '| slot') }
  [pscustomobject]@{ label = 'Mutation equivalents'; expected = $equivalentMutations; patterns = @('| deliberately equivalent') }
)

foreach ($claim in $claims) {
  $words = @()
  foreach ($pattern in $claim.patterns) {
    $parts = [regex]::Split($pattern, '\|')
    $re = $parts[0] + '([A-Za-z]+)' + $parts[1]
    foreach ($m in [regex]::Matches($readme, $re)) { $words += $m.Groups[1].Value }
  }
  $stated = ''
  $broken = ''
  foreach ($word in $words) {
    $w = $word.ToLowerInvariant()
    if (-not $wordNumbers.ContainsKey($w)) { continue }
    if ($stated -eq '') { $stated = $w }
    if ($wordNumbers[$w] -ne $claim.expected -and $broken -eq '') { $broken = $w }
  }
  if ($broken -ne '') {
    Write-Output ("  {0,-20} {1}: the tree has {2}, the document says {3}" -f 'Number words', $claim.label, $claim.expected, $broken)
    Write-Output "*** FAIL ***"
    $failures++
  } elseif ($stated -eq '') {
    Write-Output ("  {0,-20} {1}: the document does not state the count" -f 'Number words', $claim.label)
    Write-Output "*** FAIL ***"
    $failures++
  } else {
    Write-Output ("  ok      {0,-20} {1}: {2} ({3})" -f 'Number words', $claim.label, $stated, $claim.expected)
  }
}

# The names the document gives the ring's domains, against the names the tree
# gives them. A count of five is not the same claim as the five names.
function Get-DocDomainNames {
  $out = @()
  foreach ($m in [regex]::Matches($readme, 'The [A-Za-z]+ domains are ([^.]*)')) {
    foreach ($s in [regex]::Matches($m.Groups[1].Value, '`([a-z]+)`')) { $out += $s.Groups[1].Value }
  }
  Sort-Set $out
}

$docDomainNames = Get-DocDomainNames
if ($domainNames.Count -eq 0 -or $docDomainNames.Count -eq 0) {
  Write-Output ("  {0,-20} the domain names could not be found on both sides" -f 'Domain names')
  Write-Output "*** FAIL ***"
  $failures++
} elseif (Test-SameMembers $domainNames $docDomainNames) {
  Write-Output ("  ok      {0,-20} {1}" -f 'Domain names', ($docDomainNames -join ' '))
} else {
  Write-Output ("  {0,-20} the tree names [{1}], the document names [{2}]" -f 'Domain names', ($domainNames -join ' '), ($docDomainNames -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
}

# --- the measure names ----------------------------------------------------------
#
# The README names the five measures a session carries, and the tree gives
# each one a label -- the word the reader sees on the screen. A measure the
# tree calls something else is a measure the reader cannot find by name, and a
# measure the README leaves out is a measure the reader is not told about.
#
# The COUNT was watched; the NAMES were not. The measurement: the tree was
# made to call a measure something else, and the README was made to call a
# measure something the tree does not, and all four gate suites went on
# saying that every claim in the documents matches the tree. A count of five
# is not the same claim as the five names.
#
# The tree's names are the labels the metrics are given. The document's
# names are the backticked names in the sentence that enumerates them, and
# that sentence wraps across two lines, so the whole document is read at
# once.
function Get-CodeMeasureLabels {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/metrics.mbt'), $enc)
  $out = @()
  foreach ($m in [regex]::Matches($text, 'label: lang\.pick\("([^"]+)"')) { $out += $m.Groups[1].Value }
  Sort-Set $out
}

function Get-DocMeasureNames {
  $out = @()
  $sentence = [regex]::Match($readme, 'Every session carries five measures:([^.]*)')
  if (-not $sentence.Success) { return @() }
  foreach ($t in [regex]::Matches($sentence.Groups[1].Value, '`([^`]+)`')) { $out += $t.Groups[1].Value }
  Sort-Set $out
}

$codeMeasureLabels = @(Get-CodeMeasureLabels)
$docMeasureNames = @(Get-DocMeasureNames)

if ($codeMeasureLabels.Count -eq 0 -or $docMeasureNames.Count -eq 0) {
  Write-Output ("  {0,-20} the measure names could not be found on both sides" -f 'Measure names')
  Write-Output "*** FAIL ***"
  $failures++
} elseif (Test-SameMembers $codeMeasureLabels $docMeasureNames) {
  Write-Output ("  ok      {0,-20} {1}" -f 'Measure names', ($docMeasureNames -join ' '))
} else {
  Write-Output ("  {0,-20} the tree names [{1}], the document names [{2}]" -f 'Measure names', ($codeMeasureLabels -join ' '), ($docMeasureNames -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
}

# --- the protocol fields --------------------------------------------------------
#
# The README tells an agent how to wire itself up, and the fields every
# request's `params._meta` has to carry are the contract: an agent that
# spells one of them differently has every request it makes refused. The
# README states them and MAKED's own discovery document states them, and
# nothing compared the two -- so a README that spelled a field name
# differently would have gone unnoticed, and every request an agent made
# with it would have been refused.
#
# The discovery document is the source, because the discovery document is
# what the server ANSWERS with. Its note is where the protocol fields are
# written down, so that is where they are read from.
#
# The fields are found by the namespace they live in, which is specific
# enough to be read out of the whole document: a name in another namespace
# is the name of something else.

function Get-CodeProtocolFields {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/agent.mbt'), $enc)
  $m = [regex]::Match($text, '(?s)"protocol": \{(.*?)\n[ \t]*\},')
  if (-not $m.Success) { return @() }
  $out = @()
  foreach ($t in [regex]::Matches($m.Groups[1].Value, '`(io\.modelcontextprotocol/[A-Za-z]+)`')) { $out += $t.Groups[1].Value }
  Sort-Set $out
}

function Get-DocProtocolFields {
  $out = @()
  foreach ($t in [regex]::Matches($readme, '`(io\.modelcontextprotocol/[A-Za-z]+)`')) { $out += $t.Groups[1].Value }
  Sort-Set $out
}

$codeProtocolFields = @(Get-CodeProtocolFields)
$docProtocolFields = @(Get-DocProtocolFields)

if ($codeProtocolFields.Count -eq 0 -or $docProtocolFields.Count -eq 0) {
  Write-Output ("  {0,-20} the protocol fields could not be found on both sides" -f 'Protocol fields')
  Write-Output "*** FAIL ***"
  $failures++
} elseif (Test-SameMembers $codeProtocolFields $docProtocolFields) {
  Write-Output ("  ok      {0,-20} {1}" -f 'Protocol fields', $codeProtocolFields.Count)
} else {
  Write-Output ("  {0,-20} the tree names [{1}], the document names [{2}]" -f 'Protocol fields', ($codeProtocolFields -join ' '), ($docProtocolFields -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
}

# --- the method the protocol does not have --------------------------------------
#
# The README tells a reader what happens when it sends `initialize`: this
# version of the protocol has no such method, and the server answers with
# "Method not found".  MAKED's own discovery document says the same thing in
# its protocol note -- "There is no handshake in this version of the protocol:
# `initialize` is not a method" -- and nothing compared the two.
#
# The discovery document is the source, because the discovery document is what
# the server ANSWERS with. Its note is where the method is written down, so
# that is where it is read from -- the same place the protocol fields and the
# protocol headers are read from, and for the same reason.
#
# The method is found by the words that follow it: a name in backticks that
# "is not a method" follows is the method the protocol does not have, and a
# name those words do not follow is the name of something else.
#
# The comparison is two ways.  A reader who sends a method the server does have
# is sent to a method the document says is not there, and a reader who is not
# told about a method the tree does not have will keep sending it.  The
# document and the tree have to name the same methods.
#
# The gate prints the SET the document names and not its size: a count cannot
# see two twins reading two different sets of the same size.

function Get-CodeAbsentMethods {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/agent.mbt'), $enc)
  $m = [regex]::Match($text, '(?s)"protocol": \{(.*?)\n[ \t]*\},')
  if (-not $m.Success) { return @() }
  $out = @()
  foreach ($t in [regex]::Matches($m.Groups[1].Value, '`([A-Za-z_][A-Za-z0-9_]*)` is not a method')) { $out += $t.Groups[1].Value }
  Sort-Set $out
}

function Get-DocAbsentMethods {
  $out = @()
  foreach ($t in [regex]::Matches($readme, '`([A-Za-z_][A-Za-z0-9_]*)` is not a method')) { $out += $t.Groups[1].Value }
  Sort-Set $out
}

$codeAbsentMethods = @(Get-CodeAbsentMethods)
$docAbsentMethods = @(Get-DocAbsentMethods)

if ($codeAbsentMethods.Count -eq 0 -or $docAbsentMethods.Count -eq 0) {
  Write-Output ("  {0,-20} the method that is not a method could not be found on both sides" -f 'Absent method')
  Write-Output "*** FAIL ***"
  $failures++
} elseif (Test-SameMembers $codeAbsentMethods $docAbsentMethods) {
  Write-Output ("  ok      {0,-20} {1}" -f 'Absent method', ($docAbsentMethods -join ' '))
} else {
  Write-Output ("  {0,-20} the tree names [{1}], the document names [{2}]" -f 'Absent method', ($codeAbsentMethods -join ' '), ($docAbsentMethods -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
}
# --- the protocol headers --------------------------------------------------------
#
# The README tells a reader what a request over HTTP has to carry: the
# protocol's own version header, and a header that names the method the body
# carries. Each name is a contract -- a request that spells one of them
# differently is a request the server does not recognise.
#
# Nothing compared them. The measurement: the tree's discovery note was made to
# name a header the README does not name, and the README was made to name a
# header the tree does not name, and so was the guide, and all four gate suites
# went on saying that every claim in the documents matches the tree.
#
# The discovery document is the source, because the discovery document is what
# the server ANSWERS with. Its note is where the headers are written down, so
# that is where they are read from -- the same place the protocol fields are
# read from, and for the same reason.
#
# The headers are found by the word that comes after them: a name in backticks
# that the word header follows, close by, is a header, and a name the word does
# not follow is the name of something else. The window stops at the next
# backtick, so one name can never be read as another.
#
# The name is written with its value, and only the name is compared: the
# document says `MCP-Protocol-Version: 2026-07-28`.
#
# The comparison is TWO-WAY: the document's list enumerates the headers, so a
# header it leaves out is a header a reader would not send, and a header it
# names that the tree does not is a header the server does not want.
function Get-CodeProtocolHeaders {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/agent.mbt'), $enc)
  $m = [regex]::Match($text, '(?s)"protocol": \{(.*?)\n[ \t]*\},')
  if (-not $m.Success) { return @() }
  $out = @()
  foreach ($t in [regex]::Matches($m.Groups[1].Value, '`([A-Za-z][A-Za-z0-9-]*)(:[^`]*)?`[^`]{0,20}header')) { $out += $t.Groups[1].Value }
  Sort-Set $out
}

function Get-DocProtocolHeaders {
  $out = @()
  foreach ($t in [regex]::Matches($readme, '`([A-Za-z][A-Za-z0-9-]*)(:[^`]*)?`[^`]{0,20}header')) { $out += $t.Groups[1].Value }
  Sort-Set $out
}

$codeProtocolHeaders = @(Get-CodeProtocolHeaders)
$docProtocolHeaders = @(Get-DocProtocolHeaders)

if ($codeProtocolHeaders.Count -eq 0 -or $docProtocolHeaders.Count -eq 0) {
  Write-Output ("  {0,-20} the protocol headers could not be found on both sides" -f 'Protocol headers')
  Write-Output "*** FAIL ***"
  $failures++
} elseif (Test-SameMembers $codeProtocolHeaders $docProtocolHeaders) {
  Write-Output ("  ok      {0,-20} {1}" -f 'Protocol headers', ($docProtocolHeaders -join ' '))
} else {
  Write-Output ("  {0,-20} the tree names [{1}], the document names [{2}]" -f 'Protocol headers', ($codeProtocolHeaders -join ' '), ($docProtocolHeaders -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
}
# --- the status a refusal comes back with -------------------------------------
#
# The README's error handling says what a refusal looks like, and the one
# number in it is the status: a slot that does not exist comes back as `400`.
# Nothing compared that with the code, so a README that said `404` would have
# gone unnoticed -- and a reader writing a client against the document would
# have been reading the wrong status.
#
# The tree is the source. The branch that answers for a slot that does not
# exist is the one that names the slot, and the status it answers with is the
# status the document has to state. The naming of the slot is guarded by the
# integration suite, which asks the running server and reads the name back;
# the status is a number in the document, so it is checked here.
#
# The claim is found by its own shape -- the sentence about a slot that does
# not exist -- so a status code written anywhere else in the document is not
# read as this one. The sentence is read from the whole document at once,
# because it wraps across two lines.

function Get-CodeRefusalStatus {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/api.mbt'), $enc)
  $inside = $false
  $indent = 0
  foreach ($line in ($text -split "`n")) {
    if ($line -cmatch 'UnknownSlot\(name\) => \{') {
      $inside = $true
      # The indentation of the branch itself. The branch ends at a brace at
      # that indentation -- and not at the brace that closes the body literal
      # inside it, which is indented further and is not the end of anything.
      $indent = $line.Length - $line.TrimStart().Length
      continue
    }
    if ($inside -and $line -cmatch 'status=([0-9]+)') { return $Matches[1] }
    if ($inside -and $line -cmatch '^([ \t]*)\}' -and $Matches[1].Length -eq $indent) { return '' }
  }
  ''
}

function Get-DocRefusalStatus {
  $flat = ($readme -replace "`n", ' ') -replace ' +', ' '
  $m = [regex]::Match($flat, 'slot that does not exist comes back as `([0-9]{3})`')
  if ($m.Success) { $m.Groups[1].Value } else { '' }
}

$codeRefusalStatus = Get-CodeRefusalStatus
$docRefusalStatus = Get-DocRefusalStatus

if ($codeRefusalStatus -eq '') {
  Write-Output ("  {0,-20} the tree does not say what a refusal answers with" -f 'Refusal status')
  Write-Output "*** FAIL ***"
  $script:failures++
} else {
  Test-Claim 'Refusal status' $codeRefusalStatus $docRefusalStatus
}
# --- the paths the build writes ------------------------------------------------
#
# The README tells a reader how to start the MCP server, and the command it
# gives names a file under _build/. A path the build does not produce is a
# command that fails with "file not found" and nothing else, so the README's
# path has to be one the tree's scripts name.
#
# The tree is the scripts: build.ps1 stages the bundle, the Dockerfile finds
# both outputs, the integration suite runs the server and the MCP command. The
# gate scripts are left out -- they read the tree, they do not build from it.

function Get-TreeBuildOutputs {
  $out = @()
  $files = @()
  foreach ($root in @('build.ps1', 'Dockerfile')) {
    if (Test-Path $root) { $files += (Get-Item $root) }
  }
  foreach ($dir in @('tools', '.github')) {
    if (Test-Path $dir) {
      $files += @(Get-ChildItem -Path $dir -Recurse -File | Where-Object {
        $_.Name -notlike 'check-*.sh' -and $_.Name -notlike 'check-*.ps1'
      })
    }
  }
  foreach ($f in $files) {
    $text = [System.IO.File]::ReadAllText($f.FullName, $enc)
    foreach ($m in [regex]::Matches($text, '_build/[A-Za-z0-9_.-]+(?:/[A-Za-z0-9_.-]+)*')) {
      $out += $m.Value
    }
  }
  Sort-Set $out
}

function Get-DocBuildOutputs {
  $out = @()
  foreach ($m in [regex]::Matches($readme, '_build/[A-Za-z0-9_.-]+(?:/[A-Za-z0-9_.-]+)*')) {
    $out += $m.Value
  }
  Sort-Set $out
}

$treeBuildOutputs = Get-TreeBuildOutputs
$docBuildOutputs = Get-DocBuildOutputs
$buildMissing = @($docBuildOutputs | Where-Object { $treeBuildOutputs -cnotcontains $_ })

if ($buildMissing.Count -eq 0) {
  Write-Output ("  ok      {0,-20} {1}" -f 'Build outputs', $docBuildOutputs.Count)
} else {
  Write-Output ("  {0,-20} the document states [{1}], and the tree builds no such path" -f 'Build outputs', ($buildMissing -join ' '))
  Write-Output "*** FAIL ***"
  $script:failures++
}
# --- the export formats the document uses --------------------------------------
#
# The README shows the export URL a reader can copy, and the format values in
# it have to be ones the server answers. An export that asks for a format the
# handler does not know comes back as a 400 with "unknown_format", and a
# reader who copied the line finds that out the hard way.
#
# The tree is the handler: the values it matches on are the values it answers.
#
# The document is TWO places, not one: the query values its examples write, and
# the formats the row that describes the route says it answers. The second
# place was not read, and nothing else held it either. The measurement that
# found it: the server was made to stop answering the markdown spelling -- so
# that the row's claim became false -- and the row was made to name a format
# the server does not answer, and all four gate suites went on saying that
# every claim in the documents matches the tree. The backend tests went on
# passing too: 433 of them, on a tree whose server no longer answered the
# format the row names.
#
# The comparison is one way, because the handler may know more formats than
# the document names -- an alias nobody writes is still an alias -- but every
# format the document names has to be one the server answers.
#
# The gate prints the SET the document names and not its size: a count cannot
# see two twins reading two different sets of the same size.

function Get-CodeExportFormats {
  $out = @()
  $lines = [System.IO.File]::ReadAllLines((Join-Path $PWD 'backend/api.mbt'), $enc)
  $inside = $false
  foreach ($line in $lines) {
    if ($line -cmatch 'app\.get\("/api/sessions/:id/export"') { $inside = $true }
    if ($inside -and $line -ceq '  })') { break }
    if ($inside) {
      foreach ($m in [regex]::Matches($line, 'Some\("([a-z]+)"\)')) {
        $out += $m.Groups[1].Value
      }
    }
  }
  Sort-Set $out
}

# The formats the row that describes the export route names.  The row is found
# by the route it names, and the formats are read from the cell that describes
# it -- the method and the route are in the cells before it.
function Get-DocExportRowFormats {
  $out = @()
  foreach ($line in ($readme -split "`r?`n")) {
    if ($line -cnotmatch '^\|.*api/sessions/:id/export.*\|') { continue }
    $cells = $line -split '\|'
    if ($cells.Count -lt 4) { continue }
    foreach ($m in [regex]::Matches($cells[3], '`(?<f>[a-z]+)`')) {
      $out += $m.Groups['f'].Value
    }
  }
  Sort-Set $out
}

# The document's formats: the query values its examples write, and the formats
# its row names.
function Get-DocExportFormats {
  $out = @()
  foreach ($m in [regex]::Matches($readme, 'format=([a-z]+)')) {
    $out += $m.Groups[1].Value
  }
  foreach ($f in (Get-DocExportRowFormats)) {
    $out += $f
  }
  Sort-Set $out
}

$codeExportFormats = Get-CodeExportFormats
$docExportFormats = Get-DocExportFormats
$exportMissing = @($docExportFormats | Where-Object { $codeExportFormats -cnotcontains $_ })

if ($exportMissing.Count -eq 0) {
  Write-Output ("  ok      {0,-20} {1}" -f 'Export formats', ($docExportFormats -join ' '))
} else {
  Write-Output ("  {0,-20} the document asks for [{1}], and the server does not answer it" -f 'Export formats', ($exportMissing -join ' '))
  Write-Output "*** FAIL ***"
  $script:failures++
}
# --- the ring's order ----------------------------------------------------------
#
# The ring is a ring, and the ORDER is the claim: Model before Data before
# Experience. The README states it in two vocabularies -- the lowercase ids
# in the sentence that names the five domains, and the titles in the
# headline that draws the ring -- and the set comparison above does not see
# an order at all: a ring written in a different order has the same five
# names in it.
#
# The tree's ring is the tuples, in the order they are written. The
# document's ids are read from the sentence that names the domains, in the
# order it writes them.
#
# The titles are the other half, and they are read in two ways. The WHOLE
# sequence has to be there: the document states the ring in titles, and a
# document that stopped doing so would be saying less than it says now.
# And every RUN of the tree's titles the document writes has to be a
# contiguous part of the ring -- "Model Data" is the ring's first two, and
# "Data Model" is not the ring at all. The runs are found with the tree's
# own titles, so a run of capitalised words that is not the ring (the
# group states, a table header) is not read as one.
#
# Every run is read, not just one of them: the ring is drawn in two places
# in the README, and a wrong drawing in one of them is a wrong drawing.

function Get-CodeRingIds {
  $out = @()
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/pages.mbt'), $enc)
  foreach ($m in [regex]::Matches($text, '\("([a-z]+)", "[^"]+", "[A-Z]"')) {
    $out += $m.Groups[1].Value
  }
  ($out -join ' ')
}

function Get-CodeRingTitles {
  $out = @()
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/pages.mbt'), $enc)
  foreach ($m in [regex]::Matches($text, '\("[a-z]+", "([^"]+)", "[A-Z]"')) {
    $out += $m.Groups[1].Value
  }
  ($out -join ' ')
}

# The tree's titles as an alternation, to find the runs with.
function Get-RingTitleAlternation($titles) {
  $parts = @($titles -split ' ' | Where-Object { $_ -ne '' })
  if ($parts.Count -eq 0) { return '' }
  '(' + ([string]::Join('|', $parts)) + ')'
}

# The pattern the whole sequence is found by, built from the tree's titles:
# each title, separated by things that are not letters.
function Get-RingTitlePattern($titles) {
  $parts = @($titles -split ' ' | Where-Object { $_ -ne '' })
  if ($parts.Count -eq 0) { return '' }
  if ($parts.Count -eq 1) { return $parts[0] }
  $parts[0] + '[^A-Za-z0-9]+' + ([string]::Join('[^A-Za-z0-9]+', $parts[1..($parts.Count - 1)]))
}

# The ids the document states, in the order it states them.
function Get-DocRingIds {
  $out = @()
  foreach ($m in [regex]::Matches($readme, 'The [A-Za-z]+ domains are ([^.]*)')) {
    foreach ($s in [regex]::Matches($m.Groups[1].Value, '`([a-z]+)`')) { $out += $s.Groups[1].Value }
  }
  ($out -join ' ')
}

# The runs of the tree's titles the document writes, one per line.
function Get-DocRingRuns($titles) {
  $alt = Get-RingTitleAlternation $titles
  if ($alt -eq '') { return @() }
  $run = $alt + '([^A-Za-z0-9]+' + $alt + ')*'
  $text = ($readme -replace "`n", ' ') -replace ' +', ' '
  $out = @()
  foreach ($m in [regex]::Matches($text, $run)) {
    $seq = @()
    foreach ($t in [regex]::Matches($m.Value, $alt)) { $seq += $t.Value }
    $out += ($seq -join ' ')
  }
  Sort-Set $out
}

$codeRingIds = Get-CodeRingIds
$codeRingTitles = Get-CodeRingTitles
$docRingIds = Get-DocRingIds
$ringTitlePattern = Get-RingTitlePattern $codeRingTitles
$docFlatOrder = ($readme -replace "`n", ' ') -replace ' +', ' '
$docRingRuns = @(Get-DocRingRuns $codeRingTitles)
$ringTitleFound = [regex]::IsMatch($docFlatOrder, $ringTitlePattern)

if ($codeRingIds -eq '') {
  Write-Output ("  {0,-20} no domain could be derived from the ring" -f 'Ring order')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($docRingIds -eq '') {
  Write-Output ("  {0,-20} the document does not state the domains in order" -f 'Ring order')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($codeRingIds -cne $docRingIds) {
  Write-Output ("  {0,-20} the tree says [{1}], the document says [{2}]" -f 'Ring order', $codeRingIds, $docRingIds)
  Write-Output "*** FAIL ***"
  $failures++
} elseif (-not $ringTitleFound) {
  Write-Output ("  {0,-20} the tree says [{1}], the document does not state them in that order" -f 'Ring order', $codeRingTitles)
  Write-Output "*** FAIL ***"
  $failures++
} else {
  $haystack = ' ' + $codeRingTitles + ' '
  $badRun = ''
  foreach ($run in $docRingRuns) {
    if ($run -eq '') { continue }
    if (-not $haystack.Contains(' ' + $run + ' ')) { $badRun = $badRun + $run + ' ' }
  }
  if ($badRun -ne '') {
    $badRun = $badRun.TrimEnd()
    Write-Output ("  {0,-20} the tree says [{1}], the document writes the ring as [{2}]" -f 'Ring order', $codeRingTitles, $badRun)
    Write-Output "*** FAIL ***"
    $failures++
  } else {
    Write-Output ("  ok      {0,-20} {1}" -f 'Ring order', $codeRingIds)
  }
}
# --- the language switch -------------------------------------------------------
#
# The server answers in two languages, and the parameter that asks for one is
# a claim about the code: the table says that `zh` asks for the Chinese and
# that an absent parameter means the English. Nothing compared the table
# with the code, so a document that said `cn` while the code answered to
# `zh` would have gone unnoticed -- and the reader would send a parameter
# the server does not recognise.
#
# The code is the source: Lang::code() gives the code each language answers
# to, and lang_from_query() says what an absent parameter means. The
# document's rows are found by their own shape -- a row whose second cell
# is one of the code's language names -- so a row that is not part of the
# table is not read as one.
#
# The row that says "no parameter" is the one whose parameter is written
# between ASTERISKS, the same convention the environment-variable table
# uses for "*(unset)*". A parameter that is a value is written in
# backticks. The asterisks are the signal, and they have to survive the
# reading: a marker that reads as a bare word ("absent") is a word the
# server would answer to in English, which is not what the row says.

function Get-CodeLangPairs {
  $out = @()
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/i18n.mbt'), $enc)
  $inside = $false
  foreach ($line in ($text -split "`r?`n")) {
    if ($line -match '^pub fn Lang::code\(') { $inside = $true; continue }
    if ($inside -and $line -match '^\}') { break }
    if ($inside -and $line -match '^\s*([A-Z][A-Za-z]*) => "([^"]+)"') {
      $out += ($Matches[1] + ' ' + $Matches[2])
    }
  }
  $out
}

function Get-CodeLangDefault {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/i18n.mbt'), $enc)
  $inside = $false
  foreach ($line in ($text -split "`r?`n")) {
    if ($line -match '^pub fn lang_from_query\(') { $inside = $true; continue }
    if ($inside -and $line -match 'None => ([A-Z][A-Za-z]*)') { return $Matches[1] }
  }
  ''
}

# The code a language answers to.
function Get-LangCodeOf($variant, $pairs) {
  foreach ($pair in $pairs) {
    $parts = $pair -split ' '
    if ($parts[0] -ceq $variant) { return $parts[1] }
  }
  ''
}

# The rows the document states: "parameter language", read from the rows
# whose second cell is one of the code's language names. The parameter cell
# keeps its asterisks, because they are what says "no parameter".
function Get-DocLangRows($pairs) {
  $out = @()
  foreach ($pair in $pairs) {
    $variant = ($pair -split ' ')[0]
    $pattern = '(?m)^\|([^|\r\n]*)\|\s*' + $variant + '\s*\|'
    foreach ($m in [regex]::Matches($readme, $pattern)) {
      $param = $m.Groups[1].Value -replace '`', ''
      $param = $param.Trim()
      if ($param -eq '') { continue }
      $out += ($param + "`t" + $variant)
    }
  }
  $out
}

$codeLangPairs = @(Get-CodeLangPairs)
$codeLangDefault = Get-CodeLangDefault
$docLangRows = @(Get-DocLangRows $codeLangPairs)

$langProblem = ''
$langDefaultStated = 0
foreach ($row in $docLangRows) {
  $parts = $row -split "`t"
  $param = $parts[0]
  $variant = $parts[1]
  $code = Get-LangCodeOf $variant $codeLangPairs
  if ($code -eq '') {
    $langProblem = "the tree has no language named $variant"
  } elseif ($param.Contains('*')) {
    $langDefaultStated = 1
    if ($variant -cne $codeLangDefault) {
      $langProblem = "an absent parameter means $codeLangDefault, the document says $variant"
    }
  } else {
    if ($param -cne $code) {
      $langProblem = "the tree asks for $variant with $code, the document says $param"
    }
  }
  if ($langProblem -ne '') { break }
}

if ($codeLangPairs.Count -eq 0) {
  Write-Output ("  {0,-20} no language could be derived from the code" -f 'Language switch')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($docLangRows.Count -eq 0) {
  Write-Output ("  {0,-20} the document does not state the language switch" -f 'Language switch')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($langDefaultStated -eq 0) {
  Write-Output ("  {0,-20} the document does not state what an absent parameter means" -f 'Language switch')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($langProblem -ne '') {
  Write-Output ("  {0,-20} {1}" -f 'Language switch', $langProblem)
  Write-Output "*** FAIL ***"
  $failures++
} else {
  $langCodes = @($codeLangPairs | ForEach-Object { ($_ -split ' ')[1] }) -join ' '
  Write-Output ("  ok      {0,-20} {1}" -f 'Language switch', $langCodes)
}

# --- the routes that answer in a language --------------------------------------
#
# The README shows a reader how to ask for the Chinese, with a block of
# requests that carry ?lang=. Every one of them is a claim about the server:
# it says the route answers in the language asked for. A route that does not
# take the parameter answers in English whatever the reader sends, so the
# example is wrong in the way that costs a reader the most -- it looks like it
# worked.
#
# Nothing watched it. The measurement: the document asked for a language on a
# route that does not take one, and the server stopped answering in a language
# on a route the document asked it in, and all four gate suites went on saying
# that every claim in the documents matches the tree.
#
# The claim is read by its own shape. The tree's claim is the route whose
# handler asks for the language the request named. The document's claim is the
# lines that show a method, a path and the parameter.
#
# The comparison is ONE-WAY: the document's block is an example, and an example
# is free to be shorter than the truth. What it may not do is name a route
# that does not take the parameter.

# The routes whose handler asks for the language the request named.
function Get-CodeLanguageRoutes {
  $out = @()
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/api.mbt'), $enc)
  $method = ''
  $path = ''
  $body = ''
  $expect = $false
  foreach ($line in ($text -split "`r?`n")) {
    if ($line -match '^fn ') {
      if ($method -and $path -and $body -match 'lang_of\(req\)') { $out += ($method + ' ' + $path) }
      $method = ''; $path = ''; $body = ''; $expect = $false
      continue
    }
    if ($line -match 'app\.(get|post|put|delete|patch)\(') {
      if ($method -and $path -and $body -match 'lang_of\(req\)') { $out += ($method + ' ' + $path) }
      $method = ''; $path = ''; $body = ''; $expect = $false
      $m = [regex]::Match($line, 'app\.(get|post|put|delete|patch)\(')
      $method = $m.Groups[1].Value.ToUpperInvariant()
      $body = $line
      $p = [regex]::Match($line, '"/api/[^"]*"')
      if ($p.Success) {
        $path = $p.Value.Trim('"')
      } else {
        $expect = $true
      }
      continue
    }
    if ($expect) {
      $p = [regex]::Match($line, '"/api/[^"]*"')
      if ($p.Success) { $path = $p.Value.Trim('"') }
      $expect = $false
    }
    if ($method) { $body = $body + "`n" + $line }
  }
  if ($method -and $path -and $body -match 'lang_of\(req\)') { $out += ($method + ' ' + $path) }
  Sort-Set $out
}

# The requests the document shows asking for a language. The parameter need
# not be the first in the query -- the export shows ?format=md&lang=zh -- so
# the whole request is kept and the route is split off when it is matched.
function Get-DocLanguageRoutes {
  $out = @()
  foreach ($m in [regex]::Matches($readme, '(?m)^(GET|POST|PUT|DELETE|PATCH)[ \t]+(/api/[^?\s]+)\?([^\s]*lang=)')) {
    $out += ($m.Groups[1].Value + ' ' + $m.Groups[2].Value + '?' + $m.Groups[3].Value)
  }
  Sort-Set $out
}

$codeLanguageRoutes = @(Get-CodeLanguageRoutes)
$docLanguageRoutes = @(Get-DocLanguageRoutes)
$languagePatterns = @()
foreach ($route in $codeLanguageRoutes) {
  $parts = $route -split ' '
  $pathPattern = [regex]::Replace($parts[1], ':[A-Za-z_]+', '[^/]+')
  $languagePatterns += ('^' + $parts[0] + ' ' + $pathPattern + '$')
}

$languageUnasked = @()
foreach ($asked in $docLanguageRoutes) {
  $askedRoute = ($asked -split '\?')[0]
  $matched = $false
  foreach ($pattern in $languagePatterns) {
    if ($askedRoute -cmatch $pattern) { $matched = $true; break }
  }
  if (-not $matched) { $languageUnasked += $asked }
}

if ($codeLanguageRoutes.Count -eq 0) {
  Write-Output ("  {0,-20} no route could be derived that answers in a language" -f 'Language routes')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($docLanguageRoutes.Count -eq 0) {
  Write-Output ("  {0,-20} the document asks for no language at all" -f 'Language routes')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($languageUnasked.Count -gt 0) {
  Write-Output ("  {0,-20} the document asks for a language on routes that do not take one: {1}" -f 'Language routes', ($languageUnasked -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
} else {
  Write-Output ("  ok      {0,-20} {1}" -f 'Language routes', $docLanguageRoutes.Count)
}
# --- the routes the document says do not take a language ------------------------
#
# The document says of one route that it needs no parameter -- the model
# carries both vocabularies and a client can choose for itself.  Nothing held
# that copy to the tree: the server could have started answering in one
# language on that route, and the document would have gone on saying that it
# takes none.
#
# The claim is a NEGATION, and it is read as one.  The document's claim is a
# request in backticks and the words that deny a parameter right after it.
# The tree's claim is the routes whose handler asks for the language the
# request named, and those are the routes the gate above already derived.
#
# The whole document is flattened into one line first, because a document
# may write "does not" at the end of one line and "need it" at the start of
# the next.
#
# The comparison is ONE-WAY: the document may deny a language to fewer routes
# than there are.  What it may not do is deny one to a route that takes it.
function Get-DocNoLanguageRoutes {
  $text = [regex]::Replace($readme, '[\r\n]+', ' ')
  $out = @()
  foreach ($m in [regex]::Matches($text, '`((GET|POST|PUT|DELETE|PATCH) /api/[^`?]+)`\s*(does not\s+(need|take|require|accept)|(needs|takes|requires)\s+no|without)')) {
    $out += $m.Groups[1].Value
  }
  Sort-Set $out
}

$docNoLanguageRoutes = @(Get-DocNoLanguageRoutes)
$noLangWrong = @()
foreach ($noLangClaim in $docNoLanguageRoutes) {
  $noLangMatched = $false
  foreach ($noLangPattern in $languagePatterns) {
    if ($noLangClaim -cmatch $noLangPattern) { $noLangMatched = $true; break }
  }
  if ($noLangMatched) { $noLangWrong += $noLangClaim }
}

if ($codeLanguageRoutes.Count -eq 0) {
  Write-Output ("  {0,-20} no route could be derived that answers in a language" -f 'No language route')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($docNoLanguageRoutes.Count -eq 0) {
  Write-Output ("  {0,-20} the document says no route takes no language" -f 'No language route')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($noLangWrong.Count -gt 0) {
  Write-Output ("  {0,-20} the document says these routes take no language, and they do: {1}" -f 'No language route', ($noLangWrong -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
} else {
  Write-Output ("  ok      {0,-20} {1}" -f 'No language route', ($docNoLanguageRoutes -join ' '))
}
# --- the language of the causal estimate -----------------------------------------
#
# The route read the language and threw it away.  `GET /api/research/causal`
# called `lang_of(req)` and used the answer for a notice about a corpus it could
# not read; the estimate itself was written in English, because the estimator had
# no language to write in.  Nothing watched it: the gate above derives a
# language-aware route from the presence of `lang_of(req)` in the handler, so the
# route counted as language-aware while its answer stayed English -- and every
# suite went on saying that every claim in the documents matches the tree.
#
# The claim is a CHAIN, and the chain is what is checked.  Four links carry the
# language from the reader to the sentence:
#
#   1. the request the browser builds carries the language
#   2. the click asks for the reader's language, not a fixed one
#   3. the route hands the language it read to the estimator
#   4. the route hands the language to the writer that makes the JSON
#
# and the document asks for the language on that route, which is the part the
# reader reads.
#
# A chain that only one environment walks is not covered by the tests: the
# backend tests call the estimator with a language and the browser tests check
# the request, but nothing walked the links together.
#
# What happens INSIDE the estimator is not this rule's business: the backend
# tests assert the Chinese sentences, and they run on every platform.  What
# this rule watches is the chain -- the places where the language can be
# dropped on the way from the reader to the sentence.
#
# The missing links are printed as a SET, not as a count: a count says how many
# are gone and not which, and "one link is missing" is a worse message than the
# name of it.

$causalLanguageMissing = @()

$frontendText = [System.IO.File]::ReadAllText((Join-Path $PWD 'frontend/app.mbt'), $enc)
if (-not $frontendText.Contains('"/api/research/causal" + lang_query(lang)')) {
  $causalLanguageMissing += 'the-request-does-not-carry-the-language'
}
if (-not $frontendText.Contains('causal_request(model.lang)')) {
  $causalLanguageMissing += 'the-click-does-not-ask-for-the-readers-language'
}

$apiText = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/api.mbt'), $enc)
if (-not $apiText.Contains('estimate_causal_effect(read.documents, lang)')) {
  $causalLanguageMissing += 'the-route-does-not-pass-the-language-to-the-estimator'
}
if (-not $apiText.Contains('causal_result.to_json(lang)')) {
  $causalLanguageMissing += 'the-route-does-not-pass-the-language-to-the-json'
}

if (-not $readme.Contains('/api/research/causal?lang=zh')) {
  $causalLanguageMissing += 'the-document-does-not-ask-for-the-language'
}

if ($causalLanguageMissing.Count -gt 0) {
  Write-Output ("  {0,-20} the causal estimate does not answer in the language asked for; these links are missing: {1}" -f 'Causal language', ($causalLanguageMissing -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
} else {
  Write-Output ("  ok      {0,-20} {1}" -f 'Causal language', 'the request, the click, the route and the document all carry the language')
}
# --- the language of a refusal --------------------------------------------------
#
# The route read the language and used it for the NOTICE and threw it away for
# the REFUSAL.  `PUT /api/research/config` answered in Chinese when the table
# was accepted and in English when the table was refused -- and a refusal is
# the answer a person who has just typed something wrong is guaranteed to
# read, and the one that says what to change.
#
# The claim is a CHAIN again, and it is the same chain: the route hands the
# language it read to the thing that writes the reason.
#
#   1. every call the request routes make to the three validators carries the
#      language
#   2. the document asks for the language on those routes
#
# The validators themselves are the backend tests' business: they assert the
# Chinese sentences, and they run on every platform.
#
# The missing links are printed as a SET, not as a count.

# The calls the request routes make to the three validators, with their
# arguments.  The call is read with BALANCED parentheses, because the
# arguments carry nested calls of their own (`current_model()`) and a regex
# cannot count them.
function Get-ValidatorCalls {
  $out = @()
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/api.mbt'), $enc)
  $names = @('Entry::from_json', 'ResearchConfig::from_json', 'CorpusConfig::from_json')
  foreach ($name in $names) {
    $at = 0
    while (($at = $text.IndexOf($name + '(', $at)) -ge 0) {
      $open = $at + $name.Length
      $depth = 1
      $i = $open + 1
      while ($i -lt $text.Length -and $depth -gt 0) {
        $ch = $text[$i]
        if ($ch -eq '(') { $depth++ } elseif ($ch -eq ')') { $depth-- }
        $i++
      }
      $args = $text.Substring($open + 1, $i - $open - 2)
      $out += , @($name, $args)
      $at = $i
    }
  }
  return $out
}

$validatorCalls = @(Get-ValidatorCalls)
$refusalMissing = @()
foreach ($call in $validatorCalls) {
  # The language is the standalone word, and the comparison is CASE-SENSITIVE:
  # `Lang::english()` is not a language, and a case-insensitive match would
  # say it was.  The bash twin's grep is case-sensitive by default, and the two
  # have to agree.
  if ($call[1] -cnotmatch '(^|[^A-Za-z0-9_])lang([^A-Za-z0-9_]|$)') {
    $refusalMissing += $call[0]
  }
}

if ($validatorCalls.Count -eq 0) {
  Write-Output ("  {0,-20} no call to a validator could be derived from the routes" -f 'Refusal language')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($refusalMissing.Count -gt 0) {
  Write-Output ("  {0,-20} these routes refuse in a language of their own: {1}" -f 'Refusal language', (($refusalMissing | Select-Object -Unique) -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
} else {
  $refusalDocMissing = @()
  # The document's language-asking routes, read the way the house reads them:
  # the path alone, because the query is the parameter the house asks for and
  # not part of the route's name.
  $docLanguagePaths = @($docLanguageRoutes | ForEach-Object { ($_ -split '\?')[0] })
  foreach ($refusalRoute in @(
      'POST /api/entries',
      'PUT /api/entries/1',
      'PUT /api/research/config',
      'PUT /api/research/corpus')) {
    if ($docLanguagePaths -notcontains $refusalRoute) {
      $refusalDocMissing += $refusalRoute
    }
  }
  if ($refusalDocMissing.Count -gt 0) {
    Write-Output ("  {0,-20} the document does not ask for a language on these routes: {1}" -f 'Refusal language', ($refusalDocMissing -join ' '))
    Write-Output "*** FAIL ***"
    $failures++
  } else {
    Write-Output ("  ok      {0,-20} {1}" -f 'Refusal language', 'the entries, the table and the corpus refuse in the language asked for')
  }
}
# --- the example machine speaks the reader's language ------------------------
#
# The machine that ships with the repository is the one a reader copies, and
# it is the only machine most readers will ever see.  It said "Idea" and
# "Raw idea" and "Ask", and a reader who asked in Chinese got all of it back
# in English -- because a name with no Chinese is shown in English, and the
# example machine had no Chinese for any of its names.  The format has always
# supported the twin (`title_zh`, `label_zh`, `gloss_zh`, `designation_zh`,
# `role_zh`, and a table of move names); the example just never used it.
#
# The rule walks the machine the way it is written -- one field per line, one
# object per section -- and asks every name it finds whether the Chinese
# twin is there.  The names that are missing are printed as a SET, not as a
# count: a count says how many are gone and not which, and the name of a
# missing twin is the whole of what a reader has to act on.
#
# The two files that ship are held to each other by a test
# (`backend/model_test.mbt`), so this rule only has to look at one of them:
# a machine whose two copies differ is a failure of that test, not of this
# one.
#
# The move names are the one set with spaces in it, so they are hyphenated
# here: one item per name, and an item a reader can find in the file.
#
# The walk can FAIL, and a walk that failed says nothing: an empty set of
# missing names reads as "nothing is missing", which is exactly the answer a
# broken walk gives for free. So the walk's own outcome is the answer too,
# and a walk that failed is a rule that failed.

$exampleLanguageMissing = @()
$exampleSection = ''
$inExampleObject = $false
$exampleFields = @{}
$exampleIdent = ''
$exampleLanguageRead = $true
$exampleLines = $null

function Test-HasChinese($fields, $key) {
  return $fields.ContainsKey($key) -and $fields[$key] -ne ''
}

try {
  $exampleLines = [System.IO.File]::ReadAllLines((Join-Path $PWD 'models/product-iteration.json'), $enc)
} catch {
  $exampleLines = $null
}
if ($null -eq $exampleLines) {
  $exampleLanguageRead = $false
  $exampleLines = @()
}

foreach ($line in $exampleLines) {
  if ($line -cmatch '^  "([a-z_]+)": \[') {
    $exampleSection = $Matches[1]
    continue
  }
  if ($line -cmatch '^    \{$') {
    $inExampleObject = $true
    $exampleFields = @{}
    $exampleIdent = ''
    continue
  }
  if ($inExampleObject -and $line -cmatch '^      "([a-z_]+)": "(.*)",?$') {
    $exampleKey = $Matches[1]
    $exampleValue = $Matches[2]
    $exampleFields[$exampleKey] = $exampleValue
    if ($exampleKey -eq 'id' -or $exampleKey -eq 'kind' -or $exampleKey -eq 'en') {
      $exampleIdent = $exampleValue
    }
    continue
  }
  if ($line -cmatch '^    \},?$') {
    if ($inExampleObject) {
      switch ($exampleSection) {
        'domains' {
          if (-not (Test-HasChinese $exampleFields 'title_zh')) { $exampleLanguageMissing += "domain.$exampleIdent.title" }
          if (-not (Test-HasChinese $exampleFields 'role_zh')) { $exampleLanguageMissing += "domain.$exampleIdent.role" }
        }
        'positions' {
          if (-not (Test-HasChinese $exampleFields 'label_zh')) { $exampleLanguageMissing += "position.$exampleIdent.label" }
          if (-not (Test-HasChinese $exampleFields 'gloss_zh')) { $exampleLanguageMissing += "position.$exampleIdent.gloss" }
        }
        'slots' {
          if (-not (Test-HasChinese $exampleFields 'designation_zh')) { $exampleLanguageMissing += "slot.$exampleIdent.designation" }
          if (-not (Test-HasChinese $exampleFields 'gloss_zh')) { $exampleLanguageMissing += "slot.$exampleIdent.gloss" }
        }
        'outcomes' {
          if (-not (Test-HasChinese $exampleFields 'label_zh')) { $exampleLanguageMissing += "outcome.$exampleIdent.label" }
        }
        'edges' {
          if (-not (Test-HasChinese $exampleFields 'zh')) { $exampleLanguageMissing += "edge.$exampleIdent" }
        }
      }
      $exampleFields = @{}
      $exampleIdent = ''
      $inExampleObject = $false
    }
    continue
  }
}
$exampleLanguageMissing = @($exampleLanguageMissing | ForEach-Object { $_ -replace ' ', '-' })

if (-not $exampleLanguageRead) {
  Write-Output ("  {0,-20} the example machine could not be read, so whether it speaks the readers language is unknown" -f 'Example language')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($exampleLanguageMissing.Count -gt 0) {
  Write-Output ("  {0,-20} the example machine does not speak the readers language; these names have no Chinese: {1}" -f 'Example language', ($exampleLanguageMissing -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
} else {
  Write-Output ("  ok      {0,-20} {1}" -f 'Example language', 'the example machine has a Chinese name for every name it has')
}
# --- the example table speaks the reader's language ----------------------------
#
# The machine that ships has a Chinese twin for every name it has, and so does
# the mapping table that ships. Two gaps make a table that a Chinese reader
# cannot use: a rule with no Chinese NAME is a rule the reader cannot read,
# and a rule with no Chinese WORDS is a rule that cannot fire on a Chinese
# document at all -- the corpus is the reader's own, and the reader's own
# documents are in the reader's language.
#
# The table is YAML, so the walk is line-oriented: the rules are the entries
# under `mapping:` and the fallback is the one under `fallback:`. What is
# reported is the SET of names that have no Chinese, so that a gap says which
# rule it is rather than how many there are.
#
# The walk can FAIL, and a walk that failed says nothing: an empty set of
# missing names reads as "nothing is missing", which is exactly the answer a
# broken walk gives for free. So the walk's own outcome is the answer too,
# and a walk that failed is a rule that failed.
function Get-TableValue($raw) {
  $v = $raw.Trim()
  if ($v -eq '""' -or $v -eq "''") { return '' }
  $v
}

function Get-ExampleTableMissing($lines) {
  $missing = @()
  $rule = ''
  $hasLabelZh = $false
  $hasNotesZh = $false
  $hasKeywordsZh = $false
  $inMapping = $false
  $inFallback = $false
  $inKeywordsZh = $false
  $fallbackZh = $false
  foreach ($line in $lines) {
    if ($line -cmatch '^mapping:') { $inMapping = $true; continue }
    if ($line -cmatch '^fallback:') {
      if ($rule -ne '') {
        if (-not $hasLabelZh) { $missing += "rule.$rule.label_zh" }
        if (-not $hasNotesZh) { $missing += "rule.$rule.notes_zh" }
        if (-not $hasKeywordsZh) { $missing += "rule.$rule.keywords_zh" }
        $rule = ''
      }
      $inMapping = $false
      $inFallback = $true
      continue
    }
    if ($inMapping -and $line -cmatch '^  - label: (.*)$') {
      if ($rule -ne '') {
        if (-not $hasLabelZh) { $missing += "rule.$rule.label_zh" }
        if (-not $hasNotesZh) { $missing += "rule.$rule.notes_zh" }
        if (-not $hasKeywordsZh) { $missing += "rule.$rule.keywords_zh" }
      }
      $rule = $Matches[1]
      $hasLabelZh = $false
      $hasNotesZh = $false
      $hasKeywordsZh = $false
      continue
    }
    if ($inMapping -and $line -cmatch '^    label_zh:(.*)$') {
      $hasLabelZh = ((Get-TableValue $Matches[1]) -ne '')
      continue
    }
    if ($inMapping -and $line -cmatch '^    notes_zh:(.*)$') {
      $hasNotesZh = ((Get-TableValue $Matches[1]) -ne '')
      continue
    }
    if ($inMapping -and $line -cmatch '^    keywords_zh:') { $inKeywordsZh = $true; continue }
    if ($inMapping -and $line -cmatch '^    [a-z_]+:') { $inKeywordsZh = $false; continue }
    if ($inMapping -and $inKeywordsZh -and $line -cmatch '^      - ') { $hasKeywordsZh = $true; continue }
    if ($inFallback -and $line -cmatch '^  label_zh:(.*)$') {
      if ((Get-TableValue $Matches[1]) -ne '') { $fallbackZh = $true }
      continue
    }
  }
  if ($rule -ne '') {
    if (-not $hasLabelZh) { $missing += "rule.$rule.label_zh" }
    if (-not $hasNotesZh) { $missing += "rule.$rule.notes_zh" }
    if (-not $hasKeywordsZh) { $missing += "rule.$rule.keywords_zh" }
  }
  if (-not $fallbackZh) { $missing += 'fallback.label_zh' }
  $missing
}

$exampleTableLines = $null
try {
  $exampleTableLines = [System.IO.File]::ReadAllLines((Join-Path $PWD 'research/product-iteration.yaml'), $enc)
} catch {
  $exampleTableLines = $null
}
if ($null -eq $exampleTableLines) {
  Write-Output ("  {0,-20} the example table could not be read, so whether it speaks the readers language is unknown" -f 'Research language')
  Write-Output "*** FAIL ***"
  $failures++
} else {
  $exampleTableMissing = @(Get-ExampleTableMissing $exampleTableLines | ForEach-Object { $_ -replace ' ', '-' })
  if ($exampleTableMissing.Count -gt 0) {
    Write-Output ("  {0,-20} the example table does not speak the readers language; these names have no Chinese: {1}" -f 'Research language', ($exampleTableMissing -join ' '))
    Write-Output "*** FAIL ***"
    $failures++
  } else {
    Write-Output ("  ok      {0,-20} {1}" -f 'Research language', 'the example table has a Chinese name for every name it has')
  }
}
# --- the machine can be changed while the server runs -------------------------
#
# The machine used to be chosen once, at start-up, by MAKED_MODEL, and nothing
# said otherwise: a reader who wanted a different machine had to stop the
# server, change the variable and start it again -- and every run they had
# already taken was read back through whichever machine happened to be running,
# which is a run described in the words of another machine.
#
# The claim is a CHAIN, and the chain is what is checked.  Eight links carry
# the promise from the reader's request to the step that is read back:
#
#   1. the machines on offer are listed
#   2. the machine is changed by a route
#   3. the change installs the machine
#   4. a file that cannot be read as a machine is refused
#   5. a session row carries the machine it was run on
#   6. every run is read back through its own machine
#   7. the document names the switch
#   8. the document says an exploration keeps its machine
#
# Every tree link is derived from the CODE that does the work -- the route that
# is registered, the install that happens, the columns the INSERT names, the
# body of the function that reads the run back -- and not from a mention of a
# path.  A path the workflow only mentions is not a path the server has.
#
# The derivation can FAIL, and a derivation that failed says nothing: an empty
# set of columns reads as "the row carries no machine", which is exactly the
# answer a broken walk gives for free.  So the walk's own exit status is the
# answer too, and a walk that failed is a rule that failed.
#
# The missing links are printed as a SET, not as a count: a count says how many
# are gone and not which, and the name of a missing link is the whole of what
# the reader has to act on.

# The columns the session row is written with.  The INSERT is the command that
# puts the machine in the row, so its column list is the fact -- not the
# SELECT beside it, and not the struct the row is read into.
function Get-SessionInsertColumns {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/database.mbt'), $enc)
  $flat = ($text -replace "`r`n", ' ') -replace "`n", ' '
  $flat = $flat -replace "`r", ''
  $m = [regex]::Match($flat, 'INSERT INTO sessions[^)]*\)')
  if (-not $m.Success) { return $null }
  $inner = [regex]::Match($m.Value, '\(([^)]*)\)')
  if (-not $inner.Success) { return $null }
  $out = @()
  foreach ($piece in $inner.Groups[1].Value.Split(',')) {
    $out += $piece.Trim()
  }
  $out
}

# The functions that read a run back, and the machine each of them takes the
# run's words from.  The walk is FUNCTION-SCOPED on purpose: a rule that only
# asked whether the name `model_of_session` appeared anywhere in the file
# would go on saying that every run is read through its own machine after one
# of the three had been changed to read through the running one.
function Get-SessionMachineReads {
  $out = @()
  $lines = [System.IO.File]::ReadAllLines((Join-Path $PWD 'backend/session.mbt'), $enc)
  $name = ''
  $body = ''
  foreach ($line in $lines) {
    if ($line -cmatch '^(pub )?(async )?fn ') {
      if ($name -ne '' -and $body -cmatch 'model_of_session\(session\)') { $out += $name }
      $name = ($line -replace '^.*fn ', '') -replace '\(.*', ''
      $body = ''
      continue
    }
    if ($name -ne '') { $body += "`n" + $line }
  }
  if ($name -ne '' -and $body -cmatch 'model_of_session\(session\)') { $out += $name }
  $out
}

$machineSwitchMissing = @()

$apiText = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/api.mbt'), $enc)
if (-not $apiText.Contains('app.get("/api/models"')) {
  $machineSwitchMissing += 'the-machines-are-not-listed'
}
if (-not $apiText.Contains('app.put("/api/model"')) {
  $machineSwitchMissing += 'the-machine-is-not-changed'
}
if (-not $apiText.Contains('install_model(machine, path)')) {
  $machineSwitchMissing += 'the-change-does-not-install-the-machine'
}
if (-not $apiText.Contains('"error": "unreadable_model"')) {
  $machineSwitchMissing += 'the-change-does-not-refuse-what-it-cannot-read'
}

$sessionColumns = Get-SessionInsertColumns
if ($null -eq $sessionColumns) {
  $machineSwitchMissing += 'the-session-row-could-not-be-read'
} elseif (-not ($sessionColumns -contains 'model')) {
  $machineSwitchMissing += 'the-session-row-does-not-carry-the-machine'
}

$sessionMachineReads = @(Get-SessionMachineReads)
foreach ($reader in @('export_json', 'export_markdown', 'session_state_json')) {
  if (-not ($sessionMachineReads -contains $reader)) {
    $machineSwitchMissing += "the-$reader-is-not-read-through-its-own-machine"
  }
}

# The document's own words.  The README is wrapped, so it is read as one line
# before it is searched: a sentence that breaks across two lines is still one
# sentence, and a gate that cannot see it is a gate that watches nothing.
$readmeFlat = ($readme -replace "`r`n", ' ') -replace "`n", ' '
$readmeFlat = $readmeFlat -replace "`r", ''
$readmeFlat = [regex]::Replace($readmeFlat, ' {2,}', ' ')
if (-not $readmeFlat.Contains('`PUT /api/model`')) {
  $machineSwitchMissing += 'the-document-does-not-name-the-switch'
}
if (-not [regex]::IsMatch($readmeFlat, '(carries|keeps|holds) the machine it was run on')) {
  $machineSwitchMissing += 'the-document-does-not-say-an-exploration-keeps-its-machine'
}

if ($machineSwitchMissing.Count -gt 0) {
  Write-Output ("  {0,-20} the machine switch does not match the tree; these links are missing: {1}" -f 'Machine switch', ($machineSwitchMissing -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
} else {
  Write-Output ("  ok      {0,-20} {1}" -f 'Machine switch', 'the machine can be changed while the server runs, and every exploration keeps the machine it was run on')
}
# --- the machine has a panel on the page --------------------------------------
#
# The switch is a route, and a route is a thing only a terminal can reach. The
# machine decides what every panel above the page means -- the domains, the
# positions, the slots and the words for them -- so a reader who cannot see
# which machine is running is reading a page whose sentences belong to a
# machine they have not been told about. The panel is the difference between a
# framework and a demonstration of one.
#
# The claim is a CHAIN again, and it has seven links:
#
#   1. the panel is on the page
#   2. it asks for the list, in the reader's language
#   3. the switch goes through one builder, so the button and the request
#      cannot drift apart
#   4. the answer moves the loop with the machine -- the status, the slot
#      vocabulary and the session state all come out of one body
#   5. a refusal is read out of that body, because the status code never
#      reaches the browser
#   6. every class the panel emits has a rule in the stylesheet
#   7. the document names the panel
#
# Link 6 is not decoration. This repository has already shipped a panel whose
# classes had no rules at all: the whole interactive surface rendered as
# unstyled default buttons, and the file's own comment says that is part of why
# "nothing happened" read as a broken page rather than a dead edge. A class the
# view emits and the stylesheet does not know is a defect the tests cannot see,
# because there is no test that draws a page.
#
# The missing links are printed as a SET, not as a count, and the set of
# unstyled classes is printed by name for the same reason: "one class is
# unstyled" does not tell a reader which one.

# The body of the arm that answers a switch.
#
# The walk is ARM-SCOPED on purpose. A rule that only asked whether the name
# `decode_loop_status` appeared anywhere in the file would go on saying that
# the answer moves the loop after the arm had been changed to leave it behind.
function Get-MachineSwitchAnswer {
  $out = @()
  $lines = [System.IO.File]::ReadAllLines((Join-Path $PWD 'frontend/app.mbt'), $enc)
  $inside = $false
  foreach ($line in $lines) {
    if ($line -cmatch 'MachineSwitched\(Ok\(json\)\)') { $inside = $true; continue }
    if ($inside -and $line -cmatch 'MachineSwitched\(Err') { $inside = $false }
    if ($inside) { $out += $line }
  }
  ($out -join "`n")
}

# The classes the machine panel emits.
#
# Every `maked-machine` token in the view, wherever it sits: a class is written
# after `class="`, and the two marks the list can carry are written as string
# literals of their own, so a walk that only looked after `class="` would miss
# the marks and the button.
function Get-MachinePanelClasses {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'frontend/views.mbt'), $enc)
  $out = [regex]::Matches($text, 'maked-machine[a-z-]*') | ForEach-Object { $_.Value }
  @($out | Sort-Object -Unique)
}

# The classes the stylesheet gives a rule to.
function Get-MachinePanelStyles {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'frontend/dist/styles.css'), $enc)
  $out = @()
  foreach ($line in ($text -split "`n")) {
    $m = [regex]::Match($line, '^\.(maked-machine[a-z-]*)')
    if ($m.Success) { $out += $m.Groups[1].Value }
  }
  @($out | Sort-Object -Unique)
}

$machinePanelMissing = @()

$appText = [System.IO.File]::ReadAllText((Join-Path $PWD 'frontend/app.mbt'), $enc)
if (-not $appText.Contains('machine_view(emit, model)')) {
  $machinePanelMissing += 'the-panel-is-not-on-the-page'
}
if (-not $appText.Contains('machines_request(model.lang)')) {
  $machinePanelMissing += 'the-panel-does-not-ask-for-the-list-in-the-readers-language'
}
if (-not $appText.Contains('machine_switch_request(path)')) {
  $machinePanelMissing += 'the-switch-does-not-go-through-one-builder'
}

$machineSwitchAnswer = Get-MachineSwitchAnswer
foreach ($link in @(
  'decode_loop_status(json):the-answer-does-not-move-the-loop',
  'decode_slots(json):the-answer-does-not-carry-the-slot-vocabulary',
  'session_state_of(json):the-answer-does-not-carry-the-session-state',
  'decode_error_reason(json):the-refusal-is-not-read-from-the-body')) {
  $parts = $link.Split(':')
  if (-not $machineSwitchAnswer.Contains($parts[0])) {
    $machinePanelMissing += $parts[1]
  }
}

$panelClasses = @(Get-MachinePanelClasses)
$panelStyles = @(Get-MachinePanelStyles)
$unstyled = @()
if ($panelClasses.Count -eq 0) {
  $machinePanelMissing += 'the-machine-panel-could-not-be-read'
} elseif ($panelStyles.Count -eq 0) {
  $machinePanelMissing += 'no-machine-class-has-a-rule'
} else {
  foreach ($class_name in $panelClasses) {
    if (-not ($panelStyles -ccontains $class_name)) { $unstyled += $class_name }
  }
}

if (-not $readme.Contains('machine panel')) {
  $machinePanelMissing += 'the-document-does-not-name-the-panel'
}

if ($unstyled.Count -gt 0) {
  Write-Output ("  {0,-20} the machine panel draws classes the stylesheet has no rule for: {1}" -f 'Machine panel', ($unstyled -join ','))
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($machinePanelMissing.Count -gt 0) {
  Write-Output ("  {0,-20} the machine panel does not match the tree; these links are missing: {1}" -f 'Machine panel', ($machinePanelMissing -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
} else {
  Write-Output ("  ok      {0,-20} {1}" -f 'Machine panel', 'the page offers the machines on offer, switches to one in a single hop, and every class it draws has a rule')
}
# --- the classes a view draws, against the rules the stylesheet gives them ------
#
# The machine panel's own rule is a special case of this one, and it is the
# reason to write the general case down: the panel's classes had rules, while
# the buttons it draws did not, so the switch it offers rendered as the
# browser's default button. The stylesheet itself carries a paragraph about the
# same failure for the loop panel -- whole panels of classes with no rule at
# all -- and every panel added since was in exactly that state: the causal
# estimate, the collective, the corpus editor, the mapping table, the research
# list, and the button each of them asks the reader to press.
#
# No test draws a page, so no test can see a rule that is not there. The gate
# derives the set twice -- once from the views, once from the stylesheet -- and
# prints the difference by name, because "one class is unstyled" does not tell
# a reader which class.
#
# An id is not a class, and the label that points at an id is not a class
# either, so both are removed before the views are read: the form fields would
# otherwise be demanded to carry class rules they do not need.
function Get-ViewClasses {
  $out = @()
  foreach ($file in (Get-ChildItem -Path (Join-Path $PWD 'frontend') -Filter '*.mbt' -File)) {
    if ($file.Name -like '*_test.mbt') { continue }
    $text = [System.IO.File]::ReadAllText($file.FullName, $enc)
    $text = $text -replace 'id="[^"]*"', ''
    $text = $text -replace 'for_="[^"]*"', ''
    foreach ($m in [regex]::Matches($text, 'maked-[A-Za-z0-9_-]+')) { $out += $m.Value }
  }
  Sort-Set $out
}

# The classes the stylesheet gives a rule to. Its comments are removed first: a
# class named in a comment is a class nobody styled, and this file's own
# comments name plenty of them.
function Get-ViewStyles {
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'frontend/dist/styles.css'), $enc)
  $text = [regex]::Replace($text, '(?s)/\*.*?\*/', '')
  $out = @()
  foreach ($m in [regex]::Matches($text, '\.(maked-[A-Za-z0-9_-]+)')) { $out += $m.Groups[1].Value }
  Sort-Set $out
}

$viewClasses = @(Get-ViewClasses)
$viewStyles = @(Get-ViewStyles)
$viewUnstyled = @()
$viewMissing = @()

if ($viewClasses.Count -eq 0) {
  $viewMissing += 'the-views-could-not-be-read'
} elseif ($viewStyles.Count -eq 0) {
  $viewMissing += 'the-stylesheet-could-not-be-read'
} else {
  foreach ($class_name in $viewClasses) {
    if ($viewStyles -ccontains $class_name) { continue }
    # A name ending in a dash is a prefix the view completes with a value it
    # computes, so the stylesheet has to carry some rule whose selector starts
    # with it rather than that exact name.
    if ($class_name.EndsWith('-')) {
      $prefixed = $false
      foreach ($s in $viewStyles) {
        if ($s.StartsWith($class_name, [System.StringComparison]::Ordinal)) { $prefixed = $true; break }
      }
      if ($prefixed) { continue }
    }
    $viewUnstyled += $class_name
  }
}

if (-not $readme.Contains('has a rule in the stylesheet')) {
  $viewMissing += 'the-document-does-not-state-the-invariant'
}

if ($viewUnstyled.Count -gt 0) {
  Write-Output ("  {0,-20} the views draw classes the stylesheet has no rule for: {1}" -f 'View styles', ($viewUnstyled -join ','))
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($viewMissing.Count -gt 0) {
  Write-Output ("  {0,-20} the views against the stylesheet cannot be read: {1}" -f 'View styles', ($viewMissing -join ' '))
  Write-Output "*** FAIL ***"
  $failures++
} else {
  Write-Output ("  ok      {0,-20} {1} classes, every one with a rule" -f 'View styles', $viewClasses.Count)
}
# --- the ring's letters --------------------------------------------------------
#
# The ring has a letter for each domain -- M for Model, D for Data -- and the
# logo draws them, clockwise from the top. The backend defines them, the
# logo draws them, and the README states the order. Three places, one fact,
# and nothing compared them: a "tidying" that swapped two letters in the
# logo still renders five evenly spaced nodes that merely look wrong, and
# the document stays true of a ring that no longer exists.
#
# The letters are the third field of the ring's tuples, in the order the
# tuples are written, and the logo's nodes are the same letters in the same
# order. The document's sequence is found by its own shape -- the tree's
# letters, separated by things that are not letters -- so the domain NAMES
# ("Model -> Data -> Experience") are not read as the sequence, and a ring
# whose letters change makes the document's old sequence stop matching
# rather than being compared against the wrong thing.

function Get-CodeRingLetters {
  $out = @()
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/pages.mbt'), $enc)
  foreach ($m in [regex]::Matches($text, '\("[a-z]+", "[^"]+", "([A-Z])"')) {
    $out += $m.Groups[1].Value
  }
  ($out -join ' ')
}

function Get-LogoRingLetters {
  $out = @()
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'frontend/logo.mbt'), $enc)
  foreach ($m in [regex]::Matches($text, '\("([A-Z])", "#[0-9a-fA-F]+"')) {
    $out += $m.Groups[1].Value
  }
  ($out -join ' ')
}

# The pattern the document's sequence is found by, built from the tree's
# letters: each letter, separated by things that are not letters.
function Get-RingLetterPattern($letters) {
  $parts = @($letters -split ' ' | Where-Object { $_ -ne '' })
  if ($parts.Count -eq 0) { return '' }
  if ($parts.Count -eq 1) { return $parts[0] }
  $parts[0] + '[^A-Za-z0-9]+' + ([string]::Join('[^A-Za-z0-9]+', $parts[1..($parts.Count - 1)]))
}

# The sequences the document states, one per line.
function Get-DocRingLetters {
  $pattern = Get-RingLetterPattern (Get-CodeRingLetters)
  if ($pattern -eq '') { return @() }
  $text = $readme -replace "`n", ' '
  $text = $text -replace ' +', ' '
  $out = @()
  foreach ($m in [regex]::Matches($text, $pattern)) {
    $seq = @()
    foreach ($c in [regex]::Matches($m.Value, '[A-Z]')) { $seq += $c.Value }
    $out += ($seq -join ' ')
  }
  Sort-Set $out
}

$codeRingLetters = Get-CodeRingLetters
$logoRingLetters = Get-LogoRingLetters
$docRingLetters = @(Get-DocRingLetters)
$docRingCount = @($docRingLetters | Where-Object { $_ -ne '' }).Count
$docRingFirst = ''
if ($docRingCount -gt 0) { $docRingFirst = $docRingLetters[0] }

if ($codeRingLetters -eq '') {
  Write-Output ("  {0,-20} no letter could be derived from the ring" -f 'Ring letters')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($codeRingLetters -cne $logoRingLetters) {
  Write-Output ("  {0,-20} the tree says [{1}], the logo draws [{2}]" -f 'Ring letters', $codeRingLetters, $logoRingLetters)
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($docRingCount -eq 0) {
  Write-Output ("  {0,-20} the document does not state the ring" -f 'Ring letters')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($docRingCount -gt 1) {
  Write-Output ("  {0,-20} the document states the ring more than once, and the statements differ" -f 'Ring letters')
  Write-Output "*** FAIL ***"
  $failures++
} elseif ($codeRingLetters -cne $docRingFirst) {
  Write-Output ("  {0,-20} the tree says [{1}], the document says [{2}]" -f 'Ring letters', $codeRingLetters, $docRingFirst)
  Write-Output "*** FAIL ***"
  $failures++
} else {
  Write-Output ("  ok      {0,-20} {1}" -f 'Ring letters', $codeRingLetters)
}
# --- the letters a record may carry --------------------------------------------
#
# The ring has five letters, and the tree says which of them a record may carry
# in three places besides the ring itself: the list the server advertises, the
# set the server accepts, and the list the client falls back to. The README
# calls them "the ring's own letters", so each of them has to be the ring's.
#
# The gate "Ring letters" holds the ring to the logo and to the document. It
# does not hold the copies that decide what a record may carry: the "Entry
# record" gate asks only whether the document's example domain is a member of
# the server's list. A server that took a letter the ring does not have -- or
# refused one the ring has -- would have kept every gate green.
#
# The measurement that found the gap: one letter of the server's list, of the
# server's accepted set and of the client's fallback was each changed to a
# letter that is not the ring's, and all four gate suites went on saying that
# every claim in the documents matches the tree.
#
# The comparison is by MEMBERSHIP and not by order: the ring's order is the
# order the logo draws, and which letter a record may carry does not depend on
# where the letter sits in the ring.

# The letters the server accepts: the value of each arm of normalise_domain.
function Get-AcceptedDomains {
  $out = @()
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'backend/entries.mbt'), $enc)
  $inside = $false
  foreach ($line in ($text -split "`r?`n")) {
    if ($line -match '^fn normalise_domain\(') { $inside = $true; continue }
    if ($inside -and $line -match '^\}') { $inside = $false }
    if ($inside) {
      foreach ($m in [regex]::Matches($line, '=>[ ]*"(?<d>[A-Z])"')) {
        $out += $m.Groups['d'].Value
      }
    }
  }
  Sort-Set $out
}

# The letters the client falls back to when the server sends no list.
function Get-ClientDomains {
  $out = @()
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'frontend/entries.mbt'), $enc)
  $inside = $false
  foreach ($line in ($text -split "`r?`n")) {
    if ($line -match '^pub fn default_entry_domains\(\)') { $inside = $true; continue }
    if ($inside -and $line -match '^\}') { $inside = $false }
    if ($inside) {
      foreach ($m in [regex]::Matches($line, '"(?<d>[A-Z])"')) {
        $out += $m.Groups['d'].Value
      }
    }
  }
  Sort-Set $out
}

# The ring's letters as a set: the ring is an order, and what a record may
# carry is a membership.
function Get-RingLetterSet($letters) {
  $out = @()
  foreach ($one in ($letters -split ' ')) {
    if ($one -cmatch '^[A-Z]$') { $out += $one }
  }
  Sort-Set $out
}

$ringLetterSet = @(Get-RingLetterSet $codeRingLetters)
$codeAcceptedDomains = @(Get-AcceptedDomains)
$codeClientDomains = @(Get-ClientDomains)

$domainLettersWhere = @(
  'backend/entries.mbt entry_domains',
  'backend/entries.mbt normalise_domain',
  'frontend/entries.mbt default_entry_domains'
)
# The comma is the operator that keeps a set a set: without it, the letters
# would be added to the list one letter at a time.
$domainLettersSets = @()
$domainLettersSets += ,$codeEntryDomains
$domainLettersSets += ,$codeAcceptedDomains
$domainLettersSets += ,$codeClientDomains

$domainLettersBad = $false
if ($ringLetterSet.Count -eq 0) {
  Write-Output ("  {0,-20} no letter could be derived from the ring" -f 'Domain letters')
  Write-Output "*** FAIL ***"
  $failures++
  $domainLettersBad = $true
} else {
  for ($i = 0; $i -lt $domainLettersWhere.Count; $i++) {
    $whereOne = $domainLettersWhere[$i]
    $setOne = @($domainLettersSets[$i])
    if ($setOne.Count -eq 0) {
      Write-Output ("  {0,-20} no letter could be derived from {1}" -f 'Domain letters', $whereOne)
      Write-Output "*** FAIL ***"
      $failures++
      $domainLettersBad = $true
    } elseif (-not (Test-SameMembers $ringLetterSet $setOne)) {
      Write-Output ("  {0,-20} {1} says [{2}], the ring says [{3}]" -f 'Domain letters', $whereOne, ($setOne -join ' '), ($ringLetterSet -join ' '))
      Write-Output "*** FAIL ***"
      $failures++
      $domainLettersBad = $true
    }
  }
}
if (-not $domainLettersBad) {
  Write-Output ("  ok      {0,-20} {1}" -f 'Domain letters', $codeRingLetters)
}
# --- the collective's numbers ------------------------------------------------
#
# The collective is pyroduct's, but the words for it are a file in this
# repository: research/society.yaml names the thirteen positions, the eight
# phases and the eighteen triggers. The README states those numbers in three
# places -- the row of the three layers, the feature bullet, and the
# sentence about the vocabulary -- and every one of them has to be the
# file's.
#
# Each number is found in the sentence that states it, and not by the noun
# alone: "34 positions" is the subject machine's, and the collective's are
# thirteen. A pattern that looked for the noun would have caught the wrong
# number and called it right.
#
# The number of transitions is the machine's and not the file's, so that one
# is checked where the machine is: by the integration suite, which has the
# collective the server served.

# The entries in each section of the vocabulary. The carriage returns go
# first: a file edited on Windows is the same file, and a gate that reads it
# differently depending on the line endings is a gate that lies.
function Get-CollectiveCounts {
  $out = @{}
  $section = ''
  $text = [System.IO.File]::ReadAllText((Join-Path $PWD 'research/society.yaml'), $enc)
  foreach ($line in (($text -replace "`r", '') -split "`n")) {
    if ($line -match '^([a-z_]+):[ \t]*$') {
      $section = $Matches[1]
      if (-not $out.ContainsKey($section)) { $out[$section] = 0 }
      continue
    }
    if ($section -ne '' -and $line -match '^[ \t]*- id:') { $out[$section]++ }
  }
  $out
}

# The document with its line breaks flattened. A sentence the editor wrapped
# is still one sentence to a matcher, and the two twins have to be looking at
# the same sentence -- so both of them flatten it the same way.
$readmeFlat = $readme -replace "`n", ' '

# One of the collective's numbers: the count the vocabulary file has, and the
# sentences that state it. Every sentence has to state the file's number, and
# every sentence has to be there at all -- a sentence that is gone is a number
# that nothing checks any more.
#
# A sentence is named by where it is, and its pattern is the words around the
# number rather than the noun itself. The gap between the words and the number
# is anything that is not a digit: the multiplication sign in the row and the
# line break in the bullet are both gaps, and a matcher that understood only
# one byte of a sign would miss the sentence and call it unstated.
function Test-CollectiveClaim($label, $expected, $sentences) {
  $problems = @()
  $places = 0
  foreach ($sentence in $sentences) {
    $parts = [regex]::Split($sentence, '\|')
    $where = $parts[0]
    $pattern = $parts[1]
    $matches = @([regex]::Matches($readmeFlat, $pattern))
    if ($matches.Count -eq 0) {
      $problems += "the document does not state it in $where"
    } elseif ($matches.Count -gt 1) {
      $problems += "the document states it more than once in $where"
    } else {
      $number = $matches[0].Groups[1].Value
      if ("$number" -ne "$expected") {
        $problems += "the tree has $expected, the document says $number in $where"
      }
    }
    $places++
  }
  if ($problems.Count -gt 0) {
    foreach ($problem in $problems) {
      Write-Output ("  {0,-20} {1}: {2}" -f 'Collective', $label, $problem)
      Write-Output "*** FAIL ***"
      $script:failures++
    }
    return
  }
  $unit = 'sentences'
  if ($places -eq 1) { $unit = 'sentence' }
  Write-Output ("  ok      {0,-20} {1}: {2} (stated in {3} {4})" -f 'Collective', $label, $expected, $places, $unit)
}

$collectiveCounts = Get-CollectiveCounts

Test-CollectiveClaim 'Positions' (Get-CountOrZero $collectiveCounts 'positions') @(
  'the row of the three layers|communicative whole[^0-9]+([0-9]+) positions',
  'the feature bullet|Society layer, with its ([0-9]+) positions,',
  'the vocabulary sentence|collective.s ([0-9]+) positions,'
)

Test-CollectiveClaim 'Phases' (Get-CountOrZero $collectiveCounts 'phases') @(
  'the row of the three layers|communicative whole[^0-9]+[0-9]+ positions[^0-9]+([0-9]+) phases',
  'the feature bullet|Society layer, with its [0-9]+ positions,[^0-9]+[0-9]+ transitions and ([0-9]+)[^0-9]+phases',
  'the vocabulary sentence|collective.s [0-9]+ positions, ([0-9]+) phases'
)

Test-CollectiveClaim 'Triggers' (Get-CountOrZero $collectiveCounts 'triggers') @(
  'the vocabulary sentence|collective.s [0-9]+ positions, [0-9]+ phases and ([0-9]+) triggers'
)

Write-Output ""
if ($failures -gt 0) {
  Write-Output ("{0} claim(s) in README.md do not match the tree." -f $failures)
  Write-Output "*** FAIL ***"
  Write-Output ""
  Write-Output "The document states a claim and the tree has another. Fix the document,"
  Write-Output "or fix the tree -- but make the two agree before saying anything about"
  Write-Output "either of them."
  exit 1
}
Write-Output "Every claim in README.md matches the tree."
exit 0
