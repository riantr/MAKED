///| The analyser machine file and the classifier, tested.
///
/// Two things can be wrong here and they are not the same thing: the policy
/// can say the wrong thing (a rule matched the wrong directory, a verdict
/// was read where there was none), and the classifier can read the policy
/// wrong (a finding the policy covers counted as uncovered, a count that
/// does not add up). Each of those is a test below.

///|
/// A policy with one rule, for the tests to read.
fn analyser_one_rule() -> Analyser {
  {
    analyser: "moonbit_KuiwanCodeSecurity",
    version: "1.0.0",
    rules: [
      {
        rule: "JS001",
        directory: "benchmarks/owasp-subset/safe",
        verdict: "false positive",
      },
    ],
    false_positive_verdict: "false positive",
    low_confidence_word: "low",
    path: "",
  }
}

///|
/// A finding, as the round wrote it down.
fn classified_finding(
  tree : String,
  rule : String,
  path : String,
  line : Int32,
) -> DuelFinding {
  {
    site: { tree, path, line, },
    rule,
    column: 0,
    confidence: "high",
    verdict: "",
    slot: "",
    document_id: "C:/reports/" + tree + "/" + path,
  }
}

///|
/// A directory is a path prefix, and it is matched on the boundary: the rule
/// about "benchmarks" is not about a file called "benchmarks-old.js".
test "a directory matches the files under it and not the files beside it" {
  assert_true(directory_matches("benchmarks", "benchmarks/a.js"))
  assert_true(directory_matches("benchmarks", "benchmarks/owasp/x.js"))
  assert_true(directory_matches("benchmarks", "benchmarks"))
  assert_false(directory_matches("benchmarks", "benchmarks-old.js"))
  assert_false(directory_matches("benchmarks", "src/benchmarks.js"))
  // A rule about a directory at the TOP of the tree is not about a directory
  // of the same name further down: "src" is the tree's own src, and
  // "lib/src" is another project's. A rule that matched on the letters
  // alone would fire on both.
  assert_false(directory_matches("src", "lib/src/x.js"))
  assert_false(directory_matches("src", "src-gen/x.js"))
  // The whole tree is the empty directory, and it matches everything.
  assert_true(directory_matches("", "anywhere/at/all.js"))
}

///|
/// The policy says what a rule means in one directory, and the rule fires
/// only there.
test "a rule is about the directory it names" {
  let policy = analyser_one_rule()
  assert_eq(
    policy.verdict_for(
      "moonbit_KuiwanCodeSecurity", "JS001", "benchmarks/owasp-subset/safe/safe-01.js",
    ),
    Some("false positive"),
  )
  // The same rule in a different directory is a different rule.
  assert_eq(
    policy.verdict_for(
      "moonbit_KuiwanCodeSecurity", "JS001", "benchmarks/owasp-subset/vulnerable/vuln-01.js",
    ),
    None,
  )
  // And a different rule is a different rule.
  assert_eq(
    policy.verdict_for(
      "moonbit_KuiwanCodeSecurity", "JS002", "benchmarks/owasp-subset/safe/a.js",
    ),
    None,
  )
}

///|
/// A policy is about ONE analyser, and a finding from another analyser is
/// not a finding this policy says anything about -- even when the rule id
/// is the same, and even when the directory is the same.
///
/// This is not a formality: a folder of findings from twenty-five analysers
/// holds many rules called MB001, and a policy that answered for all of
/// them would be answering about rules it was never written for.
test "a policy does not cover a finding from another analyser" {
  let policy = analyser_one_rule()
  // The same rule, the same directory, another analyser: not covered.
  assert_eq(
    policy.verdict_for(
      "another_analyser", "JS001", "benchmarks/owasp-subset/safe/safe-01.js",
    ),
    None,
  )
  // And the classifier says so the same way: uncovered, not judged.
  let covered = classify_finding(
    policy,
    classified_finding(
      "another_analyser", "JS001", "benchmarks/owasp-subset/safe/safe-01.js", 1,
    ),
  )
  assert_eq(covered, None)
  let result = classify_all(policy, [
    classified_finding(
      "moonbit_KuiwanCodeSecurity", "JS001", "benchmarks/owasp-subset/safe/safe-01.js",
      1,
    ),
    classified_finding(
      "another_analyser", "JS001", "benchmarks/owasp-subset/safe/safe-02.js", 2,
    ),
  ])
  assert_eq(result.classified, 1)
  assert_eq(result.uncovered, 1)
  assert_eq(result.false_positives, 1)
}

