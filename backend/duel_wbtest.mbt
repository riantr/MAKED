///| duel whitebox tests.
///
/// The duel is a join over two sets of reports, and the join has three
/// ways to be wrong that a reader would never see: a report that is read
/// as a finding when it is a measurement, a field read from the prose
/// instead of the head, and an answer whose order depends on the order the
/// documents were read in. Each of those is a test below.

///|
/// A report document, written the way a scanner's report is written.
fn duel_report(
  tree : String,
  rule : String,
  path : String,
  line : Int32,
  verdict : String,
) -> Document {
  let text = "# " +
    tree +
    " " +
    rule +
    " " +
    path +
    ":" +
    line.to_string() +
    "\n\nTREE: " +
    tree +
    "\nRULE: " +
    rule +
    "\nPATH: " +
    path +
    "\nLINE: " +
    line.to_string() +
    "\nCOLUMN: 8\nCONFIDENCE: high\nCLASS: other\nVERDICT: " +
    verdict +
    "\nSLOT: hold\n\nThe round read this site's code and judged it."
  document_from_text("C:/reports/" + tree + "/" + path, text)
}

///|
/// A measurement document: about the round, not about a line of code.
fn duel_measurement(text : String) -> Document {
  document_from_text("C:/reports/0001__measurement-corpus-sweep.md.md", text)
}

///|
/// A finding is read out of a report's front matter.
test "the duel reads the site out of a report's front matter" {
  let document = duel_report(
    "moonbit_AddressSanitizer", "MB008", "native/bridge.mbt", 22, "by design",
  )
  match duel_finding_of(document) {
    Some(finding) => {
      assert_eq(finding.site.tree, "moonbit_AddressSanitizer")
      assert_eq(finding.site.path, "native/bridge.mbt")
      assert_eq(finding.site.line, 22)
      assert_eq(finding.rule, "MB008")
      assert_eq(finding.column, 8)
      assert_eq(finding.confidence, "high")
      assert_eq(finding.verdict, "by design")
      assert_eq(finding.slot, "hold")
    }
    None => fail("a report with a front matter is a finding")
  }
}

///|
/// A measurement names no site, so it is not a finding.
test "the duel does not read a measurement as a finding" {
  let document = duel_measurement(
    "# The sweep over the corpus\n\nCLASS: measurement\nSLOT: occasion\n\n159 findings over 70 trees.",
  )
  assert_true(duel_finding_of(document) is None)
}

///|
/// A report missing its path is not a finding either.
test "the duel does not read a report without a path as a finding" {
  let document = document_from_text(
    "C:/reports/partial.md", "# A report\n\nTREE: moonbit_Checkmarx\nRULE: MB002\nLINE: 7\n",
  )
  assert_true(duel_finding_of(document) is None)
}

///|
/// The front matter is read from the head, so a prose line that looks like
/// a field does not win over the real one.
test "the duel reads a field from the head, not from the prose" {
  let text = "# A report\n\nTREE: moonbit_Checkmarx\nPATH: app.mbt\nLINE: 7\n\nThe prose says\nTREE: something else\n"
  let document = document_from_text("C:/reports/prose.md", text)
  match duel_finding_of(document) {
    Some(finding) => assert_eq(finding.site.tree, "moonbit_Checkmarx")
    None => fail("a report with a front matter is a finding")
  }
}

///|
/// And a field that is ONLY in the prose is not a field at all.
///
/// The front matter is a contract at the head of the document: a document
/// that mentions a field's name twenty-five lines down is a document whose
/// reading mentions a field, not a report about a site. Without the limit
/// on how far the head reaches, such a document would become a finding.
test "a field that is only in the prose is not a field" {
  let mut text = "# A reading, not a report\n\n"
  for i in 0..<25 {
    text = text + "line " + i.to_string() + "\n"
  }
  text = text + "TREE: moonbit_Checkmarx\nPATH: app.mbt\nLINE: 7\n"
  let document = document_from_text("C:/reports/deep.md", text)
  assert_true(duel_finding_of(document) is None)
}

