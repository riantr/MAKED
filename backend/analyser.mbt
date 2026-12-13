///| The analyser machine file: what one analyser means, at one version.
///
/// An analyser is a scanner. It has rules, and each rule fires at sites in
/// the trees it scans, and what a firing MEANS depends on where it fired: the
/// same rule on the same analyser is a real defect in one directory and a
/// false positive in another. The measured corpus says so plainly -- across
/// the 159 findings of the 2026-12-12 round, a rule on its own carries more
/// than one verdict for eleven of the seventy-seven rules, the pair (analyser,
/// rule) narrows that to two, and the triple (analyser, rule, directory)
/// carries exactly one for every one of them.
///
/// So the policy that reads a finding cannot be a rule and a verdict. It is a
/// rule, a directory and a verdict, and the directory is what makes the
/// verdict sayable.
///
/// THIS FILE IS DATA, AND IT IS SWAPPABLE. An analyser's version is a fact
/// about the analyser, and the meaning of its rules at that version is a
/// fact too -- one that changes when the analyser is revised, and one that
/// two people reading the same findings can disagree about. A file says it
/// down, and the next version of the file says the next thing, without the
/// program changing and without the answer changing under the reader.
///
/// NOTHING HERE RUNS AN ANALYSER. MAKED does not execute a scanner, does not
/// call one, and does not reach outside the files it is given. The analyser
/// ran elsewhere, its findings were written down, and this reads them and
/// says what the policy says about them. That is what keeps the answer
/// reproducible: the same findings and the same file give the same
/// classification on any machine, with no clock and no network.
///
/// The version is asked for, the same way the model file asks for its own: a
/// file from a later version is refused rather than read as if it were this
/// one. Reading a policy whose meaning has moved would classify findings by
/// rules nobody wrote down.

///|
/// The format this file writes and reads, so that a file saved by one version
/// can be recognised by the next.
pub const ANALYSER_FORMAT : String = "maked.analyser.v1"

///|
/// What one rule means in one directory of one analyser's tree.
///
/// A directory is a path prefix, and it is matched against the path of the
/// site: a rule with the directory "benchmarks/owasp-subset/safe" is about
/// the files under that directory. An empty directory is the analyser's whole
/// tree -- the rule means the same thing everywhere in it.
#derive(Eq, Debug)
pub(all) struct AnalyserRule {
  /// The rule's own id, in the analyser's vocabulary: "MB002", "JS001".
  rule : String
  /// The directory the rule is about. Empty means the whole tree.
  directory : String
  /// What a firing of this rule in this directory means.
  ///
  /// The words are the analyser project's own, because the analyser project
  /// is the one that read the code and judged it. MAKED does not translate
  /// them: a translation would be a claim about the analyser's words that
  /// this module cannot make, and the words that matter here -- "false
  /// positive" and "true positive" -- are the ones a reader of the round
  /// already has to know.
  verdict : String
}

///|
/// One analyser's policy at one version.
#derive(Eq, Debug)
pub(all) struct Analyser {
  /// The analyser this policy is about, by the name its findings carry.
  analyser : String
  /// The version of the analyser this policy was written for.
  version : String
  /// The rules, in priority order: the first rule that matches a finding is
  /// the one that says what it means.
  rules : Array[AnalyserRule]
  /// The word this policy uses for a finding it calls a false positive.
  ///
  /// The words are the analyser project's own, and the word that counts the
  /// false positives is one of them. A policy that names no such word counts
  /// no false positives: a rate of zero that came from not knowing what to
  /// count is not a rate of zero.
  false_positive_verdict : String
  /// The word this policy uses for a finding whose confidence is low.
  ///
  /// The same rule as the false-positive word, for the same reason: the
  /// confidence bands are the analyser's own vocabulary, and a measurement
  /// that says "the treated group is the findings whose confidence is low"
  /// has to mean one particular word. A policy that names no such word
  /// cannot be measured against, and the measurement says so rather than
  /// picking a band of its own.
  low_confidence_word : String
  /// Where the policy was read from. Empty when it is the built-in one.
  path : String
}

///|
pub extend AnalyserRule with Eq::{not_equal, equal}

