///| The findings a round wrote down, and the documents they become.
///
/// A round's finding is a document about one site: where the site is, which
/// rule fired, how sure the round was, and what the round concluded. This
/// module reads those documents and writes them into MAKED's ledger as
/// entries in the Experience domain -- one entry per finding, titled by the
/// site, bodied with the round's own front matter and the policy's verdict.
///
/// WHY THE ENTRY, AND NOT THE FILE. A finding that lives only in a folder of
/// markdown is a finding the ledger cannot ask questions about: it cannot be
/// counted, it cannot be ruled on, and nothing can be measured over it. Once
/// it is an entry it has an id, a domain and a body that MAKED reads back
/// with the same front-matter reader it reads a round's reports with. The
/// entry IS the document -- the same facts, in the ledger's own shape.
///
/// THE ADJUDICATION IS A CORRECTION. A ruling on a finding -- "this one
/// really is a false positive" -- is written OVER the entry, not beside it:
/// the ruling goes at the HEAD of the body, under the key RULING, and the
/// round's own front matter stays where it was. The head is the place a
/// document puts its own facts, and the reader takes the first match, so the
/// ruling is the first thing read and the round's own verdict is still there
/// beside it to be compared with.
///
/// THE ROUND'S VERDICT AND THE POLICY'S VERDICT ARE TWO DIFFERENT VERDICTS.
/// The round read the code and concluded something; the policy says what a
/// rule means in a directory. They usually agree, and when they do not the
/// difference is the interesting part -- it is where the policy needs
/// revising. So the entry carries both, under their own keys, and the
/// measurement is over the rulings rather than over the round's labels.
///
/// NOTHING HERE RUNS AN ANALYSER. The findings were written down by the
/// round; this reads them and writes them down again. The same folder, the
/// same policy and the same ledger give the same entries, with no clock and
/// no network.

///|
/// The fields a round's report carries in its front matter.
///
/// One list, because the reader and the writer have to agree: the reader
/// takes the first match of each of these, and the writer writes them in
/// this order. A field the writer does not write is a field the reader
/// cannot find.
pub fn round_front_matter_keys() -> Array[String] {
  [
    "TREE", "RULE", "PATH", "LINE", "COLUMN", "CONFIDENCE", "CLASS", "VERDICT", "SLOT",
  ]
}

///|
/// The fields an entry adds to a report's front matter, and the key the
/// adjudication is written under.
///
/// The ruling is here because it is the one field that is written over
/// everything else: it goes at the head of the body, and the reader takes
/// the first match.
pub fn entry_front_matter_keys() -> Array[String] {
  [
    "POLICY", "POLICY_VERSION", "POLICY_VERDICT", "FALSE_POSITIVE_WORD", "LOW_CONFIDENCE_WORD",
    "RULING",
  ]
}

///|
/// How many lines of front matter the reader will look at.
///
/// The reader reads the HEAD of a document and no further, and this is the
/// number it reads. The entry's own front matter has to fit inside it --
/// every field and the ruling -- or the measurement reads a document whose
/// fields it cannot see.
pub const FRONT_MATTER_LINES : Int32 = 20

///|
/// A finding the round wrote down.
///
/// What the round reported about the site is the duel's finding, unchanged:
/// the site, the rule, the confidence, the verdict and the slot. The two
/// things the duel's finding does not carry are the round's own label for
/// the site and the round's own words about it, and those are what the entry
/// is made of.
#derive(Eq, Debug)
pub(all) struct RoundFinding {
  /// What the round reported about the site.
  reported : DuelFinding
  /// The round's own label for the site: "product", "bench", "example", ...
  ///
  /// Empty when the report carries no class. An empty class is a class the
  /// round did not write down, and the measurement counts it as its own
  /// class rather than pretending it is one of the others.
  class : String
  /// What the report says after its front matter: the reason, and the
  /// sentence that closes it.
  prose : String
}

///|
/// pub extend RoundFinding with Eq::{not_equal, equal}

///|
/// pub extend RoundFinding with Debug::{to_repr}

///|
/// A field of a front matter, or nothing.
fn field_of(text : String, key : String) -> String {
  match duel_field(text, key) {
    Some(value) => value
    None => ""
  }
}

///|
/// Whether a line is one of the front-matter fields.
///
/// The keys are the ones the two lists above name, and the test is the
/// shape the reports use: a name, a colon, and a value. A line of prose
/// that happens to start with a capital letter is prose, and a line that
/// names a field is a field.
fn is_front_matter_line(line : String) -> Bool {
  for key in round_front_matter_keys() {
    if line.has_prefix(key + ":") {
      return true
    }
  }
  for key in entry_front_matter_keys() {
    if line.has_prefix(key + ":") {
      return true
    }
  }
  false
}