///|
/// Two sides that agree about a site produce no disagreement.
test "two sides that agree produce no disagreement" {
  let left = duel_findings_of([
    duel_report("t", "R1", "a.mbt", 3, "true positive"),
  ])
  let right = duel_findings_of([
    duel_report("t", "R2", "a.mbt", 3, "true positive"),
  ])
  let result = duel(left, right)
  assert_eq(result.disagreements.length(), 0)
  assert_eq(result.shared_sites, 1)
  assert_eq(result.agreements, 1)
}

///|
/// The rule ids do not have to match: the site is the key.
test "two sides that agree about the site agree even when the rules differ" {
  let left = duel_findings_of([
    duel_report("t", "R1", "a.mbt", 3, "true positive"),
  ])
  let right = duel_findings_of([
    duel_report("t", "R9", "a.mbt", 3, "true positive"),
  ])
  let result = duel(left, right)
  assert_eq(result.disagreements.length(), 0)
  assert_eq(result.agreements, 1)
}

///|
/// Two sides that report the same site and judge it differently disagree.
test "two sides that judge the same site differently disagree" {
  let left = duel_findings_of([
    duel_report("t", "R1", "a.mbt", 3, "true positive"),
  ])
  let right = duel_findings_of([
    duel_report("t", "R2", "a.mbt", 3, "false positive"),
  ])
  let result = duel(left, right)
  assert_eq(result.disagreements.length(), 1)
  assert_eq(result.disagreements[0].kind, Different)
  assert_eq(result.shared_sites, 1)
  assert_eq(result.agreements, 0)
}

///|
/// A site only one side reported is a site the other side did not see.
test "a site only the left side reported is only_left" {
  let left = duel_findings_of([
    duel_report("t", "R1", "a.mbt", 3, "true positive"),
  ])
  let right = duel_findings_of([])
  let result = duel(left, right)
  assert_eq(result.disagreements.length(), 1)
  assert_eq(result.disagreements[0].kind, OnlyLeft)
  assert_true(result.disagreements[0].right is None)
}

///|
/// And the other way round.
test "a site only the right side reported is only_right" {
  let left = duel_findings_of([])
  let right = duel_findings_of([
    duel_report("t", "R1", "a.mbt", 3, "true positive"),
  ])
  let result = duel(left, right)
  assert_eq(result.disagreements.length(), 1)
  assert_eq(result.disagreements[0].kind, OnlyRight)
  assert_true(result.disagreements[0].left is None)
}

///|
/// The answer does not depend on the order the documents were read in.
test "the duel does not depend on the order the documents were read in" {
  let documents = [
    duel_report("t2", "R1", "b.mbt", 9, "by design"),
    duel_report("t1", "R1", "a.mbt", 4, "true positive"),
    duel_report("t1", "R1", "a.mbt", 1, "true positive"),
  ]
  let forward = duel(duel_findings_of(documents), [])
  let backward = duel(duel_findings_of(documents.rev()), [])
  assert_eq(forward.disagreements.length(), backward.disagreements.length())
  for i in 0..<forward.disagreements.length() {
    assert_eq(forward.disagreements[i].site, backward.disagreements[i].site)
  }
}

///|
/// The disagreements come out in the order a reader walks the trees in.
test "the duel orders the disagreements by tree, path and line" {
  let documents = [
    duel_report("t2", "R1", "a.mbt", 1, "x"),
    duel_report("t1", "R1", "b.mbt", 1, "x"),
    duel_report("t1", "R1", "a.mbt", 9, "x"),
    duel_report("t1", "R1", "a.mbt", 2, "x"),
  ]
  let result = duel(duel_findings_of(documents), [])
  assert_eq(result.disagreements.length(), 4)
  assert_eq(result.disagreements[0].site.tree, "t1")
  assert_eq(result.disagreements[0].site.path, "a.mbt")
  assert_eq(result.disagreements[0].site.line, 2)
  assert_eq(result.disagreements[1].site.line, 9)
  assert_eq(result.disagreements[2].site.path, "b.mbt")
  assert_eq(result.disagreements[3].site.tree, "t2")
}

