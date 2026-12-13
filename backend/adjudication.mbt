///| The adjudication: what the ledger says after the findings have been ruled on.
///
/// A finding enters the ledger as a document (see `findings.mbt`), and the
/// ruling on it is written over that document. This module reads the ruled
/// entries back and answers the question the whole flywheel is for: **is the
/// analyser's own confidence band worth anything?**
///
/// THE QUESTION, PRECISELY. The treatment is the round's confidence: a
/// finding the round was unsure about is treated, and a finding it was sure
/// about is not. The outcome is the ruling: was the finding called a false
/// positive? The effect is the difference the confidence band makes to that
/// chance, holding the finding's shape constant.
///
/// WHY NOT THE ROUND'S OWN VERDICT. The round's verdict is a function of the
/// round's own class -- measured over the 2026-12-12 round, a fixture was
/// never judged and an example was always "by design" -- so a measurement
/// over the round's labels would restate the corpus rather than say
/// anything about the confidence. The rulings are a separate reading, and
/// they are what the measurement is over.
///
/// WHY THE CLASS IS THE CONTROL AND THE SLOT IS NOT. The slot carries the
/// ruling: in the round that was measured, every "act" finding was ruled a
/// false positive, every "hold" finding was ruled by design, and every
/// "unveil" finding was ruled a true positive. Controlling for the slot
/// would be controlling for the outcome, and the estimate would be
/// arithmetic about nothing. The class does NOT carry the ruling -- a
/// benchmark is sometimes a false positive and sometimes a true one -- so
/// the class is what the measurement holds constant. The answer says how
/// many findings sat in each slot, so the reader can see for themselves
/// what the slot carries.
///
/// NOTHING HERE RUNS AN ANALYSER, AND NOTHING HERE ADJUDICATES. The rulings
/// are in the ledger because somebody put them there. This reads them and
/// does arithmetic.

///|
/// A finding the ledger holds, and the ruling on it.
///
/// Read out of the entry's body with the same front-matter reader the
/// round's reports are read with, so the fields mean the same thing in the
/// ledger as they do in the round.
#derive(Eq, Debug)
pub(all) struct AdjudicatedFinding {
  /// The entry the ruling was written on.
  entry_id : Int64
  /// The tree the finding is in.
  tree : String
  /// The path inside the tree.
  path : String
  /// The line the finding is about.
  line : Int32
  /// The rule that fired.
  rule : String
  /// The confidence the round gave it.
  confidence : String
  /// The round's own label for the site.
  class : String
  /// The slot the round said it drives.
  slot : String
  /// The ruling: the word that was written over the finding.
  ruling : String
  /// The analyser whose policy judged it.
  policy_analyser : String
  /// The word that policy uses for a false positive.
  false_positive_word : String
  /// The word that policy uses for a low confidence.
  low_confidence_word : String
}

///|
/// pub extend AdjudicatedFinding with Eq::{not_equal, equal}

///|
/// pub extend AdjudicatedFinding with Debug::{to_repr}

///|
/// A word and how many times it was used.
///
/// The counts travel as the words themselves, not as numbers: a reader who
/// is told "22 false positives" has to be able to ask "false positive by
/// which word, and what else was there", and a list of the words with their
/// counts is the answer to that.
#derive(Eq, Debug)
pub(all) struct CountedWord {
  /// The word.
  word : String
  /// How many times it was used.
  count : Int32
}

///|
/// pub extend CountedWord with Eq::{not_equal, equal}

///|
/// pub extend CountedWord with Debug::{to_repr}

///|
/// Count the words a list holds.
///
/// The order is the order they were first used, so the answer is the same
/// every time the same ledger is measured: a count that moved around
/// between two reads of the same data would be a number nobody could
/// compare with the one they saw yesterday.
pub fn counted_words(words : Array[String]) -> Array[CountedWord] {
  let counted : Array[CountedWord] = []
  for word in words {
    let mut found = false
    for one in counted {
      if one.word == word {
        found = true
      }
    }
    if !found {
      counted.push({ word, count: 1, })
    } else {
      let mut index = 0
      for one in counted {
        if one.word == word {
          counted[index] = { word, count: one.count + 1, }
        }
        index += 1
      }
    }
  }
  counted
}

///|
/// The word a counted list names, as JSON.
pub fn CountedWord::to_json(self : CountedWord) -> Json {
  { "word": self.word, "count": self.count }
}