///|
pub extend AnalyserRule with Debug::{to_repr}

///|
pub extend Analyser with Eq::{not_equal, equal}

///|
pub extend Analyser with Debug::{to_repr}

///|
/// An analyser policy, or the reason there is not one.
///
/// The reason is carried rather than printed, because the caller is usually
/// a request from a person who typed something, and a person is owed an
/// answer rather than a line in the server's log.
pub(all) enum AnalyserRead {
  Accepted(Analyser)
  Rejected(String)
}

///|
/// The policy MAKED runs when nothing else is installed.
///
/// It is empty on purpose. There is no built-in policy for an analyser nobody
/// has written one for, and a built-in policy that guessed would classify
/// findings by a rule nobody chose. An empty policy says nothing about
/// anything, which is the truth.
pub fn Analyser::builtin() -> Analyser {
  {
    analyser: "",
    version: "",
    rules: [],
    false_positive_verdict: "",
    low_confidence_word: "",
    path: "",
  }
}

///|
/// Whether a rule is about a directory of the analyser's tree.
///
/// A directory is a path prefix, and it is matched on the boundary: the rule
/// about "benchmarks" is about the files under "benchmarks", and NOT about a
/// file called "benchmarks-old.js" that happens to start with the same
/// letters. A prefix matched without the boundary is a rule about a
/// different directory than the one it names.
pub fn directory_matches(directory : String, path : String) -> Bool {
  if directory == "" {
    return true
  }
  if !path.has_prefix(directory) {
    return false
  }
  if path.length() == directory.length() {
    return true
  }
  let next = path[directory.length()]
  next == '/'
}

///|
/// Whether the policy is about the analyser a finding came from.
///
/// A policy is about ONE analyser at ONE version, and a finding from another
/// analyser is not a finding this policy says anything about. This matters
/// because the rules of two analysers can carry the same ids: a folder of
/// findings from twenty-five analysers holds many rules called MB001, and a
/// policy that answered for all of them would be answering about rules it
/// was never written for.
///
/// The empty analyser matches everything, and only the built-in policy has
/// one: a built-in policy has no analyser to be about, and it has no rules
/// either, so the question never comes up.
pub fn Analyser::covers_analyser(self : Analyser, tree : String) -> Bool {
  self.analyser == "" || self.analyser == tree
}

///|
/// What the policy says about a finding, if it says anything.
///
/// The first rule that matches wins, and the order is the priority: a rule
/// about a specific directory is written above a rule about the whole tree,
/// and a reader of the file can see that it is. Nothing is chosen by
/// measuring which rule is nearer -- the nearer one is the more specific one,
/// and a reader who disagrees can move a line.
///
/// None when no rule matches, and None is a fact: a finding the policy says
/// nothing about is a finding the policy does not cover, and it is not the
/// same as a finding it calls a false positive. A rate computed over the
/// findings the policy covers is a rate over those findings and not over all
/// of them.
pub fn Analyser::verdict_for(
  self : Analyser,
  tree : String,
  rule : String,
  path : String,
) -> String? {
  if !self.covers_analyser(tree) {
    return None
  }
  for entry in self.rules {
    if entry.rule == rule && directory_matches(entry.directory, path) {
      return Some(entry.verdict)
    }
  }
  None
}

///|
/// The policy as JSON: the form a reader can edit and hand back.
///
/// Every name the policy uses is written down, so the file is the policy and
/// not a pointer to one.
pub fn Analyser::to_json(self : Analyser) -> Json {
  let rules : Array[Json] = []
  for entry in self.rules {
    rules.push({
      "rule": entry.rule,
      "directory": entry.directory,
      "verdict": entry.verdict,
    })
  }
  {
    "format": ANALYSER_FORMAT,
    "analyser": self.analyser,
    "version": self.version,
    "false_positive_verdict": self.false_positive_verdict,
    "low_confidence_word": self.low_confidence_word,
    "rules": rules,
  }
}

