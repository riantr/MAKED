///| The adjudication and the measurement over it, tested.
///
/// The measurement is the one number the whole flywheel turns on, so each
/// way it can be wrong has a test: a ledger it cannot measure over, a
/// ledger it must refuse, a ledger judged under two vocabularies, and --
/// the one that matters most -- a ledger whose estimate points the wrong
/// way, which is what a treatment and an outcome swapped looks like.

///|
/// An adjudicated finding, as the ledger holds it.
fn ruled(
  confidence : String,
  class : String,
  ruling : String,
) -> AdjudicatedFinding {
  {
    entry_id: 1,
    tree: "moonbit_KuiwanCodeSecurity",
    path: "benchmarks/owasp-subset/vulnerable/vuln-01.js",
    line: 1,
    rule: "JS001",
    confidence,
    class,
    slot: "act",
    ruling,
    policy_analyser: "moonbit_KuiwanCodeSecurity",
    false_positive_word: "false positive",
    low_confidence_word: "low",
  }
}

///|
/// A ledger with a signal in it: inside each class, the low-confidence
/// findings are the ones that were ruled false positives.
///
/// Two classes, so the estimate holds the class constant, and the treatment
/// varies inside each class, so the two groups overlap.
fn a_clear_set() -> Array[AdjudicatedFinding] {
  let findings : Array[AdjudicatedFinding] = []
  for _ in 0..<5 {
    findings.push(ruled("low", "bench", "false positive"))
    findings.push(ruled("high", "bench", "true positive"))
    findings.push(ruled("low", "product", "false positive"))
    findings.push(ruled("high", "product", "true positive"))
  }
  findings
}

///|
/// A ledger too small to estimate over.
fn a_small_set() -> Array[AdjudicatedFinding] {
  let findings : Array[AdjudicatedFinding] = []
  for _ in 0..<4 {
    findings.push(ruled("low", "bench", "false positive"))
    findings.push(ruled("high", "bench", "true positive"))
  }
  findings
}

///|
/// An entry with no ruling is not an adjudicated finding: nobody has
/// judged it yet, and counting it as judged would put a finding with no
/// opinion into a rate about opinions.
test "an entry with no ruling is not an adjudicated finding" {
  let entry = {
    id: 1L,
    domain: "E",
    title: "a finding",
    body: "TREE: a\nPATH: b\nCLASS: product\n",
    created_at: "",
  }
  assert_eq(adjudicated_of(entry), None)
}

///|
/// An entry with a ruling is read back with everything the measurement
/// needs, and the fields mean the same thing in the ledger as they do in
/// the round.
test "an entry with a ruling is read back" {
  let entry = {
    id: 7L,
    domain: "E",
    title: "a finding",
    body: "RULING: false positive\n" +
    "TREE: moonbit_KuiwanCodeSecurity\n" +
    "RULE: JS001\n" +
    "PATH: benchmarks/owasp-subset/vulnerable/vuln-01.js\n" +
    "LINE: 1\n" +
    "COLUMN: 1\n" +
    "CONFIDENCE: low\n" +
    "CLASS: bench\n" +
    "VERDICT: false positive\n" +
    "SLOT: unveil\n" +
    "POLICY: moonbit_KuiwanCodeSecurity\n" +
    "POLICY_VERSION: 1.0.0\n" +
    "POLICY_VERDICT: false positive\n" +
    "FALSE_POSITIVE_WORD: false positive\n" +
    "LOW_CONFIDENCE_WORD: low\n",
    created_at: "",
  }
  match adjudicated_of(entry) {
    None => fail("an entry with a ruling is an adjudicated finding")
    Some(finding) => {
      assert_eq(finding.entry_id, 7L)
      assert_eq(finding.tree, "moonbit_KuiwanCodeSecurity")
      assert_eq(finding.rule, "JS001")
      assert_eq(finding.path, "benchmarks/owasp-subset/vulnerable/vuln-01.js")
      assert_eq(finding.line, 1)
      assert_eq(finding.confidence, "low")
      assert_eq(finding.class, "bench")
      assert_eq(finding.slot, "unveil")
      assert_eq(finding.ruling, "false positive")
      assert_eq(finding.policy_analyser, "moonbit_KuiwanCodeSecurity")
      assert_eq(finding.false_positive_word, "false positive")
      assert_eq(finding.low_confidence_word, "low")
    }
  }
}

///|
/// A ledger with nothing adjudicated is refused, and the refusal says why.
test "a ledger with nothing adjudicated is refused with a reason" {
  match estimate_false_positive_rate([], English) {
    Estimated(_) => fail("an empty ledger cannot be measured over")
    Refused(refusal) => {
      assert_true(refusal.reason.contains("Nothing has been adjudicated"))
      assert_eq(refusal.balance.length(), 0)
    }
  }
}

///|
/// A ledger too small to estimate over is refused, and the refusal says how
/// many there were.
test "a ledger too small to estimate over is refused with a reason" {
  match estimate_false_positive_rate(a_small_set(), English) {
    Estimated(_) => fail("eight findings cannot carry an estimate")
    Refused(refusal) => {
      assert_true(refusal.reason.contains("at least 10"))
      assert_true(refusal.reason.contains("8"))
    }
  }
}

///|
/// A ledger where every finding is treated has no contrast to estimate.
test "a ledger with no contrast is refused with a reason" {
  let findings : Array[AdjudicatedFinding] = []
  for _ in 0..<12 {
    findings.push(ruled("low", "bench", "false positive"))
  }
  match estimate_false_positive_rate(findings, English) {
    Estimated(_) => fail("a ledger with one group has no contrast")
    Refused(refusal) =>
      assert_true(refusal.reason.contains("no contrast to estimate"))
  }
}