///|
/// A policy says which of the analyser's own words is the false-positive
/// one and which is the low-confidence one, and both are read out of the
/// file.
///
/// The measurement counts by these two words, so a policy that lost one of
/// them would leave the measurement with nothing to count by.
test "a policy names the words the measurement counts by" {
  let json : Json = {
    "format": "maked.analyser.v1",
    "analyser": "moonbit_KuiwanCodeSecurity",
    "version": "1.0.0",
    "false_positive_verdict": "false positive",
    "low_confidence_word": "low",
    "rules": [
      {
        "rule": "JS001",
        "directory": "benchmarks",
        "verdict": "false positive",
      },
    ],
  }
  match Analyser::from_json("policy.json", json, English) {
    Rejected(reason) =>
      fail("a policy this version understands is read: " + reason)
    Accepted(policy) => {
      assert_eq(policy.analyser, "moonbit_KuiwanCodeSecurity")
      assert_eq(policy.version, "1.0.0")
      assert_eq(policy.false_positive_verdict, "false positive")
      assert_eq(policy.low_confidence_word, "low")
      assert_eq(policy.rules.length(), 1)
    }
  }
}

///|
/// A finding the policy does not cover is a finding the policy says nothing
/// about, and it is not a finding the policy judged.
test "a finding the policy does not cover carries no verdict" {
  let policy = analyser_one_rule()
  let covered = classify_finding(
    policy,
    classified_finding(
      "moonbit_KuiwanCodeSecurity", "JS001", "benchmarks/owasp-subset/safe/safe-01.js",
      1,
    ),
  )
  assert_eq(covered.map(fn(one) { one.verdict }), Some("false positive"))
  let uncovered = classify_finding(
    policy,
    classified_finding("moonbit_KuiwanCodeSecurity", "JS001", "src/app.js", 2),
  )
  assert_eq(uncovered, None)
}

///|
/// The counts a rate is made of: how many the policy covered, how many it did
/// not, and how many of the covered ones it called false positives.
test "the classification counts what the policy covered and what it did not" {
  let policy = analyser_one_rule()
  let findings = [
    classified_finding(
      "moonbit_KuiwanCodeSecurity", "JS001", "benchmarks/owasp-subset/safe/safe-01.js",
      1,
    ),
    classified_finding(
      "moonbit_KuiwanCodeSecurity", "JS001", "benchmarks/owasp-subset/safe/safe-02.js",
      2,
    ),
    classified_finding(
      "moonbit_KuiwanCodeSecurity", "JS001", "benchmarks/owasp-subset/vulnerable/vuln-01.js",
      3,
    ),
  ]
  let result = classify_all(policy, findings)
  assert_eq(result.classified, 2)
  assert_eq(result.uncovered, 1)
  assert_eq(result.false_positives, 2)
  // The counts add up to the findings that were read.
  assert_eq(result.classified + result.uncovered, 3)
  // And every finding is carried, covered or not.
  assert_eq(result.findings.length(), 3)
}

///|
/// The false positives are listed, not only counted: a count of false
/// positives names nothing.
test "the false positives are listed" {
  let policy = analyser_one_rule()
  let findings = [
    classified_finding(
      "moonbit_KuiwanCodeSecurity", "JS001", "benchmarks/owasp-subset/safe/safe-01.js",
      1,
    ),
    classified_finding("moonbit_KuiwanCodeSecurity", "JS001", "src/app.js", 2),
  ]
  let result = classify_all(policy, findings)
  let false_positives = false_positives_of(result)
  assert_eq(false_positives.length(), 1)
  assert_eq(false_positives[0].path, "benchmarks/owasp-subset/safe/safe-01.js")
  assert_eq(false_positives[0].line, 1)
}

