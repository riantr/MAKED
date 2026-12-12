///| The duel: two readings of the same corpus, and where they disagree.
///
/// The loop is driven by documents, and a document is whatever a reader's
/// corpus holds. This module adds one thing to that: a SECOND corpus, and
/// the places where the two do not say the same thing.
///
/// The two sides are two scanners' reports over the same trees, written as
/// documents. Each report names the site it is about -- the tree, the path
/// and the line -- and what it says about that site: the rule, the
/// confidence, the verdict. A site both sides report is a site they agree
/// about when their verdicts match and a site they disagree about when they
/// do not. A site only one side reports is a site the other side did not
/// see, which is a different fact from a site the other side saw and judged
/// differently, and the two are kept apart because they are owed different
/// answers.
///
/// NOTHING HERE RUNS A SCANNER. MAKED does not execute a model, does not
/// call an analyser, and does not reach outside the files it is given. The
/// duel is a JOIN over two sets of documents that already exist: the
/// scanners run elsewhere, their reports are written down, and this reads
/// the two sets and says where they differ. That is why the result is
/// reproducible: the same two folders give the same disagreement set, on
/// any machine, with no clock and no network.
///
/// The site is the key, and it is deliberately small. Two scanners do not
/// use the same rule ids, and they do not use the same confidence words, so
/// a rule id or a confidence would join nothing. What two scanners agree
/// about is WHERE: the same tree, the same path, the same line.

///|
/// Where a finding is: the tree it is in, the path inside it, and the line.
///
/// This is the key of the duel. It is the smallest thing two scanners can
/// be said to have looked at in common, and it is small on purpose: a key
/// that included the rule would join nothing, because two scanners give
/// their findings different rule ids.
#derive(Eq, Debug)
pub(all) struct DuelSite {
  /// The tree the finding is in: the project's own name.
  tree : String
  /// The path inside the tree.
  path : String
  /// The line the finding is about.
  line : Int32
}

///|
/// What one side of the duel said about a site.
///
/// A finding carries its own site, so a disagreement can be reported
/// without looking anything else up.
#derive(Eq, Debug)
pub(all) struct DuelFinding {
  /// Where the finding is.
  site : DuelSite
  /// The rule that fired, in the scanner's own vocabulary.
  rule : String
  /// The column, when the report gives one.
  column : Int32
  /// The confidence, in the scanner's own vocabulary.
  confidence : String
  /// The verdict: what the reading concluded about the site.
  verdict : String
  /// The slot the report says the finding drives, when it says one.
  slot : String
  /// The document the finding was read from, so a reader can go back to it.
  document_id : String
}

///|
/// pub extend DuelSite with Eq::{not_equal, equal}

///|
/// pub extend DuelSite with Debug::{to_repr}

///|
/// pub extend DuelFinding with Eq::{not_equal, equal}

///|
/// pub extend DuelFinding with Debug::{to_repr}

///|
/// How the two sides differ about a site.
#derive(Eq, Debug)
pub(all) enum DuelKind {
  /// One side reported it and the other did not report it at all.
  OnlyLeft
  /// The other side reported it and this one did not.
  OnlyRight
  /// Both reported it, and their verdicts are not the same.
  Different
}

///|
/// pub extend DuelKind with Eq::{not_equal, equal}

///|
/// pub extend DuelKind with Debug::{to_repr}

///|
/// A site the two sides do not agree about.
///
/// The two findings are optional because the two kinds of disagreement are
/// not the same shape: a site only one side reported has no finding on the
/// other side to compare with, and pretending otherwise would put an empty
/// finding where a real answer is missing.
#derive(Eq, Debug)
pub(all) struct DuelDisagreement {
  /// Where the disagreement is.
  site : DuelSite
  /// What kind of disagreement it is.
  kind : DuelKind
  /// What the left side said, when the left side said anything.
  left : DuelFinding?
  /// What the right side said, when the right side said anything.
  right : DuelFinding?
}

///|
/// pub extend DuelDisagreement with Eq::{not_equal, equal}

///|
/// pub extend DuelDisagreement with Debug::{to_repr}

///|
/// The whole answer: the disagreements, and the counts they came out of.
///
/// The counts are here because a disagreement set on its own cannot be read.
/// How many findings each side reported, how many sites they had in common,
/// and how many of those the two sides agreed about are what turn a list of
/// quarrels into a rate, and a rate is what the false-positive question is
/// actually about.
#derive(Eq, Debug)
pub(all) struct DuelResult {
  /// Every site the two sides do not agree about, in order.
  disagreements : Array[DuelDisagreement]
  /// How many findings the left side reported.
  left_findings : Int32
  /// How many findings the right side reported.
  right_findings : Int32
  /// How many sites both sides reported.
  shared_sites : Int32
  /// How many of those the two sides agreed about.
  agreements : Int32
}