///|
/// The finding an entry holds, if it has been ruled on.
///
/// None for an entry with no ruling: a finding nobody has judged yet is
/// not an adjudicated finding, and counting it as one would put a finding
/// with no opinion into a rate about opinions.
pub fn adjudicated_of(entry : Entry) -> AdjudicatedFinding? {
  let body = entry.body
  let ruling = match ruling_of(body) {
    Some(value) => value
    None => return None
  }
  Some({
    entry_id: entry.id,
    tree: field_of(body, "TREE"),
    path: field_of(body, "PATH"),
    line: @string.parse_int(field_of(body, "LINE")) catch {
      _ => 0
    },
    rule: field_of(body, "RULE"),
    confidence: field_of(body, "CONFIDENCE"),
    class: field_of(body, "CLASS"),
    slot: field_of(body, "SLOT"),
    ruling,
    policy_analyser: field_of(body, "POLICY"),
    false_positive_word: field_of(body, "FALSE_POSITIVE_WORD"),
    low_confidence_word: field_of(body, "LOW_CONFIDENCE_WORD"),
  })
}

///|
/// Every ruled-on finding a set of entries holds.
pub fn adjudicated_entries(entries : Array[Entry]) -> Array[AdjudicatedFinding] {
  let findings : Array[AdjudicatedFinding] = []
  for entry in entries {
    match adjudicated_of(entry) {
      Some(finding) => findings.push(finding)
      None => ()
    }
  }
  findings
}

///|
/// The effect of the round's confidence on the chance that a finding is
/// ruled a false positive.
///
/// The same shape as the document estimate in `causal.mbt`, because it is
/// the same question asked over a different population: the estimate, its
/// standard error, its interval, the variables that were controlled for,
/// how well the two groups balance on each of them, whether they overlap
/// at all, and how wrong the estimate could be because of something the
/// controls did not include.
#derive(Debug)
pub(all) struct FalsePositiveEffect {
  theta : Double
  se : Double
  ci_lower : Double
  ci_upper : Double
  n_obs : Int32
  n_treated : Int32
  n_features : Int32
  /// The name of the treatment, so the reader knows what was treated.
  treatment : String
  /// The name of the outcome, so the reader knows what was measured.
  outcome : String
  /// The variables that were controlled for, named.
  confounders : Array[String]
  /// The balance of each of them between the two groups.
  balance : Array[BalanceRow]
  /// Whether the two groups overlap at all, and how much.
  overlap : Overlap
  /// The sensitivity of the estimate to an unobserved confounder.
  sensitivity : Sensitivity
}

///|
/// pub extend FalsePositiveEffect with Debug::{to_repr}

///|
/// A refusal that says the ledger cannot answer the question.
///
/// The reason carries the evidence with it where there is evidence to
/// carry: a balance travels with a refusal about the groups, exactly as it
/// does in `causal.mbt`.
#derive(Debug)
pub(all) struct AdjudicationRefusal {
  /// Why the estimate was not made, in words.
  reason : String
  /// The balance of the two groups, where there is one to report.
  balance : Array[BalanceRow]
}

///|
/// pub extend AdjudicationRefusal with Debug::{to_repr}

///|
/// The result of the measurement: an estimate, or a refusal.
pub(all) enum AdjudicationOutcome {
  Estimated(FalsePositiveEffect)
  Refused(AdjudicationRefusal)
}

///|
/// The name of the treatment, in the language asked for.
///
/// The band is named by the word the policy uses, because the word is the
/// analyser's own and MAKED does not translate it: a reader who is told
/// "the confidence was low" has to be able to go and look for "low".
pub fn confidence_treatment_name(word : String, lang : Lang) -> String {
  lang.pick(
    "the round's confidence was " + word,
    "这一轮的置信度是 " + word,
  )
}

///|
/// The name of the outcome, in the language asked for.
pub fn false_positive_outcome_name(word : String, lang : Lang) -> String {
  lang.pick(
    "the finding was ruled " + word,
    "这个发现被判为「" + word + "」",
  )
}

///|
/// The name of one controlled variable, in the language asked for.
///
/// The control is MAKED's -- the shape of the finding -- and the class word
/// is the round's own, so it is not translated. A half-translated control
/// name would be a claim about the round's words that this module cannot
/// make.
pub fn class_control_name(word : String, lang : Lang) -> String {
  lang.pick("class: " + word, "类别：" + word)
}

///|
/// The classes the findings carry, in a fixed order.
///
/// Sorted, so that the same set of findings gives the same controls in the
/// same order however the ledger happens to be ordered.
fn class_names(findings : Array[AdjudicatedFinding]) -> Array[String] {
  let names : Array[String] = []
  for finding in findings {
    if !names.contains(finding.class) {
      names.push(finding.class)
    }
  }
  names.sort_by(fn(a, b) { compare_paths(a, b) })
  names
}

///|
/// How many of the findings carry a class.
fn class_count(findings : Array[AdjudicatedFinding], name : String) -> Int32 {
  let mut n = 0
  for finding in findings {
    if finding.class == name {
      n += 1
    }
  }
  n
}