///|
/// The count of the false positives and the list of them are the same thing.
///
/// They are computed by two different pieces of code -- the count while the
/// findings are read, the list when the answer is written -- and an answer
/// that carries a count and a list that tell different stories is an answer
/// a reader cannot act on: "two false positives" beside a list of one says
/// that one of them is a finding nobody can name.
test "the count of false positives and the list of them agree" {
  let policy = analyser_one_rule()
  let findings = [
    classified_finding(
      "moonbit_KuiwanCodeSecurity", "JS001", "benchmarks/owasp-subset/safe/safe-01.js",
      1,
    ),
    classified_finding(
      "moonbit_KuiwanCodeSecurity", "JS001", "benchmarks/owasp-subset/safe/safe-02.js",
      2,
    ),
    classified_finding(
      "moonbit_KuiwanCodeSecurity", "JS001", "benchmarks/owasp-subset/vulnerable/vuln-01.js",
      3,
    ),
  ]
  let result = classify_all(policy, findings)
  assert_eq(result.false_positives, false_positives_of(result).length())
  // And the same for the policy that names no word: the count is zero and
  // the list is empty, because the two are one thing.
  let silent = {
    analyser: "moonbit_KuiwanCodeSecurity",
    version: "1.0.0",
    rules: [
      {
        rule: "JS001",
        directory: "benchmarks/owasp-subset/safe",
        verdict: "false positive",
      },
    ],
    false_positive_verdict: "",
    low_confidence_word: "",
    path: "",
  }
  let quiet = classify_all(silent, findings)
  assert_eq(quiet.false_positives, false_positives_of(quiet).length())
  assert_eq(quiet.false_positives, 0)
  // The findings the policy covered are still covered: a policy that names
  // no word says nothing about what it does not judge, and it still judges
  // what it does.
  assert_eq(quiet.classified, 2)
}

///|
/// The first rule that matches wins, and the order is the priority: a rule
/// about a specific directory is written above a rule about the whole tree.
test "the first rule that matches wins" {
  let policy = {
    analyser: "a",
    version: "1",
    rules: [
      { rule: "R1", directory: "src/special", verdict: "specific", },
      { rule: "R1", directory: "", verdict: "general", },
    ],
    false_positive_verdict: "",
    low_confidence_word: "",
    path: "",
  }
  assert_eq(policy.verdict_for("a", "R1", "src/special/x.js"), Some("specific"))
  assert_eq(policy.verdict_for("a", "R1", "src/other/x.js"), Some("general"))
}

///|
/// A policy that names no analyser is refused: a policy about every analyser
/// is a policy about none.
test "a policy that names no analyser is refused" {
  let json : Json = {
    "format": ANALYSER_FORMAT,
    "analyser": "",
    "version": "1.0.0",
    "rules": [],
  }
  match Analyser::from_json("p.json", json, Lang::english()) {
    Accepted(_) => fail("a policy that names no analyser was accepted")
    Rejected(reason) => assert_true(reason.contains("analyser"))
  }
}

///|
/// A policy that names no version is refused for the same reason: a policy
/// about no version in particular is a policy about nobody's rules.
test "a policy that names no version is refused" {
  let json : Json = {
    "format": ANALYSER_FORMAT,
    "analyser": "a",
    "version": "",
    "rules": [],
  }
  match Analyser::from_json("p.json", json, Lang::english()) {
    Accepted(_) => fail("a policy that names no version was accepted")
    Rejected(reason) => assert_true(reason.contains("version"))
  }
}

///|
/// A file from another version is refused rather than read as if it were
/// this one.
test "a policy of another format is refused" {
  let json : Json = {
    "format": "maked.analyser.v2",
    "analyser": "a",
    "version": "1.0.0",
    "rules": [],
  }
  match Analyser::from_json("p.json", json, Lang::english()) {
    Accepted(_) => fail("a policy of another format was accepted")
    Rejected(reason) => assert_true(reason.contains(ANALYSER_FORMAT))
  }
}