///|
/// A ledger where no finding carries the low confidence has no treated
/// group, and so no contrast to estimate.
test "a ledger with no treated finding is refused with a reason" {
  let findings : Array[AdjudicatedFinding] = []
  for _ in 0..<12 {
    findings.push(ruled("high", "bench", "false positive"))
  }
  match estimate_false_positive_rate(findings, English) {
    Estimated(_) => fail("a ledger with no treated finding has no contrast")
    Refused(refusal) => {
      assert_true(refusal.reason.contains("no contrast to estimate"))
      assert_true(refusal.reason.contains("low"))
    }
  }
}

///|
/// A ledger judged under two vocabularies is refused, and the refusal
/// names the analyser that disagrees: a count made by two words is not a
/// count.
test "a ledger judged under two vocabularies is refused with a reason" {
  let findings = a_clear_set()
  findings[3] = {
    entry_id: 2L,
    tree: "moonbit_KuiwanCodeSecurity",
    path: "b",
    line: 1,
    rule: "JS001",
    confidence: "high",
    class: "bench",
    slot: "act",
    ruling: "false positive",
    policy_analyser: "another_analyser",
    false_positive_word: "not a real defect",
    low_confidence_word: "low",
  }
  match estimate_false_positive_rate(findings, English) {
    Estimated(_) => fail("two vocabularies cannot be counted together")
    Refused(refusal) => {
      assert_true(refusal.reason.contains("another_analyser"))
      assert_true(refusal.reason.contains("more than one vocabulary"))
    }
  }
}

///|
/// A ledger whose entries name no word to count by is refused, and the
/// refusal says which word is missing: a rate of zero that came from not
/// knowing what to count is not a rate of zero.
test "a ledger that names no word to count by is refused with a reason" {
  let findings : Array[AdjudicatedFinding] = []
  for finding in a_clear_set() {
    findings.push({
      entry_id: finding.entry_id,
      tree: finding.tree,
      path: finding.path,
      line: finding.line,
      rule: finding.rule,
      confidence: finding.confidence,
      class: finding.class,
      slot: finding.slot,
      ruling: finding.ruling,
      policy_analyser: finding.policy_analyser,
      false_positive_word: "",
      low_confidence_word: finding.low_confidence_word,
    })
  }
  match estimate_false_positive_rate(findings, English) {
    Estimated(_) => fail("a ledger with no word cannot be counted")
    Refused(refusal) =>
      assert_true(refusal.reason.contains("no word for a false positive"))
  }
}

///|
/// The measurement answers the question the flywheel is for, and the
/// estimate points the way the ledger points: the low-confidence findings
/// were the ones ruled false positives.
///
/// An estimate that pointed the other way would be a treatment and an
/// outcome swapped, and it would look like a perfectly good number.
test "the measurement estimates the effect of the confidence band" {
  match estimate_false_positive_rate(a_clear_set(), English) {
    Refused(refusal) =>
      fail("this ledger supports an estimate: " + refusal.reason)
    Estimated(effect) => {
      assert_eq(effect.n_obs, 20)
      assert_eq(effect.n_treated, 10)
      // The controls are the classes, named, and one class is left out as
      // the reference.
      assert_eq(effect.n_features, 1)
      assert_eq(effect.confounders.length(), 1)
      assert_true(effect.confounders[0].contains("class:"))
      // The estimate is positive, and the interval is around it.
      assert_true(effect.theta > 0.5)
      assert_true(effect.se >= 0.0)
      assert_true(effect.ci_lower <= effect.theta)
      assert_true(effect.ci_upper >= effect.theta)
      // The names say what was treated and what was measured, in the words
      // the policy uses.
      assert_eq(effect.treatment, "the round's confidence was low")
      assert_eq(effect.outcome, "the finding was ruled false positive")
      // The groups overlap, and the estimate says so.
      assert_true(effect.overlap.overlaps)
      assert_eq(effect.balance.length(), 1)
    }
  }
}

///|
/// The measurement answers in the language it is asked in, and the words
/// it counts by are the analyser's own -- they are not translated.
test "the measurement speaks the language it is asked in" {
  match estimate_false_positive_rate(a_clear_set(), Chinese) {
    Refused(refusal) =>
      fail("this ledger supports an estimate: " + refusal.reason)
    Estimated(effect) => {
      assert_true(effect.treatment.contains("low"))
      assert_true(effect.outcome.contains("false positive"))
      assert_true(effect.confounders[0].contains("类别"))
    }
  }
}

///|
/// The count of the false positives and the list of them are the same
/// thing: a count that names nothing is a number a reader cannot check.
test "the count of the false positives and the list of them agree" {
  let findings = a_clear_set()
  let rulings = counted_words(findings.map(fn(finding) { finding.ruling }))
  let false_positives = rulings.filter(fn(one) { one.word == "false positive" })
  assert_eq(false_positives.length(), 1)
  let mut counted = 0
  for finding in findings {
    if finding.ruling == "false positive" {
      counted += 1
    }
  }
  assert_eq(counted, false_positives[0].count)
}

///|
/// The words are counted, not just counted up: the reader is told which
/// words there were and how many of each.
test "the words are counted and listed" {
  let findings = a_clear_set()
  let counted = counted_words(findings.map(fn(finding) { finding.ruling }))
  assert_eq(counted.length(), 2)
  assert_eq(counted[0].word, "false positive")
  assert_eq(counted[0].count, 10)
  assert_eq(counted[1].word, "true positive")
  assert_eq(counted[1].count, 10)
}
