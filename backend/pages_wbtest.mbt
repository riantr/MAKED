///| The Knowledge page's measurement, tested.
///
/// The measurement is added to the page and it does not replace it: the
/// page's own prose is the site's and the reader's, and the section is
/// MAKED's. A measurement that overwrote the page would be MAKED writing
/// the page, which is not what this project does.

///|
/// An estimate, as the measurement produces one.
fn an_effect() -> FalsePositiveEffect {
  {
    theta: 0.21234,
    se: 0.034,
    ci_lower: 0.145,
    ci_upper: 0.279,
    n_obs: 16,
    n_treated: 8,
    n_features: 1,
    treatment: "the round's confidence was low",
    outcome: "the finding was ruled false positive",
    confounders: ["class: bench"],
    balance: [],
    overlap: {
      overlaps: true,
      residual_variance: 0.25,
      propensity_min: 0.1,
      propensity_max: 0.9,
      reading: "The two groups overlap.",
    },
    sensitivity: {
      robustness_value: 3.5,
      lower: 0.1,
      upper: 0.32,
      reading: "A confounder would have to be stronger to flip this.",
      robust: true,
    },
  }
}

///|
/// A page of the ring, with the letter and the reader's correction given.
fn a_page(letter : String, corrected_body : String) -> Page {
  {
    slug: "knowledge",
    title: "Knowledge",
    letter,
    role: "the knowledge distiller",
    summary: "the knowledge distiller",
    body: "<p>The page's own words.</p>",
    in_navigation: true,
    sort: 4,
    title_zh: "知识",
    role_zh: "知识蒸馏者",
    summary_zh: "知识蒸馏者",
    body_zh: "<p>这一页自己的话。</p>",
    corrected_title: if corrected_body == "" {
      ""
    } else {
      "What the loop learned"
    },
    corrected_body,
    corrected_title_zh: "",
    corrected_body_zh: "",
    corrected_at: "",
  }
}

///|
/// The body a page's JSON carries.
fn body_of(json : Json) -> String {
  match json {
    Object(fields) =>
      match fields.get("body") {
        Some(String(text)) => text
        _ => ""
      }
    _ => ""
  }
}

///|
/// The Knowledge page carries the measurement, and the page's own words are
/// still there in front of it.
test "the Knowledge page carries the measurement" {
  let section = knowledge_section(Estimated(an_effect()))
  let json = a_page("K", "").to_json_measured(English, section)
  let body = body_of(json)
  assert_true(body.contains("The page's own words."))
  assert_true(body.contains("The measurement"))
  // The number on the page is the number the measurement carries, written
  // to three decimals: a person reads 0.212 and not 0.21234.
  assert_true(body.contains("the effect is 0.212,"))
  assert_true(body.contains("a standard error of 0.034"))
  assert_true(body.contains("the round's confidence was low"))
  assert_true(body.contains("class: bench"))
}

///|
/// The other four pages are about the ring and not about what the ledger
/// has learned.
test "the other pages do not carry the measurement" {
  let section = knowledge_section(Estimated(an_effect()))
  let json = a_page("M", "").to_json_measured(English, section)
  assert_eq(body_of(json), "<p>The page's own words.</p>")
}

///|
/// The measurement is added to the reader's correction rather than over
/// it: the correction is the reader's words, and they stay.
test "the measurement is added to the reader's correction" {
  let section = knowledge_section(Estimated(an_effect()))
  let json = a_page("K", "<p>The reader's own words.</p>").to_json_measured(
    English,
    section,
  )
  let body = body_of(json)
  assert_true(body.contains("The reader's own words."))
  assert_true(body.contains("The measurement"))
}

///|
/// A measurement that could not be made is carried with its reason: a page
/// that said nothing about it would leave the reader wondering whether
/// there was one.
test "a refused measurement is carried with its reason" {
  let section = knowledge_section(
    Refused({ reason: "Nothing has been adjudicated yet.", balance: [], }),
  )
  assert_true(section.contains("Nothing has been adjudicated yet."))
  assert_true(section.contains("It was not made"))
}

///|
/// The Chinese section is written again rather than translated, and it
/// carries the same numbers.
test "the Chinese section carries the same measurement" {
  let section = knowledge_section_zh(Estimated(an_effect()))
  assert_true(section.contains("这项测量"))
  assert_true(section.contains("0.212"))
  assert_true(section.contains("8"))
}

///|
/// A page with no measurement shows no measurement.
test "a page with no measurement shows none" {
  let json = a_page("K", "").to_json_measured(English, "")
  assert_eq(body_of(json), "<p>The page's own words.</p>")
}
