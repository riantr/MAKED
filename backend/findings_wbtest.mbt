///| The findings and the entries they become, tested.
///
/// Two things can be wrong here and they are not the same thing: the reader
/// can read a report wrong (a report that names no site, a class that is
/// lost), and the writer can write an entry wrong (a field the reader will
/// not find, a ruling that is read back as the older one). Each of those is
/// a test below.

///|
/// A policy for the tests to judge with.
fn a_policy() -> Analyser {
  {
    analyser: "moonbit_BurpSuiteProfessional",
    version: "1.0.0",
    rules: [
      { rule: "MB002", directory: "cmd/burp", verdict: "false positive", },
    ],
    false_positive_verdict: "false positive",
    low_confidence_word: "low",
    path: "",
  }
}

///|
/// The report the round wrote, as a document.
fn a_report() -> Document {
  document_from_text(
    "C:/reports/0009__moonbit_BurpSuiteProfessional__MB002__cmd_burp_config.mbt__44.md",
    "# moonbit_BurpSuiteProfessional MB002 cmd/burp/config.mbt:44\n" +
    "\n" +
    "TREE: moonbit_BurpSuiteProfessional\n" +
    "RULE: MB002\n" +
    "PATH: cmd/burp/config.mbt\n" +
    "LINE: 44\n" +
    "COLUMN: 26\n" +
    "CONFIDENCE: high\n" +
    "CLASS: product\n" +
    "VERDICT: false positive\n" +
    "SLOT: act\n" +
    "\n" +
    "the path is the operator's own --config flag\n" +
    "\n" +
    "The round read this site's code and judged the scanner's verdict wrong here.",
  )
}

///|
/// The finding of the sample report, built the way the reader builds it.
fn a_finding() -> RoundFinding {
  {
    reported: {
      site: {
        tree: "moonbit_BurpSuiteProfessional",
        path: "cmd/burp/config.mbt",
        line: 44,
      },
      rule: "MB002",
      column: 26,
      confidence: "high",
      verdict: "false positive",
      slot: "act",
      document_id: "C:/reports/0009__moonbit_BurpSuiteProfessional__MB002__cmd_burp_config.mbt__44.md",
    },
    class: "product",
    prose: "the path is the operator's own --config flag",
  }
}

///|
/// A report is a finding, and it carries the round's own class and words.
test "a report is a finding with the round's class and its own words" {
  match round_finding_of(a_report()) {
    None => fail("a report that names a site is a finding")
    Some(finding) => {
      assert_eq(finding.reported.site.tree, "moonbit_BurpSuiteProfessional")
      assert_eq(finding.reported.site.path, "cmd/burp/config.mbt")
      assert_eq(finding.reported.site.line, 44)
      assert_eq(finding.reported.rule, "MB002")
      assert_eq(finding.reported.confidence, "high")
      assert_eq(finding.reported.verdict, "false positive")
      assert_eq(finding.reported.slot, "act")
      assert_eq(finding.class, "product")
    }
  }
}

///|
/// The prose is what the report says after its front matter: the reason and
/// the sentence that closes it, and neither the heading nor the fields.
///
/// The fields are written again, in the entry's own order, so keeping the
/// report's copy would say the same thing twice in two orders.
test "the prose is what the report says after its front matter" {
  match round_finding_of(a_report()) {
    None => fail("a report that names a site is a finding")
    Some(finding) => {
      assert_true(
        finding.prose.contains("the path is the operator's own --config flag"),
      )
      assert_true(
        finding.prose.contains("judged the scanner's verdict wrong here"),
      )
      assert_false(finding.prose.contains("TREE:"))
      assert_false(finding.prose.contains("VERDICT:"))
      assert_false(finding.prose.contains("# moonbit"))
    }
  }
}

///|
/// A report that names no site is not a finding: it is a measurement, a
/// statement about the round rather than about a line of code.
test "a report that names no site is not a finding" {
  let document = document_from_text(
    "C:/reports/0017__measurement-blind-spot.md.md",
    "# measurement: the blind spot\n" +
    "\n" +
    "CLASS: measurement\n" +
    "\n" +
    "The round did not measure this.",
  )
  assert_eq(round_finding_of(document), None)
}