///|
/// The reason a policy was refused, in the language the reader asked for.
///
/// The reader of a policy file is the person who edits it by hand, so the
/// reason is written in their language. The two readings live at the call
/// site, side by side, so that a reader of THIS file sees both at once and
/// a translator sees what is missing.
///
/// The choice is made here, in one place, rather than at each refusal: a
/// refusal that picks its language at the point of refusal is a refusal
/// that is English until somebody remembers to translate it.
fn refusal_word(lang : Lang, english : String, chinese : String) -> String {
  match lang {
    English => english
    Chinese => chinese
  }
}

///|
/// The policy read out of a file's JSON.
///
/// The format is asked for, and a file that does not say it is refused: a
/// policy written for another version of this file means rules this version
/// does not know how to read, and reading them by guesswork would classify
/// findings by rules nobody wrote down.
///
/// The analyser and the version are asked for too. A policy that names no
/// analyser is a policy about every analyser, and a policy whose version is
/// empty is a policy about no version in particular -- both are refused,
/// because a policy that does not say which analyser it is for cannot be
/// matched against a finding.
///
/// The reason a policy was refused is a sentence the reader reads, and the
/// reader of a policy file is the person who edits it by hand. So it is
/// written in the language asked for.
pub fn Analyser::from_json(
  path : String,
  json : Json,
  lang : Lang,
) -> AnalyserRead {
  let format = json_string(json, "format")
  if format != ANALYSER_FORMAT {
    return Rejected(
      refusal_word(
        lang,
        "it has to say which format it is (\"" +
        ANALYSER_FORMAT +
        "\"), and it did not say that",
        "它得说清自己是什么格式（「" +
        ANALYSER_FORMAT +
        "」），而它没有说。",
      ),
    )
  }
  let analyser = json_string(json, "analyser")
  if analyser == "" {
    return Rejected(
      refusal_word(
        lang, "it has to name the analyser it is for, and it named none", "它得说清自己是为哪个分析器写的，而它没有说。",
      ),
    )
  }
  let version = json_string(json, "version")
  if version == "" {
    return Rejected(
      refusal_word(
        lang, "it has to say which version of that analyser it is for, and it said none",
        "它得说清是为哪个版本的分析器写的，而它没有说。",
      ),
    )
  }
  let rules : Array[AnalyserRule] = []
  for item in json_array(json, "rules") {
    let rule = json_string(item, "rule")
    if rule == "" {
      return Rejected(
        refusal_word(
          lang, "a rule has no id, and a rule without an id is about nothing", "有一条规则没有编号，而没有编号的规则什么也不是。",
        ),
      )
    }
    let verdict = json_string(item, "verdict")
    if verdict == "" {
      return Rejected(
        refusal_word(
          lang,
          "the rule " +
          rule +
          " says no verdict, and a rule that says nothing judges nothing",
          "规则 " +
          rule +
          " 没有写判定，而什么都不写的规则什么也不判定。",
        ),
      )
    }
    rules.push({ rule, directory: json_string(item, "directory"), verdict, })
  }
  Accepted({
    analyser,
    version,
    rules,
    false_positive_verdict: json_string(json, "false_positive_verdict"),
    low_confidence_word: json_string(json, "low_confidence_word"),
    path,
  })
}

///|
/// Read an analyser policy from a file, with the reason if it cannot be.
///
/// The reason is carried rather than swallowed, because the caller is a
/// request from a person who typed something, and a person is owed an answer
/// rather than a line in the server's log. It is also printed: a file that
/// is not read is a file the operator has to go and look at, and "it did not
/// work" is not something anybody can act on.
///
/// A file that cannot be read and a file that cannot be understood are two
/// different facts and they are told apart: one is a path that is wrong, the
/// other is a policy this version does not speak.
pub async fn read_analyser_file(path : String, lang : Lang) -> AnalyserRead {
  let json = match read_data_text("analyser", path) {
    Some(json) => json
    None =>
      return Rejected(
        refusal_word(
          lang, "the file could not be read", "文件读不出来。",
        ),
      )
  }
  let read = Analyser::from_json(path, json, lang)
  match read {
    Accepted(_) => read
    Rejected(reason) => {
      eprintln(
        "error: analyser file \{path} is not a policy this version understands: \{reason}",
      )
      read
    }
  }
}