///|
/// A measurement in the corpus does not become a site.
test "a measurement in the corpus is not a site of the duel" {
  let documents = [
    duel_measurement("# The sweep\n\nCLASS: measurement\nSLOT: occasion\n"),
    duel_report("t", "R1", "a.mbt", 3, "true positive"),
  ]
  let result = duel(duel_findings_of(documents), [])
  assert_eq(result.left_findings, 1)
  assert_eq(result.disagreements.length(), 1)
}

///|
/// A field of a JSON object, read the way the tree reads one.
fn duel_json_field(json : Json, key : String) -> Json? {
  match json {
    Object(fields) => fields.get(key)
    _ => None
  }
}

///|
/// A number field of a JSON object, read the way the tree reads one.
fn duel_json_number(json : Json, key : String) -> Int32 {
  match duel_json_field(json, key) {
    Some(Number(value, ..)) => value.to_int()
    _ => -1
  }
}

///|
/// The answer carries the counts the disagreements came out of.
test "the duel answer carries the counts" {
  let left = duel_findings_of([
    duel_report("t", "R1", "a.mbt", 3, "true positive"),
    duel_report("t", "R1", "b.mbt", 5, "true positive"),
  ])
  let right = duel_findings_of([
    duel_report("t", "R1", "a.mbt", 3, "false positive"),
    duel_report("t", "R2", "c.mbt", 7, "true positive"),
  ])
  let result = duel(left, right)
  let json = result.to_json()
  assert_eq(duel_json_number(json, "left_findings"), 2)
  assert_eq(duel_json_number(json, "right_findings"), 2)
  assert_eq(duel_json_number(json, "shared_sites"), 1)
  assert_eq(duel_json_number(json, "agreements"), 0)
  assert_eq(duel_json_number(json, "only_left"), 1)
  assert_eq(duel_json_number(json, "only_right"), 1)
  assert_eq(duel_json_number(json, "different"), 1)
}

///|
/// A disagreement that has no finding on one side carries nothing there.
test "a one-sided disagreement carries nothing on the other side" {
  let left = duel_findings_of([
    duel_report("t", "R1", "a.mbt", 3, "true positive"),
  ])
  let result = duel(left, [])
  let json = result.to_json()
  let disagreements = match duel_json_field(json, "disagreements") {
    Some(Array(items)) => items
    _ => fail("the answer carries the disagreements")
  }
  match duel_json_field(disagreements[0], "right") {
    Some(Json::Null) => ()
    _ => fail("the right side of a one-sided disagreement is empty")
  }
}

///|
/// A duel with a side that could not be read is refused, and the reason says
/// WHICH side: a reader with nothing to act on cannot act.
test "the duel says which side could not be read" {
  assert_eq(
    duel_side_unreadable_reason("no such folder", "", Lang::english()),
    "the left side of the duel could not be read",
  )
  assert_eq(
    duel_side_unreadable_reason("", "no such folder", Lang::english()),
    "the right side of the duel could not be read",
  )
  assert_eq(
    duel_side_unreadable_reason(
      "no such folder",
      "no such folder",
      Lang::english(),
    ),
    "neither side of the duel could be read",
  )
}

///|
/// The reason is written in the reader's language, like every other sentence
/// the product answers with.
test "and it says it in the reader's language" {
  assert_eq(
    duel_side_unreadable_reason("no such folder", "", Lang::chinese()),
    "对决的左侧读不出来。",
  )
  assert_eq(
    duel_side_unreadable_reason("", "no such folder", Lang::chinese()),
    "对决的右侧读不出来。",
  )
  assert_eq(
    duel_side_unreadable_reason(
      "no such folder",
      "no such folder",
      Lang::chinese(),
    ),
    "对决的两侧都读不出来。",
  )
}

///|
/// A sentence that names a side which was read fine is a false statement, so
/// the case where neither side failed says what is true of it. The route
/// never reaches it -- it refuses only when a side failed -- but a helper
/// that says the wrong thing about a case it is given is a helper whose
/// other sentences cannot be trusted either.
test "and a duel with neither side failed says neither side failed" {
  assert_eq(
    duel_side_unreadable_reason("", "", Lang::english()),
    "no side of the duel could be read",
  )
  assert_eq(
    duel_side_unreadable_reason("", "", Lang::chinese()),
    "对决的两侧都读得出来。",
  )
}