///|
/// The entry carries the round's front matter and the policy's own lines.
test "the entry carries the round's front matter and the policy's verdict" {
  let policy = a_policy()
  let body = finding_body(a_finding(), policy, "false positive")
  assert_true(body.has_prefix("TREE: moonbit_BurpSuiteProfessional"))
  assert_true(body.contains("RULE: MB002"))
  assert_true(body.contains("PATH: cmd/burp/config.mbt"))
  assert_true(body.contains("LINE: 44"))
  assert_true(body.contains("COLUMN: 26"))
  assert_true(body.contains("CONFIDENCE: high"))
  assert_true(body.contains("CLASS: product"))
  assert_true(body.contains("VERDICT: false positive"))
  assert_true(body.contains("SLOT: act"))
  // The policy's own lines: which policy judged it, at which version, what
  // it said, and the words the measurement counts by.
  assert_true(body.contains("POLICY: moonbit_BurpSuiteProfessional"))
  assert_true(body.contains("POLICY_VERSION: 1.0.0"))
  assert_true(body.contains("POLICY_VERDICT: false positive"))
  assert_true(body.contains("FALSE_POSITIVE_WORD: false positive"))
  assert_true(body.contains("LOW_CONFIDENCE_WORD: low"))
}

///|
/// The reader finds every field the entry carries.
///
/// The reader looks at the HEAD of a document and no further, so a field
/// that falls outside that window is a field the measurement cannot see.
test "the reader finds every field the entry carries" {
  let policy = a_policy()
  let body = finding_body(a_finding(), policy, "false positive")
  for key in round_front_matter_keys() {
    if duel_field(body, key) is None {
      fail("the entry carries no " + key)
    }
  }
  for key in entry_front_matter_keys() {
    if key == "RULING" {
      continue
    }
    if duel_field(body, key) is None {
      fail("the entry carries no " + key)
    }
  }
}

///|
/// The entry's front matter fits in the window the reader reads, with room
/// for the ruling that goes at the head of it.
test "the entry's front matter fits in the window the reader reads" {
  let policy = a_policy()
  let body = finding_body(a_finding(), policy, "false positive")
  let mut lines = 0
  for raw in body.split("\n") {
    let line = raw.trim().to_owned()
    if line == "" {
      break
    }
    lines += 1
  }
  assert_true(lines + 1 <= FRONT_MATTER_LINES)
}

///|
/// The title of an entry is the site: the thing a reader can go and look at.
test "the title of an entry is the site" {
  assert_eq(
    finding_title(a_finding()),
    "moonbit_BurpSuiteProfessional cmd/burp/config.mbt:44",
  )
}

///|
/// The ruling is read back from the head of the body, and a second ruling
/// replaces the first rather than sitting beside it.
test "the ruling is written at the head and read back from there" {
  let policy = a_policy()
  let body = finding_body(a_finding(), policy, "false positive")
  // Nothing has been ruled yet.
  assert_eq(ruling_of(body), None)
  let ruled = with_ruling(body, "false positive")
  assert_true(ruled.has_prefix("RULING: false positive"))
  assert_eq(ruling_of(ruled), Some("false positive"))
  // And the round's own verdict is still there, to be compared with the
  // ruling rather than replaced by it.
  assert_eq(duel_field(ruled, "VERDICT"), Some("false positive"))
  assert_eq(duel_field(ruled, "CLASS"), Some("product"))
  // A second ruling replaces the first: two rulings in one body would leave
  // the reader reading the older one, which is the opposite of what a
  // second adjudication is for.
  let again = with_ruling(ruled, "true positive")
  assert_eq(ruling_of(again), Some("true positive"))
  assert_false(again.contains("RULING: false positive"))
}

///|
/// The key is the site, the rule and the policy that judged it -- and the
/// entry is found by the key it was written with, not by a second
/// definition of what makes two findings the same one.
test "the key of a finding is the key of the entry it was written as" {
  let policy = a_policy()
  let body = finding_body(a_finding(), policy, "false positive")
  assert_eq(finding_key(a_finding(), policy), entry_key(body))
  assert_eq(
    entry_key(body),
    "moonbit_BurpSuiteProfessional|cmd/burp/config.mbt|44|MB002|moonbit_BurpSuiteProfessional",
  )
}

///|
/// Another policy makes another claim about the same site, and the two
/// claims are two entries.
test "another policy makes another claim about the same site" {
  let policy = a_policy()
  let other = {
    analyser: "another_analyser",
    version: "1.0.0",
    rules: [],
    false_positive_verdict: "false positive",
    low_confidence_word: "low",
    path: "",
  }
  assert_true(
    finding_key(a_finding(), other) != finding_key(a_finding(), policy),
  )
}