///|
/// The class the measurement leaves out of the controls.
///
/// The most common one: the reference class. One class is left out because
/// a set of indicators for every class would be the same information said
/// twice, and a model that has one column too many is a model that can fit
/// a difference that is not there.
fn reference_class(findings : Array[AdjudicatedFinding]) -> String {
  let mut reference = ""
  let mut most = 0
  for name in class_names(findings) {
    let n = class_count(findings, name)
    if n > most {
      reference = name
      most = n
    }
  }
  reference
}

///|
/// The classes the measurement holds constant.
fn control_classes(findings : Array[AdjudicatedFinding]) -> Array[String] {
  let reference = reference_class(findings)
  let controls : Array[String] = []
  for name in class_names(findings) {
    if name != reference {
      controls.push(name)
    }
  }
  controls
}

///|
/// Measure the false-positive rate over the adjudicated findings.
///
/// Refuses rather than guesses. A ledger with nothing adjudicated, a
/// ledger too small to estimate over, a ledger where every finding is
/// treated or none is, a ledger whose entries were judged under two
/// different vocabularies, and a pair of groups that do not overlap are
/// five different facts, and each of them is refused with its own reason.
pub fn estimate_false_positive_rate(
  findings : Array[AdjudicatedFinding],
  lang : Lang,
) -> AdjudicationOutcome {
  let n = findings.length()
  if n == 0 {
    return Refused({
      reason: match lang {
        English =>
          "Nothing has been adjudicated yet: the ledger holds no finding with a ruling on it, so there is nothing to measure."
        Chinese =>
          "还没有任何判定：账本里没有带判定的发现，因此没有可以测量的东西。"
      },
      balance: [],
    })
  }

  // The words the counts are made by, and whether the ledger agrees on them.
  //
  // Two policies can judge the same round and use different words, and a
  // count made by two words is not a count. The finding that disagrees is
  // named in the refusal, because "the ledger holds two vocabularies" is
  // not something a reader can act on.
  let false_positive_word = findings[0].false_positive_word
  let low_confidence_word = findings[0].low_confidence_word
  let disagreeing : Array[String] = []
  for finding in findings {
    if finding.false_positive_word != false_positive_word ||
      finding.low_confidence_word != low_confidence_word {
      if !disagreeing.contains(finding.policy_analyser) {
        disagreeing.push(finding.policy_analyser)
      }
    }
  }
  if disagreeing.length() > 0 {
    return Refused({
      reason: match lang {
        English =>
          "The findings in the ledger were judged under more than one vocabulary: " +
          disagreeing.join(", ") +
          ". Measure one analyser at a time, as ?analyser=<name>."
        Chinese =>
          "账本里的发现是在不止一套词汇下判定的：" +
          disagreeing.join("、") +
          "。请一次只测一个分析器，用 ?analyser=<名字>。"
      },
      balance: [],
    })
  }
  if false_positive_word == "" {
    return Refused({
      reason: match lang {
        English =>
          "The findings in the ledger name no word for a false positive, so there is nothing to count."
        Chinese =>
          "账本里的发现没有说出哪个词表示误报，因此没有可以数的东西。"
      },
      balance: [],
    })
  }
  if low_confidence_word == "" {
    return Refused({
      reason: match lang {
        English =>
          "The findings in the ledger name no word for a low confidence, so there is no treated group to compare."
        Chinese =>
          "账本里的发现没有说出哪个词表示低置信度，因此没有可以比较的处理组。"
      },
      balance: [],
    })
  }
  if n < 10 {
    return Refused({
      reason: match lang {
        English =>
          "Only " +
          n.to_string() +
          " findings have been adjudicated; a causal estimate needs at least 10 to mean anything."
        Chinese =>
          "只有" +
          n.to_string() +
          "个发现被判定过；因果估计至少需要10个才有意义。"
      },
      balance: [],
    })
  }

  // The treatment and the outcome.
  let d : Array[Double] = []
  let y : Array[Double] = []
  let mut n_treated = 0
  for finding in findings {
    let treated = if finding.confidence == low_confidence_word {
      1.0
    } else {
      0.0
    }
    if treated > 0.5 {
      n_treated += 1
    }
    d.push(treated)
    y.push(if finding.ruling == false_positive_word { 1.0 } else { 0.0 })
  }
  if n_treated == 0 {
    return Refused({
      reason: match lang {
        English =>
          "None of the " +
          n.to_string() +
          " adjudicated findings carries the confidence \"" +
          low_confidence_word +
          "\", so there is no contrast to estimate."
        Chinese =>
          n.to_string() +
          "个被判定过的发现里没有哪一个的置信度是「" +
          low_confidence_word +
          "」，因此没有可供估计的对照。"
      },
      balance: [],
    })
  }
  if n_treated == n {
    return Refused({
      reason: match lang {
        English =>
          "Every one of the " +
          n.to_string() +
          " adjudicated findings carries the confidence \"" +
          low_confidence_word +
          "\", so there is no contrast to estimate."
        Chinese =>
          n.to_string() +
          "个被判定过的发现全都带着「" +
          low_confidence_word +
          "」这一档置信度，因此没有可供估计的对照。"
      },
      balance: [],
    })
  }

  // The controls: the shape of the finding, held constant.
  let controls = control_classes(findings)
  let p = controls.length()
  if p == 0 {
    return Refused({
      reason: match lang {
        English =>
          "Every adjudicated finding is of the same class, so there is nothing to hold constant and the estimate would be a difference of two averages and nothing more."
        Chinese =>
          "每个被判定过的发现都属于同一个类别，因此没有可以固定住的东西；这个估计只会是两个平均数之差，别无其他。"
      },
      balance: [],
    })
  }
  let x_flat : Array[Double] = []
  for finding in findings {
    for control in controls {
      x_flat.push(if finding.class == control { 1.0 } else { 0.0 })
    }
  }

  let x = @dml.Matrix::from_array(x_flat, n, p)
  let data = @dml.DoubleMLData::new(x, y, d)

  // The propensity model is a logistic regression because the treatment is
  // binary and its prediction is a probability; the outcome model is the
  // port's default, because the outcome is a number.
  let model = @dml.DoubleMLPLR::new(
    data,
    n_folds=2,
    n_rep=1,
    seed=42,
    learner_m=propensity_learner(),
  ).fit()

  let theta = model.coef()
  let se = model.se()
  let (ci_lower, ci_upper) = model.confint()

  let labels = controls.map(fn(control) { class_control_name(control, lang) })
  let balance = balance_of(x_flat, d, n, p, labels)
  let overlap = overlap_of(model, d, lang)

  // Two groups that do not overlap cannot support an estimate. The fit still
  // returns one, and the fit's standard error is the arithmetic saying
  // there is nothing to measure. The balance travels with the refusal: it
  // is the evidence for it.
  if !overlap.overlaps {
    return Refused({ reason: overlap.reading, balance, })
  }

  let sensitivity = sensitivity_of(model, theta, ci_lower, ci_upper, lang)

  Estimated({
    theta,
    se,
    ci_lower,
    ci_upper,
    n_obs: n,
    n_treated,
    n_features: p,
    treatment: confidence_treatment_name(low_confidence_word, lang),
    outcome: false_positive_outcome_name(false_positive_word, lang),
    confounders: labels,
    balance,
    overlap,
    sensitivity,
  })
}

