///| The classifier: what the policy says about each finding.
///
/// The classifier is the reader of the policy. It takes the findings a round
/// produced and the machine file that says what they mean, and it answers
/// one question per finding: does the policy cover this one, and if it does,
/// what does it say?
///
/// THREE KINDS OF FINDING, KEPT APART.
///
/// A finding the policy covers is a classified finding, and it carries the
/// verdict the policy gives it. A finding the policy does not cover is
/// uncovered, and it carries no verdict at all -- not "false positive", not
/// "true positive", not a default. A policy that does not cover a finding
/// says nothing about it, and a classifier that answered anyway would be
/// making up the analyser's mind.
///
/// The counts are carried with the findings, because a rate needs a
/// denominator: how many findings were classified, how many were not, and
/// how many of the classified ones the policy called false positives. A rate
/// over the classified findings is a rate over THOSE findings, and the count
/// of the uncovered ones is what says how big the rest is.
///
/// NOTHING HERE RUNS AN ANALYSER. The findings were written down by the
/// round; this reads them and asks a file what they mean. Same two folders
/// and the same file give the same answer on any machine, with no clock and
/// no network.

///|
/// A finding, and what the policy said about it.
///
/// A classified finding carries the verdict the policy gave it. An uncovered
/// one carries the empty string, which is the same choice the duel's
/// `DuelFinding?` makes: a document that names no site is a measurement and
/// not a finding, and a finding the policy says nothing about is not a
/// finding the policy judged.
#derive(Eq, Debug)
pub(all) struct ClassifiedFinding {
  /// The tree the finding is in -- the analyser that produced it.
  tree : String
  /// The path of the site inside that tree.
  path : String
  /// The line the finding is about.
  line : Int32
  /// The rule that fired, in the analyser's vocabulary.
  rule : String
  /// The verdict the policy gives this finding. Empty when the policy does
  /// not cover it.
  verdict : String
  /// The document the finding was read out of.
  document_id : String
}

///|
pub extend ClassifiedFinding with Eq::{not_equal, equal}

///|
pub extend ClassifiedFinding with Debug::{to_repr}

///|
/// What the policy said about a set of findings.
///
/// The counts are the ones a rate is made of: the findings the policy
/// covered, the findings it did not, and how many of the covered ones it
/// called false positives. The false positives are listed as well, because a
/// count of false positives names nothing and a reader has to be able to see
/// which ones they are.
///
/// The word the false positives were counted BY is carried too, because the
/// words are the analyser project's own: a reader who is told "two false
/// positives" has to be able to ask "false positive by which word", and a
/// policy that says no word counts none.
#derive(Eq, Debug)
pub(all) struct Classification {
  /// Every finding, classified or not, in the order they were read.
  findings : Array[ClassifiedFinding]
  /// How many findings the policy covered.
  classified : Int32
  /// How many findings the policy did not cover.
  uncovered : Int32
  /// How many of the covered findings the policy called false positives.
  false_positives : Int32
  /// The word the policy calls a false positive. Empty when it names none,
  /// and then nothing is counted.
  false_positive_verdict : String
}

///|
pub extend Classification with Eq::{not_equal, equal}

///|
pub extend Classification with Debug::{to_repr}

///|
/// The word a policy uses for a finding it calls a false positive.
///
/// The policy's own words are the ones that count, and the analyser project
/// writes them, so the policy SAYS which of its words is the false-positive
/// one. MAKED does not keep a list of its own: a hard-coded word would
/// answer "false positive" for a policy that says something else, and a
/// policy that writes "false_positive" would be counted as having no false
/// positives at all -- a rate of zero that came from not knowing what to
/// count.
pub fn Analyser::false_positive_word(self : Analyser) -> String {
  self.false_positive_verdict
}

///|
/// Classify a finding against a policy.
///
/// None when the policy does not cover the finding. A policy is about ONE
/// analyser at ONE version, so a finding from another analyser is not a
/// finding this policy says anything about -- and the rules of two analysers
/// can carry the same ids, so the check is not a formality.
pub fn classify_finding(
  policy : Analyser,
  finding : DuelFinding,
) -> ClassifiedFinding? {
  match policy.verdict_for(finding.site.tree, finding.rule, finding.site.path) {
    Some(verdict) =>
      Some({
        tree: finding.site.tree,
        path: finding.site.path,
        line: finding.site.line,
        rule: finding.rule,
        verdict,
        document_id: finding.document_id,
      })
    None => None
  }
}

///|
/// Classify every finding of a set, and count what came out of it.
///
/// The findings that the policy does not cover are carried too, with no
/// verdict, because a reader who sees only the covered ones cannot tell
/// what the policy did not reach.
///
/// The false positives are counted by the policy's own word, and a policy
/// that names no such word counts none: a rate of zero that came from not
/// knowing what to count is not a rate of zero.
pub fn classify_all(
  policy : Analyser,
  findings : Array[DuelFinding],
) -> Classification {
  let classified : Array[ClassifiedFinding] = []
  let false_positive_word = policy.false_positive_word()
  let mut covered = 0
  let mut false_positives = 0
  for finding in findings {
    match classify_finding(policy, finding) {
      Some(one) => {
        covered += 1
        if false_positive_word != "" && one.verdict == false_positive_word {
          false_positives += 1
        }
        classified.push(one)
      }
      None =>
        classified.push({
          tree: finding.site.tree,
          path: finding.site.path,
          line: finding.site.line,
          rule: finding.rule,
          verdict: "",
          document_id: finding.document_id,
        })
    }
  }
  {
    findings: classified,
    classified: covered,
    uncovered: findings.length() - covered,
    false_positives,
    false_positive_verdict: false_positive_word,
  }
}

///|
/// The false positives among a set of classified findings.
///
/// These are the findings the policy calls false positives, and they are
/// the ones a revision is about: a policy that calls a finding a false
/// positive is saying that the analyser was wrong there.
///
/// The word is the policy's own, and a policy that names none has no false
/// positives -- the empty word is not a word that everything matches.
pub fn false_positives_of(
  classification : Classification,
) -> Array[ClassifiedFinding] {
  let word = classification.false_positive_verdict
  if word == "" {
    return []
  }
  classification.findings.filter(fn(one) { one.verdict == word })
}

///|
/// A classified finding, as the answer carries it.
pub fn ClassifiedFinding::to_json(self : ClassifiedFinding) -> Json {
  {
    "tree": self.tree,
    "path": self.path,
    "line": self.line,
    "rule": self.rule,
    "verdict": self.verdict,
    // A finding the policy does not cover says so, rather than carrying an
    // empty verdict that reads like a verdict nobody gave.
    "covered": self.verdict != "",
    "document_id": self.document_id,
  }
}

///|
/// The classification, as the answer carries it.
pub fn Classification::to_json(self : Classification) -> Json {
  let false_positives = false_positives_of(self)
  let listed : Array[Json] = []
  for one in false_positives {
    listed.push(one.to_json())
  }
  {
    "findings": [..self.findings.map(fn(one) { one.to_json() })],
    "classified": self.classified,
    "uncovered": self.uncovered,
    "false_positives": self.false_positives,
    // The word the count was made by, so a reader can ask what was counted
    // and see an empty word rather than guess.
    "false_positive_verdict": self.false_positive_verdict,
    "false_positive_findings": listed,
  }
}