///|
/// pub extend DuelResult with Eq::{not_equal, equal}

///|
/// pub extend DuelResult with Debug::{to_repr}

///|
/// The name of a kind, as it is written in the answer.
pub fn duel_kind_text(kind : DuelKind) -> String {
  match kind {
    OnlyLeft => "only_left"
    OnlyRight => "only_right"
    Different => "different"
  }
}

///|
/// How two sites are ordered.
///
/// The trees come first, then the paths, then the lines: the same order a
/// reader walks a tree in. The comparison is the tree's own, so the order
/// is the order the corpus is read in and not a second, different one.
pub fn compare_sites(a : DuelSite, b : DuelSite) -> Int32 {
  let by_tree = compare_paths(a.tree, b.tree)
  if by_tree != 0 {
    return by_tree
  }
  let by_path = compare_paths(a.path, b.path)
  if by_path != 0 {
    return by_path
  }
  if a.line < b.line {
    -1
  } else if a.line > b.line {
    1
  } else {
    0
  }
}

///|
/// The front matter of a report document.
///
/// A report names the site it is about in a handful of lines at the head of
/// the document:
///
///   TREE: moonbit_AddressSanitizer
///   RULE: MB008
///   PATH: native/bridge.mbt
///   LINE: 22
///
/// The fields are read from the HEAD of the document only, and the first
/// one that matches wins. The head is the place a report puts its own
/// facts; the prose after it is the reading, and a reading that happens to
/// contain a line that begins with a field name is not a field.
pub const DUEL_FRONTMATTER_LINES : Int32 = 20

///|
/// One field of a report's front matter, if the report has it.
pub fn duel_field(text : String, key : String) -> String? {
  let prefix = key + ":"
  let mut seen = 0
  for raw in text.split("\n") {
    if seen >= DUEL_FRONTMATTER_LINES {
      break
    }
    seen += 1
    let line = raw.trim().to_owned()
    if line.has_prefix(prefix) {
      return Some(line[prefix.length():].trim().to_owned())
    }
  }
  None
}

///|
/// The finding a report document is about, if it is about one.
///
/// A report that names no site is not a finding: it is a measurement, a
/// statement about the round rather than about a line of code, and the duel
/// has nothing to say about it. That is the case for the documents that
/// carry a class but no tree, and it is why this returns an option rather
/// than a finding with empty fields.
pub fn duel_finding_of(document : Document) -> DuelFinding? {
  let text = document.summary
  let tree = match duel_field(text, "TREE") {
    Some(value) => value
    None => return None
  }
  let path = match duel_field(text, "PATH") {
    Some(value) => value
    None => return None
  }
  let line_text = match duel_field(text, "LINE") {
    Some(value) => value
    None => return None
  }
  let line = @string.parse_int(line_text) catch { _ => 0 }
  let column_text = match duel_field(text, "COLUMN") {
    Some(value) => value
    None => ""
  }
  let column = if column_text == "" {
    0
  } else {
    @string.parse_int(column_text) catch {
      _ => 0
    }
  }
  Some({
    site: { tree, path, line, },
    rule: match duel_field(text, "RULE") {
      Some(value) => value
      None => ""
    },
    column,
    confidence: match duel_field(text, "CONFIDENCE") {
      Some(value) => value
      None => ""
    },
    verdict: match duel_field(text, "VERDICT") {
      Some(value) => value
      None => ""
    },
    slot: match duel_field(text, "SLOT") {
      Some(value) => value
      None => ""
    },
    document_id: document.id,
  })
}

///|
/// Every finding a set of documents holds.
pub fn duel_findings_of(documents : Array[Document]) -> Array[DuelFinding] {
  let findings : Array[DuelFinding] = []
  for document in documents {
    match duel_finding_of(document) {
      Some(finding) => findings.push(finding)
      None => ()
    }
  }
  findings
}