///|
/// A rule with no verdict is refused: a rule that says nothing judges
/// nothing.
test "a rule with no verdict is refused" {
  let json : Json = {
    "format": ANALYSER_FORMAT,
    "analyser": "a",
    "version": "1.0.0",
    "rules": [{ "rule": "R1", "directory": "", "verdict": "" }],
  }
  match Analyser::from_json("p.json", json, Lang::english()) {
    Accepted(_) => fail("a rule with no verdict was accepted")
    Rejected(reason) => assert_true(reason.contains("R1"))
  }
}

///|
/// A policy read out of a file keeps its rules, and writing it back gives
/// the same rules: the file is the policy and not a pointer to one.
test "a policy survives a round trip through its own JSON" {
  let policy = analyser_one_rule()
  let json = policy.to_json()
  match Analyser::from_json("p.json", json, Lang::english()) {
    Accepted(back) => {
      assert_eq(back.analyser, policy.analyser)
      assert_eq(back.version, policy.version)
      assert_eq(back.rules.length(), policy.rules.length())
      assert_eq(back.rules[0].rule, "JS001")
      assert_eq(back.rules[0].directory, "benchmarks/owasp-subset/safe")
      assert_eq(back.rules[0].verdict, "false positive")
      // The word the false positives are counted by is part of the policy,
      // so it survives the round trip too: a policy that lost its word
      // would count no false positives at all.
      assert_eq(back.false_positive_verdict, "false positive")
    }
    Rejected(reason) =>
      fail("a policy this module wrote was refused: " + reason)
  }
}

///|
/// The reason a policy was refused is written in the language that was
/// asked for, because the reader of a policy file is the person who edits
/// it by hand.
///
/// The two readings are told apart here by what they say, not by how long
/// they are: an English refusal says "format" and a Chinese one does not.
test "a refusal is written in the language that was asked for" {
  let json : Json = {
    "format": "maked.analyser.v2",
    "analyser": "a",
    "version": "1.0.0",
    "rules": [],
  }
  match Analyser::from_json("p.json", json, Lang::english()) {
    Accepted(_) => fail("a policy of another format was accepted")
    Rejected(reason) => assert_true(reason.contains("format"))
  }
  match Analyser::from_json("p.json", json, Lang::chinese()) {
    Accepted(_) => fail("a policy of another format was accepted")
    Rejected(reason) => {
      assert_false(reason.contains("format"))
      assert_true(reason.contains("格式"))
    }
  }
}

///|
/// A policy that names no false-positive word counts no false positives.
///
/// The words are the analyser project's own, so the policy says which of
/// them is the false-positive one. A policy that says none does not get a
/// rate of zero -- it gets no rate at all, and a rate of zero that came
/// from not knowing what to count is not a rate of zero.
test "a policy that names no false-positive word counts none" {
  let policy = {
    analyser: "moonbit_KuiwanCodeSecurity",
    version: "1.0.0",
    rules: [
      {
        rule: "JS001",
        directory: "benchmarks/owasp-subset/safe",
        verdict: "false positive",
      },
    ],
    false_positive_verdict: "",
    low_confidence_word: "",
    path: "",
  }
  let result = classify_all(policy, [
    classified_finding(
      "moonbit_KuiwanCodeSecurity", "JS001", "benchmarks/owasp-subset/safe/safe-01.js",
      1,
    ),
  ])
  // The finding IS covered -- the rule matches it -- but nothing is counted
  // as a false positive, because the policy never named the word.
  assert_eq(result.classified, 1)
  assert_eq(result.false_positives, 0)
  assert_eq(false_positives_of(result).length(), 0)
  // And the word it counted by is carried, empty, so a reader can see that
  // the count is empty on purpose rather than by accident.
  assert_eq(result.false_positive_verdict, "")
}