///|
/// The effect, as the answer carries it.
pub fn FalsePositiveEffect::to_json(self : FalsePositiveEffect) -> Json {
  {
    "theta": self.theta,
    "se": self.se,
    "ci_lower": self.ci_lower,
    "ci_upper": self.ci_upper,
    "n_obs": self.n_obs,
    "n_treated": self.n_treated,
    "n_features": self.n_features,
    "treatment": self.treatment,
    "outcome": self.outcome,
    "confounders": self.confounders,
    "balance": [..self.balance.map(fn(row) { row.to_json() })],
    "overlap": self.overlap.to_json(),
    "sensitivity": self.sensitivity.to_json(),
  }
}

///|
/// The refusal, as the answer carries it.
pub fn AdjudicationRefusal::to_json(self : AdjudicationRefusal) -> Json {
  {
    "theta": Json::null(),
    "reason": self.reason,
    "balance": [..self.balance.map(fn(row) { row.to_json() })],
  }
}

///|
/// The measurement, as the answer carries it.
///
/// The same shape as the document estimate's answer, for the same reason: a
/// panel that shows two numbers has to show them the same way, and a
/// refusal has to be a refusal -- it says why in words, and it does not
/// carry a theta, because a theta of zero next to no data is a finding
/// nobody made.
pub fn AdjudicationOutcome::to_json(
  self : AdjudicationOutcome,
  lang : Lang,
) -> Json {
  match self {
    Estimated(effect) => {
      let body = effect.to_json()
      match body {
        Object(fields) => {
          let out = fields.copy()
          out["refused"] = Json::string("")
          out["reason"] = Json::string("")
          Json::object(out)
        }
        _ => body
      }
    }
    Refused(refusal) =>
      {
        "refused": match lang {
          English => "the estimate was not made"
          Chinese => "没有做出估计"
        },
        "reason": refusal.reason,
        "theta": Json::null(),
        "se": Json::null(),
        "ci_lower": Json::null(),
        "ci_upper": Json::null(),
        "n_obs": 0,
        "n_treated": 0,
        "n_features": 0,
        "treatment": "",
        "outcome": "",
        "confounders": [],
        "balance": [..refusal.balance.map(fn(row) { row.to_json() })],
      }
  }
}