///|
/// The two sides, and where they do not agree.
///
/// The join is a merge over the two sides' sites in order, so the answer is
/// the same every time and needs no map and no clock: two sorted lists
/// walked together.
///
/// A site both sides reported is an agreement when their verdicts are the
/// same string and a disagreement when they are not. The verdicts are
/// compared as they are written, because the two scanners use different
/// vocabularies and a translation table between them would be a claim
/// about their words that this module cannot make.
pub fn duel(
  left : Array[DuelFinding],
  right : Array[DuelFinding],
) -> DuelResult {
  let l = left.copy()
  l.sort_by(fn(a, b) { compare_sites(a.site, b.site) })
  let r = right.copy()
  r.sort_by(fn(a, b) { compare_sites(a.site, b.site) })
  let disagreements : Array[DuelDisagreement] = []
  let mut agreements = 0
  let mut shared = 0
  let mut i = 0
  let mut j = 0
  while i < l.length() && j < r.length() {
    let order = compare_sites(l[i].site, r[j].site)
    if order == 0 {
      shared += 1
      if l[i].verdict == r[j].verdict {
        agreements += 1
      } else {
        disagreements.push({
          site: l[i].site,
          kind: Different,
          left: Some(l[i]),
          right: Some(r[j]),
        })
      }
      i += 1
      j += 1
    } else if order < 0 {
      disagreements.push({
        site: l[i].site,
        kind: OnlyLeft,
        left: Some(l[i]),
        right: None,
      })
      i += 1
    } else {
      disagreements.push({
        site: r[j].site,
        kind: OnlyRight,
        left: None,
        right: Some(r[j]),
      })
      j += 1
    }
  }
  while i < l.length() {
    disagreements.push({
      site: l[i].site,
      kind: OnlyLeft,
      left: Some(l[i]),
      right: None,
    })
    i += 1
  }
  while j < r.length() {
    disagreements.push({
      site: r[j].site,
      kind: OnlyRight,
      left: None,
      right: Some(r[j]),
    })
    j += 1
  }
  {
    disagreements,
    left_findings: l.length(),
    right_findings: r.length(),
    shared_sites: shared,
    agreements,
  }
}

///|
/// The reason a duel did not happen: a side that could not be read.
///
/// A duel with a side that cannot be read is not a duel that found nothing,
/// and the two look identical if neither is said. The sentence names WHICH
/// side failed, because "a side of the duel could not be read" leaves the
/// reader with nothing to act on, and "the left one" leaves them with a place
/// to look.
///
/// The detail stays on the machine side: the answer's left_error and
/// right_error say which side failed and left_reason and right_reason say
/// what that side said. This is the sentence the reader reads, and it is
/// written in the reader's language.
///
/// The sides are named by what the reader of the corpus got, not by two
/// booleans that could both be false: the caller passes the two errors and
/// this reads them. That way every sentence here is true of the case it is
/// asked about -- including the case where neither side failed, which the
/// route never reaches, and which therefore says what is true of it.
pub fn duel_side_unreadable_reason(
  left_error : String,
  right_error : String,
  lang : Lang,
) -> String {
  let english = if left_error != "" && right_error != "" {
    "neither side of the duel could be read"
  } else if left_error != "" {
    "the left side of the duel could not be read"
  } else if right_error != "" {
    "the right side of the duel could not be read"
  } else {
    "no side of the duel could be read"
  }
  let chinese = if left_error != "" && right_error != "" {
    "对决的两侧都读不出来。"
  } else if left_error != "" {
    "对决的左侧读不出来。"
  } else if right_error != "" {
    "对决的右侧读不出来。"
  } else {
    "对决的两侧都读得出来。"
  }
  match lang {
    English => english
    Chinese => chinese
  }
}

///|
/// A finding, as the answer carries it.
pub fn DuelFinding::to_json(self : DuelFinding) -> Json {
  {
    "tree": self.site.tree,
    "path": self.site.path,
    "line": self.site.line,
    "rule": self.rule,
    "column": self.column,
    "confidence": self.confidence,
    "verdict": self.verdict,
    "slot": self.slot,
    "document_id": self.document_id,
  }
}

///|
/// A finding, or nothing, as the answer carries it.
fn duel_finding_json(finding : DuelFinding?) -> Json {
  match finding {
    Some(one) => one.to_json()
    None => Json::null()
  }
}

///|
/// A disagreement, as the answer carries it.
pub fn DuelDisagreement::to_json(self : DuelDisagreement) -> Json {
  {
    "tree": self.site.tree,
    "path": self.site.path,
    "line": self.site.line,
    "kind": duel_kind_text(self.kind),
    "left": duel_finding_json(self.left),
    "right": duel_finding_json(self.right),
  }
}

///|
/// The whole answer, as the answer carries it.
pub fn DuelResult::to_json(self : DuelResult) -> Json {
  {
    "disagreements": [..self.disagreements.map(fn(d) { d.to_json() })],
    "left_findings": self.left_findings,
    "right_findings": self.right_findings,
    "shared_sites": self.shared_sites,
    "agreements": self.agreements,
    // The counts the disagreements came out of, spelled out so that a reader
    // is not left to do the arithmetic: how many sites only the left side
    // reported, how many only the right side, and how many both reported
    // and judged differently.
    "only_left": self.disagreements
    .filter(fn(d) { d.kind == OnlyLeft })
    .length(),
    "only_right": self.disagreements
    .filter(fn(d) { d.kind == OnlyRight })
    .length(),
    "different": self.disagreements
    .filter(fn(d) { d.kind == Different })
    .length(),
  }
}