///|
/// What a report says after its front matter.
///
/// The reason and the sentence that closes it, without the title line and
/// without the fields. Those are written down again, in the order the entry
/// writes them, so keeping the report's own copy would mean the same fact
/// twice in two orders -- and a reader who compares them would have to know
/// which one the entry means.
fn prose_of(text : String) -> String {
  let kept : Array[String] = []
  let mut title_taken = false
  for raw in text.split("\n") {
    let line = raw.trim().to_owned()
    if line == "" {
      continue
    }
    if !title_taken && line.has_prefix("#") {
      // The report's own heading, which the entry's title replaces.
      title_taken = true
      continue
    }
    if is_front_matter_line(line) {
      continue
    }
    kept.push(line)
  }
  kept.join("\n")
}

///|
/// The finding a report document is about, if it is about one.
///
/// A report that names no site is not a finding: it is a measurement, a
/// statement about the round rather than about a line of code. That is the
/// case for the documents that carry a class but no tree, and it is why
/// this returns an option rather than a finding with empty fields.
pub fn round_finding_of(document : Document) -> RoundFinding? {
  match duel_finding_of(document) {
    Some(reported) =>
      Some({
        reported,
        class: field_of(document.summary, "CLASS"),
        prose: prose_of(document.summary),
      })
    None => None
  }
}

///|
/// Every finding a set of documents holds.
pub fn round_findings_of(documents : Array[Document]) -> Array[RoundFinding] {
  let findings : Array[RoundFinding] = []
  for document in documents {
    match round_finding_of(document) {
      Some(finding) => findings.push(finding)
      None => ()
    }
  }
  findings
}

///|
/// The title an entry for a finding carries.
///
/// The site: the tree, the path and the line. A title is what a reader sees
/// in a list of the workspace, and the site is the thing they can go and
/// look at.
pub fn finding_title(finding : RoundFinding) -> String {
  finding.reported.site.tree +
  " " +
  finding.reported.site.path +
  ":" +
  finding.reported.site.line.to_string()
}

///|
/// The body an entry for a finding carries.
///
/// The round's own front matter first, in the order the reader expects, and
/// then the policy's lines: which policy judged it, at which version, what
/// it said, which word it calls a false positive, and which word it calls a
/// low confidence. Those last two are the words the measurement counts by,
/// and they are written into the entry so that the ledger describes itself
/// and the measurement needs nothing but the ledger.
///
/// The prose comes last, because the front matter is what the reader reads
/// and the prose is what a person reads.
pub fn finding_body(
  finding : RoundFinding,
  policy : Analyser,
  verdict : String,
) -> String {
  let reported = finding.reported
  let lines : Array[String] = [
    "TREE: " + reported.site.tree,
    "RULE: " + reported.rule,
    "PATH: " + reported.site.path,
    "LINE: " + reported.site.line.to_string(),
    "COLUMN: " + reported.column.to_string(),
    "CONFIDENCE: " + reported.confidence,
    "CLASS: " + finding.class,
    "VERDICT: " + reported.verdict,
    "SLOT: " + reported.slot,
    "POLICY: " + policy.analyser,
    "POLICY_VERSION: " + policy.version,
    "POLICY_VERDICT: " + verdict,
    "FALSE_POSITIVE_WORD: " + policy.false_positive_verdict,
    "LOW_CONFIDENCE_WORD: " + policy.low_confidence_word,
  ]
  let head = lines.join("\n")
  if finding.prose == "" {
    head
  } else {
    head + "\n\n" + finding.prose
  }
}

///|
/// The ruling on an entry, if it has one.
///
/// Read with the same reader the round's reports are read with, and from the
/// head of the body, where the adjudication puts it.
pub fn ruling_of(body : String) -> String? {
  match duel_field(body, "RULING") {
    Some(value) => Some(value)
    None => None
  }
}

///|
/// An entry's body with a ruling written over it.
///
/// The ruling goes at the head, and any ruling that was there before is
/// taken out first: two rulings in one body would leave the reader reading
/// the older one, which is the opposite of what a second adjudication is
/// for.
pub fn with_ruling(body : String, ruling : String) -> String {
  let kept : Array[String] = []
  for raw in body.split("\n") {
    let line = raw.trim().to_owned()
    if line.has_prefix("RULING:") {
      continue
    }
    kept.push(raw.to_owned())
  }
  "RULING: " + ruling + "\n" + kept.join("\n")
}

///|
/// The key the ledger holds a finding under.
///
/// The site, the rule and the policy that judged it. Two policies can say
/// different things about the same site, and they are two different
/// findings -- the same site under a different policy is a different
/// claim about it, and it belongs in the ledger as its own entry.
pub fn finding_key(finding : RoundFinding, policy : Analyser) -> String {
  finding.reported.site.tree +
  "|" +
  finding.reported.site.path +
  "|" +
  finding.reported.site.line.to_string() +
  "|" +
  finding.reported.rule +
  "|" +
  policy.analyser
}

///|
/// The key an entry is held under, read back out of its body.
///
/// The same key `finding_key` makes, so that a finding already in the
/// ledger is found by the key it was written with rather than by a second
/// definition of what makes two findings the same one.
pub fn entry_key(body : String) -> String {
  field_of(body, "TREE") +
  "|" +
  field_of(body, "PATH") +
  "|" +
  field_of(body, "LINE") +
  "|" +
  field_of(body, "RULE") +
  "|" +
  field_of(body, "POLICY")
}
