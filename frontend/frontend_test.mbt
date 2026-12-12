///| Frontend tests.
///
/// MoonBit compiles a `_test.mbt` file as a *blackbox* package: it can see
/// `pub` items and nothing else, and it wants every cross-file name qualified
/// as `@frontend.<name>` (an unqualified name is a `test_unqualified_package`
/// warning). That is why `slug_of`, `nodes`, `node_xy`, `node_percent`, `CX`,
/// `CY` and `RING_R` are `pub` in the sources despite nothing calling them.
///
/// These cover the logic that fails *silently* rather than loudly:
///
///   - `slug_of` decides which page a URL shows. If it stops stripping the
///     leading slash, deep links render the not-found view with no error.
///   - `decode_pages` is total by design: a missing field falls back rather
///     than raising, so a backend change would otherwise show up as a blank
///     page instead of a failure.
///   - the ring geometry. The order M -> D -> E -> A -> K is inherited from
///     the logo, and a plausible "tidying" into spelling order would still
///     produce five evenly spaced nodes that merely look wrong.

///|
fn page(
  slug : String,
  letter : String,
  sort : Int32,
  nav : Bool,
) -> @frontend.Page {
  {
    slug,
    title: slug,
    letter,
    role: "role",
    summary: "summary",
    body: "<p>body</p>",
    in_navigation: nav,
    sort,
    corrected: false,
    corrected_at: "",
  }
}

///|
/// Parse a `node_percent` component back to a number.
///
/// The `chars=` label is not optional: `String::trim_end` is declared
/// `(String, chars? : StringView)`, but passing that argument positionally is
/// rejected with "requires 1 positional arguments, but is given 2" -- method
/// call and `String::trim_end(s, ..)` alike. Only the labelled form compiles.
fn percent_of(value : String) -> Double {
  @string.parse_double(value.trim_end(chars="%")) catch {
    _ => -1.0
  }
}

///|
/// The five node centres in SVG coordinates, read off the original mark: M at
/// the top, then clockwise to D on the right, E at the lower right, A at the
/// lower left, and K on the left.
///
/// These are literals on purpose. Recomputing them from `CX`, `CY`, `RING_R`
/// and the angle formula would only restate the implementation: shrinking the
/// radius to 64 leaves both the nodes and the recomputed expectation moving
/// together, and the test stays green while the mark stops matching the
/// original. A mutation check is what caught that -- the first version of this
/// file compared the node distance against `RING_R` and survived.
fn expected_centres() -> Array[(Int32, Int32)] {
  [
    (100, 32), // M, top
    (165, 79), // D, right
    (140, 155), // E, lower right
    (60, 155), // A, lower left
    (35, 79), // K, left
  ]
}

///|
/// The viewBox edge, as a literal for the same reason as `expected_centres`.
const VIEW_EDGE : Double = 200.0

///|
/// The ring radius the original mark uses, also as a literal.
const EXPECTED_RING_R : Double = 68.0

///|
test "slug_of maps urls to page slugs" {
  assert_eq(@frontend.slug_of("/"), "index")
  assert_eq(@frontend.slug_of("/index"), "index")
  assert_eq(@frontend.slug_of("/about"), "about")
  assert_eq(@frontend.slug_of("/knowledge"), "knowledge")
  // No leading slash at all still resolves rather than returning "".
  assert_eq(@frontend.slug_of("about"), "about")
  // An unmapped path must reach the not-found view under its own name rather
  // than collapsing into the index.
  assert_eq(@frontend.slug_of("/nope"), "nope")
}

///|
test "navigation keeps ring order and drops non-nav pages" {
  let pages = [
    page("index", "", -1, false),
    page("model", "M", 0, true),
    page("data", "D", 1, true),
    page("experience", "E", 2, true),
    page("attack", "A", 3, true),
    page("knowledge", "K", 4, true),
    page("tutorial", "", 5, true),
  ]
  let nav = @frontend.navigation(pages)
  assert_eq(nav.map(fn(p) { p.slug }), [
    "model", "data", "experience", "attack", "knowledge", "tutorial",
  ])
  // The ring order specifically: not the order the name is spelled.
  assert_eq(nav.filter(fn(p) { p.letter != "" }).map(fn(p) { p.letter }), [
    "M", "D", "E", "A", "K",
  ])
}

///|
test "find_page looks up by slug and returns None when absent" {
  let pages = [page("about", "", 0, true), page("tasks", "", 1, true)]
  assert_true(@frontend.find_page(pages, "about") is Some(_))
  assert_true(@frontend.find_page(pages, "nope") is None)
}

///|
test "decode_pages reads the backend payload" {
  let json : Json = {
    "pages": [
      {
        "slug": "model",
        "title": "Model",
        "letter": "M",
        "role": "the model formulator",
        "summary": "s",
        "body": "<p>b</p>",
        "in_navigation": true,
        "sort": 0,
      },
      {
        "slug": "about",
        "title": "About",
        "letter": "",
        "role": "",
        "summary": "what this is",
        "body": "<p>a</p>",
        "in_navigation": true,
        "sort": 6,
      },
    ],
  }
  let pages = @frontend.decode_pages(json)
  assert_eq(pages.length(), 2)
  assert_eq(pages[0].slug, "model")
  assert_eq(pages[0].letter, "M")
  assert_true(pages[0].in_navigation)
  assert_eq(pages[1].slug, "about")
  assert_eq(pages[1].letter, "")
  assert_eq(pages[1].sort, 6)
}

///|
test "decode_pages survives malformed payloads without raising" {
  // The accessors are total on purpose. A backend that drops a field should
  // render a degraded page, not blank the whole site.
  // `Json::empty_object()` rather than `{}`: a bare `{}` is ambiguous among
  // four things, Map included.
  assert_eq(@frontend.decode_pages(Json::empty_object()).length(), 0)
  let wrong_shape : Json = { "pages": "not-an-array" }
  assert_eq(@frontend.decode_pages(wrong_shape).length(), 0)
  let partial : Json = { "pages": [{ "slug": "x" }] }
  let pages = @frontend.decode_pages(partial)
  assert_eq(pages.length(), 1)
  assert_eq(pages[0].slug, "x")
  // Everything absent takes the documented fallback.
  assert_eq(pages[0].title, "")
  assert_eq(pages[0].letter, "")
  assert_true(!pages[0].in_navigation)
  assert_eq(pages[0].sort, 0)
}

///|
test "ring node centres are where the mark puts them" {
  // This is the geometry the logo depends on. Asserting the coordinates
  // outright catches a trig error, a wrong radius or a flipped start angle --
  // all of which still draw five evenly spaced dots and merely look wrong.
  let expected = expected_centres()
  assert_eq(expected.length(), 5)
  for i in 0..<5 {
    let (x, y) = @frontend.node_xy(i)
    let (ex, ey) = expected[i]
    assert_eq((x, y), (ex, ey))
  }
}

///|
test "ring nodes lie on the radius of the original mark" {
  for i in 0..<5 {
    let (x, y) = @frontend.node_xy(i)
    // Centre at (100, 100) -- again literal rather than `CX`/`CY`.
    let dx = (x - 100).to_double()
    let dy = (y - 100).to_double()
    let distance = (dx * dx + dy * dy).sqrt()
    // Integer rounding puts each node within a pixel of the ring.
    assert_true((distance - EXPECTED_RING_R).abs() <= 1.0)
  }
}

///|
test "ring percentages scale the svg coordinates into 0..100" {
  // The overlay is positioned in percentages, so a wrong divisor or a missing
  // *100 is invisible in the SVG and shows up as letters sitting off their
  // nodes. Compared against the node's own centre, not merely against the
  // 0..100 range: a value that was already small would still pass a range
  // check with the scale dropped.
  for i in 0..<5 {
    let (x, y) = @frontend.node_xy(i)
    let (left, top) = @frontend.node_percent(i)
    assert_true(left.has_suffix("%"))
    assert_true(top.has_suffix("%"))
    assert_true(
      (percent_of(left) - x.to_double() * 100.0 / VIEW_EDGE).abs() <= 0.5,
    )
    assert_true(
      (percent_of(top) - y.to_double() * 100.0 / VIEW_EDGE).abs() <= 0.5,
    )
  }
  // Node 0 is the top node, so its vertical offset must be above the middle.
  let (_, top0) = @frontend.node_percent(0)
  assert_true(percent_of(top0) < 50.0)
}

///|
test "the ring uses the letters and colours of the original logo" {
  let ring = @frontend.nodes()
  assert_eq(ring.map(fn(n) { n.0 }), ["M", "D", "E", "A", "K"])
  assert_eq(ring.map(fn(n) { n.1 }), [
    "#2c3e9e", "#27ae60", "#e74c3c", "#f1c40f", "#7f8c8d",
  ])
}

///|
test "decode_loop_status reads the backend loop payload" {
  let json : Json = {
    "current_domain": "M",
    "current_title": "Model",
    "current_position": "Standing",
    "current_position_label": "Standing",
    "current_gloss": "The person stands with both feet on the ground...",
    "next_domain": "D",
    "drive_slot": "Co-being",
    "history_length": 0,
    "history": [],
  }
  let status = @frontend.decode_loop_status(json)
  assert_eq(status.current_domain, "M")
  assert_eq(status.current_title, "Model")
  assert_eq(status.current_position, "Standing")
  assert_eq(status.next_domain, "D")
  assert_eq(status.drive_slot, "Co-being")
  assert_eq(status.history_length, 0)
  assert_eq(status.history.length(), 0)
}

///|
test "decode_loop_status reads history events" {
  let json : Json = {
    "current_domain": "D",
    "current_title": "Data",
    "current_position": "Encounter",
    "current_position_label": "Encounter",
    "current_gloss": "Unavoidably, the person encounters the other...",
    "next_domain": "E",
    "drive_slot": "Feedback",
    "history_length": 1,
    "history": [
      {
        "domain": "M",
        "slot": "Co-being",
        "outcome": "No-way",
        "detail": "No road from Standing through Co-being",
        "position": "Standing",
        "position_label": "Standing",
      },
    ],
  }
  let status = @frontend.decode_loop_status(json)
  assert_eq(status.history_length, 1)
  assert_eq(status.history.length(), 1)
  let event = status.history[0]
  assert_eq(event.domain, "M")
  assert_eq(event.slot, "Co-being")
  assert_eq(event.outcome, "No-way")
  assert_eq(event.position, "Standing")
}

///|
test "decode_loop_status survives malformed payloads" {
  // Empty object should give defaults
  let empty = @frontend.decode_loop_status(Json::empty_object())
  assert_eq(empty.current_domain, "")
  assert_eq(empty.history_length, 0)
  assert_eq(empty.history.length(), 0)
  // Missing history array should give empty array
  let no_history : Json = { "current_domain": "M", "history_length": 5 }
  let status = @frontend.decode_loop_status(no_history)
  assert_eq(status.current_domain, "M")
  assert_eq(status.history_length, 5)
  assert_eq(status.history.length(), 0)
}

///|
/// The shape the backend actually sends, captured from a running server.
///
/// It is pasted here rather than built up field by field so that a change to
/// the backend's `open_slots` encoding fails here instead of silently
/// decoding to an empty list -- which would put every slot back to "no edge
/// here" and look like a model that cannot move.
test "decode_loop_status reads the reasons a step may do nothing" {
  let json : Json = {
    "current_domain": "M",
    "current_position": "Standing",
    "drive_slot": "Action",
    "drive_slot_name": "act",
    "blocked": false,
    "undecided": false,
    "open_slots": [
      {
        "name": "act",
        "designation": "Action",
        "outcome": "Moved",
        "outcome_kind": "moved",
        "targets": [["Freedom"]],
      },
    ],
    "history_length": 0,
  }
  let status = @frontend.decode_loop_status(json)
  assert_eq(status.drive_slot_name, "act")
  assert_true(!status.blocked)
  assert_true(!status.undecided)
  assert_eq(status.open_slots.length(), 1)
  let open = status.open_slots[0]
  assert_eq(open.name, "act")
  assert_eq(open.outcome, "Moved")
  assert_eq(open.outcome_kind, "moved")
  // `targets` is a list of one-element lists; the reader keeps the destination.
  assert_eq(open.targets.length(), 1)
  assert_eq(open.targets[0], "Freedom")
}

///|
/// `assert_eq` against `None` would require `OpenSlot: Debug`, which the
/// production type does not derive for a test's convenience. Match instead.
fn absent(v : @frontend.OpenSlot?) -> Bool {
  match v {
    Some(_) => false
    None => true
  }
}

///|
test "a blocked position with no open slots decodes as such" {
  let json : Json = {
    "current_domain": "M",
    "blocked": true,
    "undecided": false,
    "open_slots": [],
  }
  let status = @frontend.decode_loop_status(json)
  assert_true(status.blocked)
  assert_eq(status.open_slots.length(), 0)
  assert_true(absent(@frontend.find_open_slot(status, "act")))
}

///|
test "find_open_slot distinguishes the slots the table offers from those it does not" {
  let json : Json = {
    "open_slots": [
      {
        "name": "cobeing",
        "designation": "Co-being",
        "outcome": "Undecided",
        "outcome_kind": "open",
        "targets": [],
      },
      {
        "name": "act",
        "designation": "Action",
        "outcome": "Moved",
        "outcome_kind": "moved",
        "targets": [["Freedom"]],
      },
    ],
  }
  let status = @frontend.decode_loop_status(json)
  match @frontend.find_open_slot(status, "act") {
    Some(s) => assert_eq(s.outcome, "Moved")
    None => assert_true(false)
  }
  match @frontend.find_open_slot(status, "cobeing") {
    Some(s) => assert_eq(s.outcome, "Undecided")
    None => assert_true(false)
  }
  // A slot with no outgoing edge here must be absent, not defaulted.
  assert_true(absent(@frontend.find_open_slot(status, "hold")))
}

///|
/// The way out of a position the model declined to decide.
///
/// The slot the model declined at carries the candidates it would have
/// chosen between. The panel turns them into buttons, and the reader picks
/// one. Without this the run is stuck: the slot is there, it says
/// "Undecided", and every click through it lands nowhere.
test "the undecided slot is found, with the candidates it offers" {
  let json : Json = {
    "current_domain": "M",
    "undecided": true,
    "open_slots": [
      {
        "name": "act",
        "designation": "Action",
        "outcome": "Moved",
        "outcome_kind": "moved",
        "targets": [["Freedom"]],
      },
      {
        "name": "occasion",
        "designation": "Situation",
        "outcome": "Undecided",
        "outcome_kind": "open",
        "targets": [["Urgency"], ["Alienation"]],
      },
    ],
  }
  let status = @frontend.decode_loop_status(json)
  match @frontend.find_undecided_slot(status) {
    Some(open) => {
      assert_eq(open.name, "occasion")
      assert_eq(open.designation, "Situation")
      assert_eq(open.outcome, "Undecided")
      assert_eq(open.outcome_kind, "open")
      assert_eq(open.targets.length(), 2)
      assert_eq(open.targets[0], "Urgency")
      assert_eq(open.targets[1], "Alienation")
    }
    None => assert_true(false)
  }
}

///|
/// The way out is found by the outcome's *kind*, not by the word "Undecided".
///
/// The label is the part a model file is meant to be able to change, so a
/// client that matches on the label stops working the day somebody renames
/// a model. The kind is the part that means "the model would not choose".
///
/// Both directions are checked, because either one alone would pass: a
/// renamed label must still be found, and a slot that merely happens to be
/// called "Undecided" must not be mistaken for a way out.
test "the way out is found by the outcome's kind, not by its label" {
  // The label says something else entirely, and the kind says "open": it is
  // still the way out.
  let renamed : Json = {
    "open_slots": [
      {
        "name": "occasion",
        "designation": "Situation",
        "outcome": "The model is thinking",
        "outcome_kind": "open",
        "targets": [["Urgency"], ["Alienation"]],
      },
    ],
  }
  let status = @frontend.decode_loop_status(renamed)
  match @frontend.find_undecided_slot(status) {
    Some(open) => assert_eq(open.name, "occasion")
    None => assert_true(false)
  }
  // The label says "Undecided" and the kind says it is an ordinary move: it
  // is not a way out, and offering it as one would send the reader down a
  // road the model never offered.
  let mislabelled : Json = {
    "open_slots": [
      {
        "name": "act",
        "designation": "Action",
        "outcome": "Undecided",
        "outcome_kind": "moved",
        "targets": [["Freedom"]],
      },
    ],
  }
  let other = @frontend.decode_loop_status(mislabelled)
  assert_true(absent(@frontend.find_undecided_slot(other)))
}

///|
/// A position the table did decide about has no way out to offer, and the
/// panel must not show one.
test "a decided position offers no way out" {
  let json : Json = {
    "current_domain": "M",
    "undecided": false,
    "open_slots": [
      {
        "name": "act",
        "designation": "Action",
        "outcome": "Moved",
        "targets": [["Freedom"]],
      },
    ],
  }
  let status = @frontend.decode_loop_status(json)
  assert_true(absent(@frontend.find_undecided_slot(status)))
}

///|
test "decode_slots reads the backend's slot list instead of a hard-coded one" {
  let json : Json = {
    "slots": [
      {
        "name": "occasion",
        "designation": "Situation",
        "gloss": "a giving not initiated",
      },
      {
        "name": "unveil",
        "designation": "Unveiling",
        "gloss": "unveiling and concealing",
      },
    ],
  }
  let slots = @frontend.decode_slots(json)
  assert_eq(slots.length(), 2)
  assert_eq(slots[0].name, "occasion")
  assert_eq(slots[0].designation, "Situation")
  assert_eq(slots[1].name, "unveil")
  // The slug is what POST /api/loop/step/:slot takes, so it must survive.
  assert_eq(slots[1].name, "unveil")
}

///|
test "decode_slots survives a payload with no slots array" {
  assert_eq(@frontend.decode_slots(Json::empty_object()).length(), 0)
}

///|
/// The panel is rendered from one response. This is the contract that replaced
/// the three-hop request chain: the loop status and the slot vocabulary arrive
/// in the same payload, so a client never has to fetch the vocabulary first and
/// wait on it before asking for the status.
test "one status payload decodes both the position and the slot vocabulary" {
  let json : Json = {
    "current_domain": "M",
    "current_position": "Standing",
    "blocked": false,
    "undecided": false,
    "open_slots": [
      {
        "name": "act",
        "designation": "Action",
        "outcome": "Moved",
        "targets": [["Freedom"]],
      },
    ],
    "slots": [
      { "name": "act", "designation": "Action", "gloss": "acting" },
      { "name": "hold", "designation": "Holding", "gloss": "holding" },
      { "name": "cobeing", "designation": "Co-being", "gloss": "staying" },
    ],
  }
  let status = @frontend.decode_loop_status(json)
  let slots = @frontend.decode_slots(json)
  assert_eq(status.current_position, "Standing")
  assert_eq(status.open_slots.length(), 1)
  assert_eq(slots.length(), 3)
  // The two decoders are independent views of one payload, so a slot named in
  // `open_slots` has to match the slot of the same name in `slots`.
  let live = @frontend.find_open_slot(status, "act")
  match live {
    Some(open) => assert_eq(open.designation, "Action")
    None => assert_true(false)
  }
  assert_eq(slots[1].name, "hold")
}

///|
fn bare_model() -> @frontend.Model {
  {
    pages: [],
    current: "index",
    loaded: true,
    error: "",
    page_editing: "",
    page_draft_title: "",
    page_draft_body: "",
    page_error: "",
    page_notice: "",
    loop_status: None,
    loop_error: "",
    slots: [],
    research_documents: [],
    research_triggers: [],
    research_error: "",
    research_corpus_source: "",
    research_notice: "",
    research_corpus_kind: "arxiv",
    research_corpus_input: "",
    research_corpus_max: "20",
    research_total: 0,
    research_capped: false,
    research_corpus_editing: false,
    research_corpus_error: "",
    research_corpus_notice: "",
    research_config: None,
    research_config_path: "",
    research_config_text: "",
    research_config_error: "",
    research_config_notice: "",
    causal_result: None,
    causal_error: "",
    society: None,
    society_error: "",
    entries: [],
    entry_domains: ["M", "D", "E", "A", "K"],
    draft_domain: "",
    draft_title: "",
    draft_body: "",
    entry_editing: 0,
    workspace_error: "",
    workspace_notice: "",
    sessions: [],
    active_session: @frontend.empty_session(),
    session_path: [],
    session_others: [],
    session_summary: "",
    session_metrics: @frontend.empty_metric_report(),
    session_error: "",
    session_notice: "",
    session_name_draft: "",
    session_rename_draft: "",
    session_delete_pending: 0,
    machines: [],
    machine_directory: "",
    machine_path: "",
    machine_error: "",
    machine_notice: "",
    lang: @frontend.UiLang::english(),
  }
}

///|
/// The words of the interface, in English.
fn en() -> @frontend.Chrome {
  @frontend.chrome(@frontend.UiLang::english())
}

///|
/// The words of the interface, in Chinese.
fn zh() -> @frontend.Chrome {
  @frontend.chrome(@frontend.UiLang::chinese())
}

///|
test "Model Eq distinguishes the workspace fields" {
  // rabbita drops an update whose new model compares equal to the old one
  // (see the note on the Some/None test below). A workspace field that
  // compared equal would be a field the screen silently refuses to show.
  let m = bare_model()
  assert_true(!Eq::equal(m, { ..m, draft_title: "a model", }))
  assert_true(!Eq::equal(m, { ..m, draft_body: "what happened", }))
  assert_true(!Eq::equal(m, { ..m, draft_domain: "M", }))
  assert_true(!Eq::equal(m, { ..m, workspace_error: "refused", }))
  assert_true(!Eq::equal(m, { ..m, workspace_notice: "saved", }))
  assert_true(!Eq::equal(m, { ..m, entry_domains: ["M"], }))
}

///|
test "Model Eq distinguishes one entry from none" {
  // The entry list is the other half of the workspace: if adding a record
  // compared equal to an empty list, the save would land on the server and
  // never reach the screen.
  let m = bare_model()
  let entry : @frontend.Entry = {
    id: 1,
    domain: "M",
    title: "a model",
    body: "",
    created_at: "2026-10-19 00:00:00",
  }
  assert_true(!Eq::equal(m, { ..m, entries: [entry], }))
}

///|
test "Model Eq distinguishes a scalar field change" {
  let m = bare_model()
  assert_true(!Eq::equal(m, { ..m, current: "tutorial", }))
}

///|
test "Model Eq distinguishes Some(status) from None" {
  // rabbita gates every re-render on `Eq::equal(old_model, new_model)`
  // (rabbita/incremental.mbt: create_state_machine -> duplix.recompute). If a
  // changed field compares equal, the whole update is dropped and the view
  // silently keeps showing the previous state -- with no error anywhere.
  let payload : Json = {
    "current_domain": "M",
    "current_position": "Standing",
    "drive_slot": "Action",
    "history_length": 0,
    "history": [],
  }
  let with_status = {
    ..bare_model(),
    loop_status: Some(@frontend.decode_loop_status(payload)),
  }
  assert_true(!Eq::equal(with_status, bare_model()))
}

///|
test "Model Eq distinguishes two different loop statuses" {
  let a : Json = {
    "current_domain": "M",
    "current_position": "Standing",
    "drive_slot": "Action",
    "history_length": 0,
    "history": [],
  }
  let b : Json = {
    "current_domain": "D",
    "current_position": "Encounter",
    "drive_slot": "Co-being",
    "history_length": 1,
    "history": [],
  }
  let ma = {
    ..bare_model(),
    loop_status: Some(@frontend.decode_loop_status(a)),
  }
  let mb = {
    ..bare_model(),
    loop_status: Some(@frontend.decode_loop_status(b)),
  }
  assert_true(!Eq::equal(ma, mb))
  assert_true(Eq::equal(ma, ma))
}

///|
test "decode_entries reads the list the backend sends" {
  // The id is a string here because the backend holds it as an `Int64` and
  // MoonBit encodes an `Int64` as a string. Decoding this as a number would
  // give every record the id 0, and every Delete button would then ask the
  // server to remove record 0.
  let json : Json = {
    "entries": [
      {
        "id": "1",
        "domain": "M",
        "title": "a model",
        "body": "what it does",
        "created_at": "2026-10-19 09:00:00",
      },
      {
        "id": "2",
        "domain": "K",
        "title": "a dataset",
        "body": "",
        "created_at": "2026-10-19 09:01:00",
      },
    ],
  }
  let entries = @frontend.decode_entries(json)
  assert_eq(entries.length(), 2)
  assert_eq(entries[0].id, 1)
  assert_eq(entries[0].domain, "M")
  assert_eq(entries[0].title, "a model")
  assert_eq(entries[0].body, "what it does")
  assert_eq(entries[1].id, 2)
  assert_eq(entries[1].domain, "K")
  assert_eq(entries[1].body, "")
}

///|
test "decode_entries accepts a numeric id as well" {
  // The rest of the JSON in this project uses plain numbers, so both
  // spellings have to decode to the same id.
  let json : Json = {
    "entries": [{ "id": 7, "domain": "M", "title": "a model", "body": "" }],
  }
  assert_eq(@frontend.decode_entries(json)[0].id, 7)
}

///|
test "decode_entries on a payload with no entries is empty, not a crash" {
  // A malformed row must not take the whole workspace down: one bad record
  // should cost that record, not the screen.
  let json : Json = { "entries": [] }
  assert_eq(@frontend.decode_entries(json).length(), 0)
  assert_eq(@frontend.decode_entries({ "pages": [] }).length(), 0)
}

///|
test "decode_created_entry finds the entry the server stored" {
  let json : Json = {
    "entry": {
      "id": "7",
      "domain": "E",
      "title": "a failure",
      "body": "it did not work",
      "created_at": "2026-10-19 09:02:00",
    },
  }
  match @frontend.decode_created_entry(json) {
    Some(entry) => {
      assert_eq(entry.id, 7)
      assert_eq(entry.domain, "E")
      assert_eq(entry.title, "a failure")
    }
    None => assert_true(false)
  }
}

///|
test "decode_created_entry on a refusal is None, not a fake entry" {
  // The refusal body has no "entry" key. Decoding it as an entry would put an
  // empty record on the screen and hide the reason.
  let json : Json = {
    "error": "invalid_entry",
    "reason": "title must not be empty",
  }
  match @frontend.decode_created_entry(json) {
    Some(_) => assert_true(false)
    None => assert_true(true)
  }
}

///|
test "decode_error_reason prefers the reason over the error code" {
  // The status code never reaches the client, so the body is the only place a
  // reason can come from. A refusal that showed "invalid_entry" instead of
  // the sentence would be no better than a silent one.
  let json : Json = {
    "error": "invalid_entry",
    "reason": "title must not be empty",
  }
  assert_eq(@frontend.decode_error_reason(json), "title must not be empty")
  assert_eq(
    @frontend.decode_error_reason({ "error": "not_found" }),
    "not_found",
  )
  assert_eq(@frontend.decode_error_reason({}), "")
}

///|
test "decode_entry_domains takes the ring from the server" {
  let json : Json = { "entry_domains": ["M", "D", "E", "A", "K"] }
  let letters = @frontend.decode_entry_domains(json)
  assert_eq(letters.length(), 5)
  assert_eq(letters[0], "M")
  assert_eq(letters[4], "K")
}

///|
test "decode_entry_domains falls back to the five ring letters" {
  // The server is the source of the vocabulary, but a payload that arrives
  // without it must not leave the workspace with no domains to choose from.
  let letters = @frontend.decode_entry_domains({})
  assert_eq(letters.length(), 5)
  assert_eq(letters[0], "M")
  assert_eq(@frontend.decode_entry_domains({ "entry_domains": [] }).length(), 5)
}

///|
test "draft_problem names the thing that is missing" {
  let domains = ["M", "D", "E", "A", "K"]
  assert_eq(
    @frontend.draft_problem(domains, "", "a title", en()),
    "choose a domain first",
  )
  assert_eq(
    @frontend.draft_problem(domains, "Z", "a title", en()),
    "the domain must be one of M, D, E, A, K",
  )
  assert_eq(
    @frontend.draft_problem(domains, "M", "", en()),
    "give the entry a title",
  )
  assert_eq(
    @frontend.draft_problem(domains, "M", "   ", en()),
    "give the entry a title",
  )
  assert_eq(@frontend.draft_problem(domains, "M", "a title", en()), "")
}

///|
/// An emitter that drops every message.
///
/// `Emit` is a tuple struct with a public field, so a test can build one. The
/// tests below only care about the model the update returns, so what happens
/// to the message afterwards does not matter.
fn silent_emit() -> @cmd.Emit[@frontend.Msg] {
  @cmd.Emit(fn(_msg) { @cmd.none })
}

///|
/// A stand-in for a failed request.
///
/// `Error` is the builtin error type and every suberror is a value of it, so
/// a suberror is how a test produces the `Err` half of a `Result`.
priv suberror TestError {
  TestError(String)
}

///|
test "update on a domain click records the chosen domain" {
  // The workspace has five buttons and they all funnel into one message. If
  // this arm does not run, the save has no domain to send and the server
  // refuses it -- with no error shown, because the refusal is a silent
  // nothing from the button's point of view.
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::DraftDomainClicked("M"),
    silent_emit(),
  )
  assert_eq(model.draft_domain, "M")
}

///|
test "update on a title change records the typed text" {
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::DraftTitleChanged("the model I actually use"),
    silent_emit(),
  )
  assert_eq(model.draft_title, "the model I actually use")
}

///|
test "update on a body change records the typed text" {
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::DraftBodyChanged("linear fit on 200 rows"),
    silent_emit(),
  )
  assert_eq(model.draft_body, "linear fit on 200 rows")
}

///|
test "update on a save with no domain says so instead of saving nothing" {
  // The whole point of the workspace: a save that cannot happen must say
  // why. A silent no-op here is the failure this project exists to remove.
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::DraftSubmitClicked,
    silent_emit(),
  )
  assert_eq(model.workspace_error, "choose a domain first")
  assert_eq(model.workspace_notice, "")
}

///|
test "update on a save with no title says so instead of saving nothing" {
  let (model, _) = @frontend.update(
    { ..bare_model(), draft_domain: "M", },
    @frontend.Msg::DraftSubmitClicked,
    silent_emit(),
  )
  assert_eq(model.workspace_error, "give the entry a title")
}

///|
test "update on a valid save says it is saving" {
  // A valid draft reaches the request. The notice is what the panel shows
  // while the request is in flight, and it is replaced by the confirmation
  // when the answer comes back.
  let (model, _) = @frontend.update(
    { ..bare_model(), draft_domain: "M", draft_title: "a model", },
    @frontend.Msg::DraftSubmitClicked,
    silent_emit(),
  )
  assert_eq(model.workspace_error, "")
  assert_eq(model.workspace_notice, "Saving…")
}

///|
test "update on a created entry puts it at the top and clears the draft" {
  let json : Json = {
    "entry": {
      "id": "7",
      "domain": "M",
      "title": "a model",
      "body": "what it does",
      "created_at": "2026-10-19 09:02:00",
    },
  }
  let (model, _) = @frontend.update(
    { ..bare_model(), draft_domain: "M", draft_title: "a model", },
    @frontend.Msg::EntryCreated(Ok(json)),
    silent_emit(),
  )
  assert_eq(model.entries.length(), 1)
  assert_eq(model.entries[0].id, 7)
  assert_eq(model.entries[0].title, "a model")
  assert_eq(model.draft_title, "")
  assert_eq(model.draft_body, "")
  assert_eq(model.workspace_error, "")
  assert_true(model.workspace_notice.contains("a model"))
}

///|
test "update on a refused entry shows the reason the server gave" {
  // The status code never reaches the client, so the body is the only place a
  // reason can come from. If this arm shows "invalid_entry" instead of the
  // sentence, the user is left with a code rather than an explanation.
  let json : Json = {
    "error": "invalid_entry",
    "reason": "title must not be empty",
  }
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::EntryCreated(Ok(json)),
    silent_emit(),
  )
  assert_eq(model.workspace_error, "title must not be empty")
  assert_eq(model.entries.length(), 0)
}

///|
test "update on an unreachable server says so" {
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::EntryCreated(Err(TestError("network down"))),
    silent_emit(),
  )
  assert_eq(model.workspace_error, "could not reach the server")
  assert_eq(model.workspace_notice, "")
}

///|
test "update on a deleted entry removes it from the list" {
  let entry : @frontend.Entry = {
    id: 7,
    domain: "M",
    title: "a model",
    body: "",
    created_at: "2026-10-19 09:02:00",
  }
  let (model, _) = @frontend.update(
    { ..bare_model(), entries: [entry], },
    @frontend.Msg::EntryDeleted(Ok({ "deleted": 7 })),
    silent_emit(),
  )
  assert_eq(model.entries.length(), 0)
  assert_eq(model.workspace_error, "")
}

///|
/// A session payload, shaped like the one the server sends.
///
/// The ids are deliberately in both spellings the wire uses: a session id
/// arrives as a *string* because the backend holds it as an `Int64`, and the
/// step counts arrive as numbers. A decoder that read only one of them would
/// report zero sessions or zero steps, and the page would look empty rather
/// than wrong.
fn session_payload() -> Json {
  {
    "sessions": [
      {
        "id": "1",
        "name": "First exploration",
        "parent_id": "0",
        "forked_step_id": "0",
        "head_step_id": "2",
        "start_cursor": "M",
        "mode": "structured",
        "created_at": "2026-10-19T18:27:45Z",
        "updated_at": "2026-10-19T18:28:00Z",
        "steps": 2,
        "total_steps": 3,
        "active": true,
      },
    ],
    "active_session_id": 1,
    "session": {
      "id": "1",
      "name": "First exploration",
      "parent_id": "0",
      "forked_step_id": "0",
      "head_step_id": "2",
      "start_cursor": "M",
      "mode": "structured",
      "created_at": "2026-10-19T18:27:45Z",
      "updated_at": "2026-10-19T18:28:00Z",
    },
    "path": [
      {
        "id": "1",
        "index": 1,
        "domain": "M",
        "domain_title": "Model",
        "slot": "act",
        "slot_designation": "Action",
        "outcome": "Moved",
        "detail": "Standing -> Freedom",
        "position_before": "Standing",
        "position_after": "Freedom",
        "cursor_after": "D",
        "group_state": "Converging",
        "source": "drive",
        "why": "1 of the 8 slots had an outgoing edge here",
        "narration": "The model formulator moved from Standing to Freedom through Action. Action was the slot the table drives with here, and the cursor advanced to the data turbine.",
        "available": [["act"]],
        "blocked": [["hold"], ["unveil"]],
        "created_at": "2026-10-19T18:27:45Z",
      },
    ],
    "other_steps": [
      {
        "id": "3",
        "index": 2,
        "domain": "D",
        "domain_title": "Data",
        "slot": "hold",
        "slot_designation": "Holding",
        "outcome": "No-way",
        "detail": "No road from Encounter through Holding",
        "position_before": "Encounter",
        "position_after": "Encounter",
        "cursor_after": "D",
        "group_state": "Converging",
        "source": "explicit",
        "why": "no slot had an outgoing edge here",
        "narration": "Nothing could move the data turbine at Encounter through Holding: that slot has no road out of there. The cursor stayed on the data turbine.",
        "available": [],
        "blocked": [["hold"], ["unveil"]],
        "created_at": "2026-10-19T18:28:00Z",
      },
    ],
    "summary": "The last step was in the model formulator. It moved a position. The group is Converging.",
    "metrics": {
      "window": 5,
      "window_steps": 2,
      "metrics": [
        {
          "key": "new_ground",
          "label": "New ground",
          "value": 2,
          "of": 2,
          "sentence": "2 of the last 2 steps reached a position the run had not been on before.",
        },
        {
          "key": "settling",
          "label": "Settling",
          "value": 0,
          "of": 0,
          "sentence": "The last step reached a position the run had not been on before, so the run is still finding new ground.",
        },
      ],
      "comparison": "The run has 2 steps, so its beginning and its end cannot be compared yet: the comparison needs 10.",
    },
  }
}

///|
test "a step decodes the sentence the backend wrote for it" {
  // The sentence says what the step did, in a reader's words. It is written
  // by the server for the same reason the "why" is: a second copy of that
  // rule in the client would be a second thing to keep in step with the
  // first, and the two would eventually disagree.
  let state = @frontend.decode_session_state(session_payload())
  let step = state.path[0]
  assert_true(step.narration.contains("moved from Standing to Freedom"))
  assert_true(step.narration.contains("the data turbine"))
  // The step off the path carries its own sentence: it is a step that was
  // really taken, and a reader of the branches should be able to read it.
  assert_true(state.other_steps[0].narration.contains("Nothing could move"))
}

///|
test "the session state decodes the summary of the run" {
  let state = @frontend.decode_session_state(session_payload())
  assert_true(
    state.summary.contains("The last step was in the model formulator."),
  )
  assert_true(state.summary.contains("The group is Converging."))
}

///|
test "a state without a summary decodes to an empty one" {
  // A missing field is not a reason to fail: the panel leaves the line out
  // rather than printing something it does not know.
  let empty = @frontend.decode_session_state(Json::empty_object())
  assert_eq(empty.summary, "")
}

///|
test "the session state decodes the measures of the run" {
  // The number and the reading arrive together, and the client shows both
  // without deriving either. A client that worked out its own idea of "new
  // ground" would be measuring something slightly different from the one
  // the server is reporting.
  let state = @frontend.decode_session_state(session_payload())
  assert_eq(state.metrics.metrics.length(), 2)
  assert_eq(state.metrics.window, 5)
  assert_eq(state.metrics.window_steps, 2)
  let ground = state.metrics.metrics[0]
  assert_eq(ground.key, "new_ground")
  assert_eq(ground.label, "New ground")
  assert_eq(ground.value, 2)
  assert_eq(ground.of, 2)
  assert_true(
    ground.sentence.contains("reached a position the run had not been on"),
  )
  // And the comparison between the run's beginning and its end.
  assert_true(state.metrics.comparison.contains("cannot be compared yet"))
}

///|
test "a state without measures decodes to an empty report" {
  // The measures are an addition to the session state, and an addition that
  // is missing must not be able to break the state that was there.
  let empty = @frontend.decode_session_state(Json::empty_object())
  assert_eq(empty.metrics.metrics.length(), 0)
  assert_eq(empty.metrics.comparison, "")
}

///|
test "a step response carries the session state, and the model takes it" {
  // A step response is the loop status with the session state folded in.
  // Without it the panel's step count stopped moving after the first click,
  // because the count it showed was the one from start-up.
  let response : Json = {
    "current_domain": "D",
    "history_length": 3,
    "session_state": session_payload(),
  }
  let state = @frontend.session_state_of(response)
  match state {
    Some(value) => {
      assert_eq(value.path.length(), 1)
      assert_true(value.summary.contains("The last step was in the model"))
    }
    None => fail("the step response should carry the session state")
  }
  // A response without one leaves the model alone: a missing field must not
  // be able to erase the sessions a person has.
  let bare : Json = { "current_domain": "D" }
  assert_true(@frontend.session_state_of(bare) is None)
}

///|
test "the session state decodes the list, the active session and the path" {
  let state = @frontend.decode_session_state(session_payload())
  assert_eq(state.sessions.length(), 1)
  assert_eq(state.sessions[0].name, "First exploration")
  assert_eq(state.sessions[0].id, 1)
  assert_eq(state.sessions[0].steps, 2)
  assert_eq(state.sessions[0].total_steps, 3)
  assert_true(state.sessions[0].active)
  assert_eq(state.active_session_id, 1)
  assert_eq(state.session.name, "First exploration")
  assert_eq(state.path.length(), 1)
  assert_eq(state.other_steps.length(), 1)
}

///|
test "a step decodes the reason the backend wrote for it" {
  // The "why" is written by the server, on purpose: a second copy of that
  // rule in the client would be a second thing to keep in step with the
  // first, and the two would eventually disagree.
  let state = @frontend.decode_session_state(session_payload())
  let step = state.path[0]
  assert_eq(step.why, "1 of the 8 slots had an outgoing edge here")
  assert_eq(step.domain, "M")
  assert_eq(step.slot_designation, "Action")
  assert_eq(step.outcome, "Moved")
  assert_eq(step.position_before, "Standing")
  assert_eq(step.position_after, "Freedom")
  assert_eq(step.source, "drive")
}

///|
test "the slot lists are unwrapped from the one-element arrays" {
  // The backend sends a list of strings as a list of one-element arrays,
  // because that is the shape MoonBit's `Json` builder accepts. A decoder
  // that forgot the unwrapping would show "[[act]]" where "[act]" belongs.
  let state = @frontend.decode_session_state(session_payload())
  assert_eq(state.path[0].available, ["act"])
  assert_eq(state.path[0].blocked, ["hold", "unveil"])
  // An empty list is an empty list, not one empty piece.
  assert_eq(state.other_steps[0].available.length(), 0)
}

///|
test "the session state survives a malformed payload without raising" {
  let empty = @frontend.decode_session_state(Json::empty_object())
  assert_eq(empty.sessions.length(), 0)
  assert_eq(empty.path.length(), 0)
  assert_eq(empty.session.name, "")
  let wrong_shape : Json = { "sessions": "not-an-array", "path": 7 }
  let state = @frontend.decode_session_state(wrong_shape)
  assert_eq(state.sessions.length(), 0)
  assert_eq(state.path.length(), 0)
}

///|
test "a refused session request is recognised and explained" {
  // The HTTP status never reaches the client, so the body is the only place
  // a refusal can be seen. Without this the page would show a refusal as
  // though it were a success.
  let refusal : Json = {
    "error": "invalid_name",
    "reason": "give the session a name",
  }
  assert_true(@frontend.session_refused(refusal))
  assert_eq(
    @frontend.session_refusal_reason(refusal),
    "give the session a name",
  )
  assert_true(!@frontend.session_refused(session_payload()))
}

///|
test "a branch is named after the session it came from" {
  assert_eq(
    @frontend.branch_name("First exploration", en()),
    "First exploration (branch)",
  )
  // A session with no name still gets a name a person can find it by.
  assert_eq(@frontend.branch_name("", en()), "Branch")
  assert_eq(@frontend.branch_name("   ", en()), "Branch")
}

///|
test "update on a new session with no name says so instead of posting nothing" {
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::NewSessionClicked,
    silent_emit(),
  )
  assert_eq(model.session_error, "give the session a name")
  assert_eq(model.session_notice, "")
}

///|
test "update on a new session takes the typed name" {
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::SessionNameChanged("the run that failed"),
    silent_emit(),
  )
  assert_eq(model.session_name_draft, "the run that failed")
}

///|
test "update on a created session puts the new timeline in the model" {
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::SessionCreated(Ok(session_payload())),
    silent_emit(),
  )
  assert_eq(model.sessions.length(), 1)
  assert_eq(model.active_session.name, "First exploration")
  assert_eq(model.session_path.length(), 1)
  assert_eq(model.session_others.length(), 1)
  assert_eq(model.session_error, "")
  assert_true(model.session_notice != "")
}

///|
test "update on a refused session request shows the reason" {
  let refusal : Json = { "error": "not_on_path", "step": 9 }
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::SessionReplayed(Ok(refusal)),
    silent_emit(),
  )
  assert_eq(model.session_error, "not_on_path")
  assert_eq(model.session_notice, "")
}

///|
test "update on an unreachable session server says so" {
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::SessionBranched(Err(TestError("boom"))),
    silent_emit(),
  )
  assert_eq(model.session_error, "could not reach the server")
  assert_eq(model.session_notice, "")
}

///|
test "a delete takes two presses, and the first says so" {
  // A history is worth more than the click that deletes it.
  let (armed, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::DeleteSessionClicked(4),
    silent_emit(),
  )
  assert_eq(armed.session_delete_pending, 4)
  assert_true(armed.session_notice.contains("again"))
  // A delete of a different session arms that one instead.
  let (other, _) = @frontend.update(
    armed,
    @frontend.Msg::DeleteSessionClicked(5),
    silent_emit(),
  )
  assert_eq(other.session_delete_pending, 5)
}

///|
test "the session fields are distinguished by the model's equality" {
  // rabbita drops an update whose new model compares equal to the old one
  // (see the note on the Some/None test below). A session field that
  // compared equal would be a field the screen silently refuses to show.
  let m = bare_model()
  assert_true(!Eq::equal(m, { ..m, session_name_draft: "a name", }))
  assert_true(!Eq::equal(m, { ..m, session_notice: "something happened", }))
  assert_true(!Eq::equal(m, { ..m, session_error: "something went wrong", }))
  assert_true(!Eq::equal(m, { ..m, session_rename_draft: "another name", }))
  assert_true(!Eq::equal(m, { ..m, session_delete_pending: 3, }))
}

///|
test "the bootstrap's nested session state is found and decoded" {
  // The bootstrap carries the session state under `session_state`, not at the
  // top level. Decoding the wrong level does not fail -- it yields an empty
  // list, and the page says "No sessions yet" while the server has one.
  let bootstrap : Json = {
    "pages": [],
    "entries": [],
    "entry_domains": ["M", "D", "E", "A", "K"],
    "session_state": session_payload(),
  }
  let state = @frontend.decode_bootstrap_session_state(bootstrap)
  assert_eq(state.sessions.length(), 1)
  assert_eq(state.session.name, "First exploration")
  assert_eq(state.path.length(), 1)
  assert_eq(state.other_steps.length(), 1)
  // A bootstrap without one decodes to nothing rather than raising.
  let empty = @frontend.decode_bootstrap_session_state(Json::empty_object())
  assert_eq(empty.sessions.length(), 0)
  assert_eq(empty.path.length(), 0)
}

///|
/// An emitter that keeps the messages the view hands it.
///
/// The view builds a button by calling the emitter with the message that
/// button carries, so what comes out of here is exactly what a click would
/// send. It is the only way to check a button from a test: the browser
/// cannot be driven from here, and a button that renders the right words and
/// sends the wrong thing is the failure worth catching.
fn capturing_emit(seen : Array[@frontend.Msg]) -> @cmd.Emit[@frontend.Msg] {
  @cmd.Emit(fn(msg) {
    seen.push(msg)
    @cmd.none
  })
}

///|
/// The loop status at a position the table declined to decide.
///
/// Two candidates, offered through the slot whose edge the table left open.
fn undecided_status() -> Json {
  {
    "current_domain": "M",
    "current_title": "Model formulator",
    "current_position": "Freedom",
    "current_position_label": "Freedom",
    "current_gloss": "The model formulator is free.",
    "next_domain": "D",
    "drive_slot": "Situation",
    "drive_slot_name": "occasion",
    "blocked": false,
    "undecided": true,
    "open_slots": [
      {
        "name": "occasion",
        "designation": "Situation",
        "outcome": "Undecided",
        "outcome_kind": "open",
        "targets": [["Urgency"], ["Alienation"]],
      },
    ],
    "history_length": 6,
  }
}

///|
/// The way out is only a way out if the click carries the candidate.
///
/// The button is drawn from the table's own candidates, and the click has to
/// carry the one the reader picked. A button that renders the right words
/// and sends an empty target is a dead button with a confident look.
test "the way out sends the candidate the table offered" {
  let seen : Array[@frontend.Msg] = []
  let status = @frontend.decode_loop_status(undecided_status())
  let model = { ..bare_model(), loop_status: Some(status), }
  let _ = @frontend.loop_view(capturing_emit(seen), model)
  let choices : Array[(String, String)] = []
  for msg in seen {
    match msg {
      @frontend.Msg::TargetStepClicked(slot, target) =>
        choices.push((slot, target))
      _ => ()
    }
  }
  assert_eq(choices.length(), 2)
  assert_eq(choices[0].0, "occasion")
  assert_eq(choices[0].1, "Urgency")
  assert_eq(choices[1].0, "occasion")
  assert_eq(choices[1].1, "Alienation")
}

///|
/// The click has to become a request to the step endpoint.
///
/// The command the update returns is the request itself, and the endpoint it
/// will be sent to can be read back out of it. The endpoint is the one thing
/// the server sees first: a request to the wrong path is a request the
/// server answers with "not found" and no reason.
test "the choice reaches the server as a request to the step endpoint" {
  let (_, cmd) = @frontend.update(
    bare_model(),
    @frontend.Msg::TargetStepClicked("occasion", "Urgency"),
    silent_emit(),
  )
  let request = cmd.to_repr().to_string()
  assert_true(request.contains("/api/loop/step/occasion"))
}

///|
/// The request has to name the successor the reader picked.
///
/// The server reads the successor out of one field, and refuses a request
/// that does not carry it -- naming the ones it does accept, so the reader
/// can see what went wrong. A body that leaves the field out is therefore a
/// dead button with a 400 behind it, and the field is the whole message.
test "the request names the successor the reader picked" {
  let (path, body) = @frontend.target_step_request(
    "occasion",
    "Urgency",
    @frontend.UiLang::english(),
  )
  // The path carries the language as well: the sentence that comes back is
  // written in the language the request asked for.
  assert_eq(path, "/api/loop/step/occasion?lang=en")
  assert_eq(@frontend.get_string(body, "target", ""), "Urgency")
}

///|
/// A candidate list that holds more than one name still offers the destination.
///
/// The backend sends one name per list, because a bare `Array[String]` does
/// not spread into `Json`. A list that ever holds a pair holds the position
/// the run came from first, and offering that as a way out of it would send
/// the reader back where they already were.
test "a candidate list that holds a pair still offers the destination" {
  let json : Json = {
    "open_slots": [
      {
        "name": "occasion",
        "designation": "Situation",
        "outcome": "Undecided",
        "outcome_kind": "open",
        "targets": [["Freedom", "Urgency"]],
      },
    ],
  }
  let status = @frontend.decode_loop_status(json)
  assert_eq(status.open_slots[0].targets.length(), 1)
  assert_eq(status.open_slots[0].targets[0], "Urgency")
}

///|
/// A mapping table, shaped like the one the server sends.
fn config_payload() -> Json {
  {
    "config": {
      "format": "maked.research.v1",
      "mapping": [
        {
          "keywords": ["reproduce", "replication"],
          "label": "A reproduction",
          "notes": "",
          "slot": "hold",
        },
      ],
      "fallback": { "label": "Anything else", "slot": "act" },
    },
    "path": "research/table.yaml",
    "writable": true,
  }
}

///|
/// The table the reader edits is the table the server is running.
///
/// The editor starts from what is in force rather than from a blank box: a
/// reader who opens the panel to change one rule should not have to retype
/// the other four to find out what they are.
test "the table the reader edits is the table the server is running" {
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::ResearchConfigLoaded(Ok(config_payload())),
    silent_emit(),
  )
  assert_true(model.research_config_text.contains("A reproduction"))
  assert_true(model.research_config_text.contains("replication"))
  assert_eq(model.research_config_path, "research/table.yaml")
  assert_eq(model.research_config_error, "")
}

///|
/// The typed text is the text the reader typed.
test "update on a table edit records the typed text" {
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::ResearchConfigTextChanged("{\"mapping\": []}"),
    silent_emit(),
  )
  assert_eq(model.research_config_text, "{\"mapping\": []}")
}

///|
/// A table that is not JSON is refused before it is sent.
///
/// The refusal has to say so: a save that cannot happen and says nothing
/// is the failure this project exists to remove.
test "a table that is not JSON is refused before it is sent" {
  let (model, cmd) = @frontend.update(
    { ..bare_model(), research_config_text: "not json at all", },
    @frontend.Msg::ResearchConfigSaveClicked,
    silent_emit(),
  )
  assert_true(model.research_config_error.contains("not JSON"))
  assert_eq(model.research_config_notice, "")
  // Nothing is sent: the request would have carried a table that is not one.
  assert_true(!cmd.to_repr().to_string().contains("/api/research/config"))
}

///|
/// The table reaches the server as a request to the config endpoint.
///
/// The verb matters as much as the path: a table that is *replaced* is
/// put, and the server's route is a PUT. A POST to the same path would be
/// answered with "not found" and no reason.
test "the table reaches the server as a request to the config endpoint" {
  let (_, cmd) = @frontend.update(
    {
      ..bare_model(),
      research_config_text: "{\"format\": \"maked.research.v1\"}",
    },
    @frontend.Msg::ResearchConfigSaveClicked,
    silent_emit(),
  )
  let request = cmd.to_repr().to_string()
  assert_true(request.contains("/api/research/config"))
  assert_true(request.contains("Put"))
}

///|
/// The table is fetched from the server when the reader asks to see it.
test "the table is fetched from the server when the reader asks to see it" {
  let (_, cmd) = @frontend.update(
    bare_model(),
    @frontend.Msg::ResearchConfigEditClicked,
    silent_emit(),
  )
  let request = cmd.to_repr().to_string()
  assert_true(request.contains("/api/research/config"))
  assert_true(request.contains("Get"))
}

///|
/// A refused table shows the reason the server gave.
///
/// The reason is the whole of the answer: "your table is wrong" is not
/// something a reader can act on, and "rule 0 names the slot \"ship\",
/// which this model does not have" is.
test "a refused table shows the reason the server gave" {
  let json : Json = {
    "error": "invalid_config",
    "reason": "rule 0 names the slot \"ship\", which this model does not have",
  }
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::ResearchConfigSaved(Ok(json)),
    silent_emit(),
  )
  assert_true(model.research_config_error.contains("ship"))
  assert_eq(model.research_config_notice, "")
}

///|
/// A saved table says what the server said about it.
test "a saved table says what the server said about it" {
  let json : Json = {
    "config": {
      "format": "maked.research.v1",
      "mapping": [],
      "fallback": { "label": "Anything else", "slot": "act" },
    },
    "path": "research/table.yaml",
    "saved": true,
    "notice": "The table is running, and it was written back to research/table.yaml.",
  }
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::ResearchConfigSaved(Ok(json)),
    silent_emit(),
  )
  assert_eq(model.research_config_error, "")
  assert_true(model.research_config_notice.contains("research/table.yaml"))
}

///|
/// The panel's button is the save the reader expects.
test "the mapping table panel sends the save click" {
  let seen : Array[@frontend.Msg] = []
  let model = { ..bare_model(), research_config_text: "{}", }
  let _ = @frontend.research_config_view(capturing_emit(seen), model)
  let mut saves = 0
  for msg in seen {
    match msg {
      @frontend.Msg::ResearchConfigSaveClicked => saves += 1
      _ => ()
    }
  }
  assert_eq(saves, 1)
}

///|
/// The panel's other button fetches the table.
test "the mapping table panel sends the fetch click" {
  let seen : Array[@frontend.Msg] = []
  let _ = @frontend.research_config_view(capturing_emit(seen), bare_model())
  let mut fetches = 0
  for msg in seen {
    match msg {
      @frontend.Msg::ResearchConfigEditClicked => fetches += 1
      _ => ()
    }
  }
  assert_eq(fetches, 1)
}

///|
/// A corpus, shaped like the one the server sends.
fn corpus_payload() -> Json {
  {
    "documents": [
      {
        "id": "notes/launch.md",
        "title": "What we learned",
        "summary": "We fail at scale.",
        "authors": [],
        "categories": [],
        "published": "",
        "link": "",
      },
    ],
    "triggers": [
      {
        "document_id": "notes/launch.md",
        "rule": "A reported failure",
        "slot": "Feedback",
      },
    ],
    "count": 1,
    "corpus": {
      "kind": "local",
      "source": "local: ./notes",
      "path": "corpus.yaml",
      "max_results": 20,
    },
    "notice": "",
  }
}

///|
/// The documents the server sent are the documents the panel holds.
///
/// The corpus is the reader's own documents now, and a document that is
/// called something else in the panel than in the answer is a document the
/// reader cannot match up with what they put in.
test "the documents the server sent are the documents the panel holds" {
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::ResearchLoaded(Ok(corpus_payload())),
    silent_emit(),
  )
  assert_eq(model.research_documents.length(), 1)
  assert_eq(model.research_triggers.length(), 1)
  let title = @frontend.get_string(model.research_documents[0], "title", "")
  assert_eq(title, "What we learned")
}

///|
/// The panel says which corpus it is reading.
///
/// An empty panel means one thing for arxiv and another for a folder of
/// the reader's own notes, so the reader has to be able to see which one
/// they are looking at.
test "the panel says which corpus it is reading" {
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::ResearchLoaded(Ok(corpus_payload())),
    silent_emit(),
  )
  assert_true(model.research_corpus_source.contains("./notes"))
}

///|
/// An empty corpus says so, rather than showing nothing.
test "an empty corpus says so rather than showing nothing" {
  let json : Json = {
    "documents": [],
    "triggers": [],
    "count": 0,
    "corpus": { "kind": "local", "source": "local: ./notes" },
    "notice": "The corpus (local: ./notes) held no documents.",
  }
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::ResearchLoaded(Ok(json)),
    silent_emit(),
  )
  assert_true(model.research_notice.contains("held no documents"))
  assert_eq(model.research_documents.length(), 0)
}

///|
/// The read button asks the server for the documents.
test "the read button asks the server for the documents" {
  let (_, cmd) = @frontend.update(
    bare_model(),
    @frontend.Msg::ReadCorpusClicked,
    silent_emit(),
  )
  let request = cmd.to_repr().to_string()
  assert_true(request.contains("/api/research/documents"))
  assert_true(request.contains("Get"))
}

///|
/// The corpus panel's button sends the read click.
test "the corpus panel sends the read click" {
  let seen : Array[@frontend.Msg] = []
  let _ = @frontend.research_view(capturing_emit(seen), bare_model())
  let mut reads = 0
  for msg in seen {
    match msg {
      @frontend.Msg::ReadCorpusClicked => reads += 1
      _ => ()
    }
  }
  assert_eq(reads, 1)
}

///|
/// The reader can replace the corpus.
///
/// The server answers `PUT /api/research/corpus` and before this the page had
/// no way to ask for it: a capability the server has and the reader cannot
/// reach is a capability the reader does not have. The verb matters as much
/// as the path -- a corpus is *replaced*, and the server's route is a PUT.
test "the reader can replace the corpus" {
  let (_, cmd) = @frontend.update(
    {
      ..bare_model(),
      research_corpus_kind: "local",
      research_corpus_input: "./my_notes",
      research_corpus_max: "30",
    },
    @frontend.Msg::CorpusSaveClicked,
    silent_emit(),
  )
  let request = cmd.to_repr().to_string()
  assert_true(request.contains("/api/research/corpus"))
  assert_true(request.contains("Put"))
}

///|
/// The corpus the reader named is the corpus that is asked for.
///
/// The payload is the shape the server writes: every field is there, and the
/// one this kind does not use is empty. A shape that changes with the kind
/// is a shape the server has to guess at, and a path sent as a query is a
/// corpus that names nothing.
test "the corpus the reader named is the corpus that is asked for" {
  let payload = @frontend.corpus_payload("local", "./my_notes", "30")
  let source = match @frontend.field(payload, "source") {
    Some(obj) => obj
    None => Json::empty_object()
  }
  assert_eq(@frontend.get_string(payload, "format", ""), "maked.corpus.v1")
  assert_eq(@frontend.get_string(source, "kind", ""), "local")
  assert_eq(@frontend.get_string(source, "path", ""), "./my_notes")
  assert_eq(@frontend.get_string(source, "query", ""), "")
  assert_eq(@frontend.get_string(source, "url", ""), "")
  assert_eq(@frontend.get_int(source, "max_results", 0), 30)
  let feed = @frontend.corpus_payload("rss", "https://example.com/feed", "20")
  let feed_source = match @frontend.field(feed, "source") {
    Some(obj) => obj
    None => Json::empty_object()
  }
  assert_eq(
    @frontend.get_string(feed_source, "url", ""),
    "https://example.com/feed",
  )
  assert_eq(@frontend.get_string(feed_source, "path", ""), "")
}

///|
/// A corpus the server refused says why.
///
/// The status code never reaches the client -- rabbita hands over the body
/// whatever the status was -- so the body is the only place a refusal can be
/// seen. A refusal that showed "the corpus could not be replaced" instead of
/// the sentence would leave the reader with nothing to act on.
test "a corpus the server refused says why" {
  let json : Json = {
    "error": "invalid_corpus",
    "reason": "a local source needs a path",
  }
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::CorpusSaved(Ok(json)),
    silent_emit(),
  )
  assert_eq(model.research_corpus_error, "a local source needs a path")
  assert_eq(model.research_corpus_notice, "")
  // The editor stays open: the reader has to be able to fix what they named.
  assert_true(model.research_corpus_editing)
}

///|
/// A corpus that was replaced says what is running.
///
/// The reader asked for a corpus and the server ran one: the panel says
/// which one, and what the server did with it -- written back to the file, or
/// not, which is the difference between a corpus that lasts and one that
/// lasts until the server stops.
test "a corpus that was replaced says what is running" {
  let json : Json = {
    "corpus": {
      "format": "maked.corpus.v1",
      "source": {
        "kind": "local",
        "query": "",
        "url": "",
        "path": "./my_notes",
        "max_results": 30,
      },
    },
    "path": "corpus.yaml",
    "saved": true,
    "description": "local: ./my_notes",
    "notice": "The corpus is running, and it was written back to corpus.yaml.",
  }
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::CorpusSaved(Ok(json)),
    silent_emit(),
  )
  assert_eq(model.research_corpus_source, "local: ./my_notes")
  assert_true(model.research_corpus_notice.contains("written back"))
  assert_eq(model.research_corpus_error, "")
  assert_true(!model.research_corpus_editing)
}

///|
/// The editor opens with the corpus the server is running.
///
/// The reader edits the corpus they have, not an empty one: the kind and the
/// one thing that kind needs are what the server says it is reading now.
test "the editor opens with the corpus the server is running" {
  let json : Json = {
    "corpus": {
      "format": "maked.corpus.v1",
      "source": {
        "kind": "local",
        "query": "",
        "url": "",
        "path": "./notes",
        "max_results": 25,
      },
    },
    "path": "corpus.yaml",
    "writable": true,
    "description": "local: ./notes",
  }
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::CorpusLoaded(Ok(json)),
    silent_emit(),
  )
  assert_eq(model.research_corpus_kind, "local")
  assert_eq(model.research_corpus_input, "./notes")
  assert_eq(model.research_corpus_max, "25")
  assert_true(model.research_corpus_editing)
}

///|
/// The editor asks the server what the corpus is.
test "the editor asks the server what the corpus is" {
  let (_, cmd) = @frontend.update(
    bare_model(),
    @frontend.Msg::CorpusEditClicked,
    silent_emit(),
  )
  let request = cmd.to_repr().to_string()
  assert_true(request.contains("/api/research/corpus"))
  assert_true(request.contains("Get"))
}

///|
/// Choosing where the documents come from clears the field that was typed.
///
/// The field belongs to the kind the reader chose before: a path is not a
/// query, and sending one as the other is a corpus that names nothing.
test "choosing where the documents come from clears the field" {
  let (model, _) = @frontend.update(
    {
      ..bare_model(),
      research_corpus_kind: "local",
      research_corpus_input: "./my_notes",
    },
    @frontend.Msg::CorpusKindClicked("rss"),
    silent_emit(),
  )
  assert_eq(model.research_corpus_kind, "rss")
  assert_eq(model.research_corpus_input, "")
}

///|
/// The corpus panel offers the way to change the corpus.
///
/// A reader who cannot see how to change the corpus has not got a corpus
/// they can choose; the control has to be on the panel, not in the source.
test "the corpus panel offers the way to change the corpus" {
  let seen : Array[@frontend.Msg] = []
  let _ = @frontend.research_view(capturing_emit(seen), bare_model())
  let mut edits = 0
  for msg in seen {
    match msg {
      @frontend.Msg::CorpusEditClicked => edits += 1
      _ => ()
    }
  }
  assert_eq(edits, 1)
}

///|
/// The editor's save is the save the reader expects.
test "the corpus editor sends the save click" {
  let seen : Array[@frontend.Msg] = []
  let model = {
    ..bare_model(),
    research_corpus_editing: true,
    research_corpus_input: "./my_notes",
  }
  let _ = @frontend.corpus_editor_view(capturing_emit(seen), model)
  let mut saves = 0
  for msg in seen {
    match msg {
      @frontend.Msg::CorpusSaveClicked => saves += 1
      _ => ()
    }
  }
  assert_eq(saves, 1)
}

///|
/// The editor offers the three kinds a corpus can come from.
///
/// A corpus can come from arxiv, from a feed, or from a folder on the
/// reader's own machine, and a kind the editor does not offer is a kind the
/// reader cannot choose.
test "the editor offers the three kinds a corpus can come from" {
  let seen : Array[@frontend.Msg] = []
  let model = { ..bare_model(), research_corpus_editing: true, }
  let _ = @frontend.corpus_editor_view(capturing_emit(seen), model)
  let kinds : Array[String] = []
  for msg in seen {
    match msg {
      @frontend.Msg::CorpusKindClicked(kind) => kinds.push(kind)
      _ => ()
    }
  }
  assert_eq(kinds.length(), 3)
  assert_true(kinds.contains("arxiv"))
  assert_true(kinds.contains("rss"))
  assert_true(kinds.contains("local"))
}

///|
/// A causal estimate, shaped like the one the server sends.
fn causal_payload() -> Json {
  {
    "theta": 1.6893223918781355,
    "se": 2.4319621882189364,
    "ci_lower": -3.077232996401808,
    "ci_upper": 6.45587778015808,
    "n_obs": 24,
    "n_treated": 12,
    "n_features": 4,
    "treatment": "claims to be new",
    "outcome": "impact score",
    "confounders": [
      "title length", "abstract length", "author count", "category count",
    ],
    "balance": [
      {
        "name": "title length",
        "treated_mean": 25.666666666666668,
        "untreated_mean": 23.666666666666668,
        "standardized_difference": 1.5352989471575018,
        "balanced": false,
        "separated": false,
      },
      {
        "name": "abstract length",
        "treated_mean": 46.0,
        "untreated_mean": 46.0,
        "standardized_difference": 0.0,
        "balanced": true,
        "separated": false,
      },
    ],
    "overlap": {
      "overlaps": true,
      "residual_variance": 0.11325116455208885,
      "reading": "The two groups overlap: there are documents that could have gone either way.",
    },
    "sensitivity": {
      "robustness_value": 0.22853766183948285,
      "lower": -10.469110458877376,
      "upper": 13.847755242633646,
      "reading": "A confounder only 0.2285 times as strong as the ones already controlled for would be enough to flip this estimate.",
      "robust": false,
    },
    "refused": "",
    "reason": "",
  }
}

///|
/// A refusal, shaped like the one the server sends when the corpus cannot
/// support an estimate.
fn causal_refusal_payload() -> Json {
  {
    "theta": Json::null(),
    "se": Json::null(),
    "ci_lower": Json::null(),
    "ci_upper": Json::null(),
    "n_obs": 0,
    "n_treated": 0,
    "n_features": 0,
    "treatment": "claims to be new",
    "outcome": "impact score",
    "confounders": [
      "title length", "abstract length", "author count", "category count",
    ],
    "balance": [
      {
        "name": "author count",
        "treated_mean": 3.0,
        "untreated_mean": 1.0,
        "standardized_difference": 0.0,
        "balanced": false,
        "separated": true,
      },
    ],
    "overlap": {
      "overlaps": false,
      "residual_variance": 0.0,
      "reading": "The two groups do not overlap.",
    },
    "sensitivity": {
      "robustness_value": 0.0,
      "lower": 0.0,
      "upper": 0.0,
      "reading": "No estimate was made, so there is nothing to be sensitive to.",
      "robust": false,
    },
    "refused": "the estimate was not made",
    "reason": "Only 5 documents; a causal estimate needs at least 10 to mean anything.",
  }
}

///|
/// The panel reads the estimate as a number.
///
/// It used to read it with the string accessor over a JSON number, which
/// always returned the fallback: the panel showed "0.0" for every estimate
/// the server ever made, and looked perfectly plausible doing it.
test "the causal panel reads the estimate as a number" {
  let summary = @frontend.causal_summary(causal_payload())
  assert_true(summary.theta == 1.6893223918781355)
  assert_true(summary.se == 2.4319621882189364)
  assert_true(summary.ci_lower == -3.077232996401808)
  assert_true(summary.ci_upper == 6.45587778015808)
}

///|
/// The panel names the treatment and the outcome.
test "the causal panel names the treatment and the outcome" {
  let summary = @frontend.causal_summary(causal_payload())
  assert_eq(summary.treatment, "claims to be new")
  assert_eq(summary.outcome, "impact score")
}

///|
/// The panel names the variables the estimate controlled for.
///
/// "You controlled for four things" is not an answer a reader can check.
test "the causal panel names the variables the estimate controlled for" {
  let summary = @frontend.causal_summary(causal_payload())
  assert_eq(summary.confounders.length(), 4)
  assert_eq(summary.confounders[0], "title length")
  assert_eq(summary.confounders[3], "category count")
}

///|
/// The panel shows how far apart the two groups are on each variable.
test "the causal panel shows the balance of the two groups" {
  let summary = @frontend.causal_summary(causal_payload())
  assert_eq(summary.balance.length(), 2)
  assert_eq(summary.balance[0].name, "title length")
  assert_true(summary.balance[0].treated_mean == 25.666666666666668)
  assert_true(summary.balance[0].standardized_difference == 1.5352989471575018)
}

///|
/// The balance verdict says which variables the groups differ on.
///
/// A difference without a verdict leaves the reader to decide what a
/// standardized difference of 1.5 means, which is the work the panel is
/// for.
test "the balance verdict says which variables the groups differ on" {
  let summary = @frontend.causal_summary(causal_payload())
  let differs = @frontend.balance_verdict(summary.balance[0], en())
  let agrees = @frontend.balance_verdict(summary.balance[1], en())
  assert_true(differs.contains("differ"))
  assert_true(agrees.contains("close"))
}

///|
/// A group that does not overlap on a variable is not reported as close.
///
/// The summary is built by hand, so this is about the verdict and not about
/// how the summary was assembled.
test "a separated summary is not reported as close" {
  let separated = @frontend.BalanceSummary::{
    name: "author count",
    treated_mean: 3.0,
    untreated_mean: 1.0,
    standardized_difference: 0.0,
    balanced: false,
    separated: true,
  }
  let verdict = @frontend.balance_verdict(separated, en())
  assert_true(verdict.contains("do not overlap"))
}

///|
/// The panel shows the overlap, in the backend's own words.
test "the causal panel shows the overlap" {
  let summary = @frontend.causal_summary(causal_payload())
  assert_true(summary.overlaps)
  assert_true(summary.overlap_reading.contains("overlap"))
}

///|
/// The overlap flag and the overlap reading agree.
///
/// The flag is what the panel shows and the reading is what the reader
/// reads; a panel that says "yes" beside a sentence saying the two groups
/// do not overlap is a panel arguing with itself.
test "the overlap flag and the overlap reading agree" {
  let refused = @frontend.causal_summary(causal_refusal_payload())
  assert_false(refused.overlaps)
  assert_true(refused.overlap_reading.contains("do not overlap"))
  let estimated = @frontend.causal_summary(causal_payload())
  assert_true(estimated.overlaps)
  assert_true(estimated.overlap_reading.contains("overlap"))
}

///|
/// The panel shows the sensitivity: the robustness value, the worst-case
/// interval, and what the robustness value means.
test "the causal panel shows the sensitivity interval" {
  let summary = @frontend.causal_summary(causal_payload())
  assert_true(summary.robustness_value == 0.22853766183948285)
  assert_true(summary.sensitivity_lower == -10.469110458877376)
  assert_true(summary.sensitivity_upper == 13.847755242633646)
  assert_true(summary.sensitivity_reading.contains("flip"))
  assert_false(summary.robust)
}

///|
/// A refusal is shown as a refusal.
///
/// The numbers are null in a refusal, so a panel that read them anyway
/// would show zeros: a finding nobody made.
test "a refusal is shown as a refusal and not as a zero" {
  let summary = @frontend.causal_summary(causal_refusal_payload())
  assert_true(summary.refused)
  assert_true(summary.reason.contains("at least 10"))
}

///|
/// A refusal carries the balance that is the evidence for it.
///
/// "These two groups do not overlap" asks the reader to take the reason on
/// faith. The balance says which variables do not overlap.
test "a refusal carries the balance that is the evidence for it" {
  let summary = @frontend.causal_summary(causal_refusal_payload())
  assert_eq(summary.balance.length(), 1)
  assert_eq(summary.balance[0].name, "author count")
  assert_true(summary.balance[0].separated)
  assert_false(summary.balance[0].balanced)
}

///|
/// A group that does not overlap on a variable is not reported as close.
///
/// The summary comes from a refusal -- the corpus cannot support an estimate
/// -- and the verdict still says the groups do not overlap.
test "a refusal's separated group is not reported as close" {
  let summary = @frontend.causal_summary(causal_refusal_payload())
  let verdict = @frontend.balance_verdict(summary.balance[0], en())
  assert_true(verdict.contains("do not overlap"))
}

///|
/// An estimate is not a refusal, however small it is.
test "an estimate is not read as a refusal" {
  let summary = @frontend.causal_summary(causal_payload())
  assert_false(summary.refused)
}

///|
/// The numbers are rounded for reading.
///
/// Fifteen decimals is not more precise than the corpus behind it, and it
/// makes the interval beside it unreadable.
test "the numbers are rounded to four places for reading" {
  assert_eq(@frontend.format_estimate(1.6893223918781355), "1.6893")
  assert_eq(@frontend.format_estimate(-3.077232996401808), "-3.0772")
  assert_eq(@frontend.format_estimate(2.0), "2.0")
}

///|
/// An interval reads as an interval.
test "an interval reads as an interval" {
  assert_eq(
    @frontend.format_interval(-3.077232996401808, 6.45587778015808),
    "[-3.0772, 6.4559]",
  )
}

///|
/// The causal panel's button sends the estimate click.
test "the causal panel sends the estimate click" {
  let seen : Array[@frontend.Msg] = []
  let _ = @frontend.causal_view(capturing_emit(seen), bare_model())
  let mut estimates = 0
  for msg in seen {
    match msg {
      @frontend.Msg::EstimateCausalClicked => estimates += 1
      _ => ()
    }
  }
  assert_eq(estimates, 1)
}

///|
/// A society payload, as the server sends it.
///
/// The collective standing in the lifeworld, with two moves out of it and one
/// move already taken.
fn society_payload() -> Json {
  {
    "state": "Claim",
    "state_label": "Validity claim",
    "state_gloss": "What one actor says, in words meant to be taken up by others.",
    "phase": "Language",
    "positions": [
      {
        "id": "World",
        "label": "Lifeworld",
        "gloss": "Where speakers meet.",
        "phase": "Life",
        "phase_label": "Life",
      },
      {
        "id": "Claim",
        "label": "Validity claim",
        "gloss": "A candidate for agreement.",
        "phase": "Language",
        "phase_label": "Language",
      },
    ],
    "transitions": [
      {
        "from": "World",
        "trigger": "RaiseClaims",
        "trigger_label": "Raise a validity claim",
        "to": "Claim",
        "to_label": "Validity claim",
      },
      {
        "from": "Claim",
        "trigger": "EnterDiscourse",
        "trigger_label": "Enter discourse",
        "to": "Discourse",
        "to_label": "Discourse",
      },
    ],
    "moves": [
      {
        "trigger": "EnterDiscourse",
        "trigger_label": "Enter discourse",
        "to": "Discourse",
        "to_label": "Discourse",
      },
      {
        "trigger": "Justify",
        "trigger_label": "Justify",
        "to": "Justification",
        "to_label": "Justification",
      },
    ],
    "gaps": [],
    "path": "research/society.yaml",
    "kind": "moved",
    "reason": "",
    "from": "World",
    "from_label": "Lifeworld",
  }
}

///|
/// The panel reads where the collective stands.
test "the society panel reads where the collective stands" {
  let summary = @frontend.society_summary(society_payload())
  assert_eq(summary.state, "Claim")
  assert_eq(summary.state_label, "Validity claim")
  assert_eq(
    summary.state_gloss,
    "What one actor says, in words meant to be taken up by others.",
  )
  assert_eq(summary.phase, "Language")
  assert_eq(summary.path, "research/society.yaml")
}

///|
/// The panel reads the moves the machine offers from here.
test "the society panel reads the moves the machine offers" {
  let summary = @frontend.society_summary(society_payload())
  assert_eq(summary.moves.length(), 2)
  assert_eq(summary.moves[0].trigger, "EnterDiscourse")
  assert_eq(summary.moves[0].to_label, "Discourse")
  assert_eq(summary.transitions.length(), 2)
  assert_eq(summary.positions.length(), 2)
}

///|
/// A position the vocabulary has no word for still shows the machine's name.
///
/// A blank where a name should be reads as "the machine has a state nobody
/// has a word for". The machine's own name is the next best thing, and it
/// is better than nothing.
test "the society panel falls back to the machine's name" {
  let payload : Json = { "state": "Claim" }
  let summary = @frontend.society_summary(payload)
  assert_eq(summary.state_label, "Claim")
}

///|
/// A payload with nothing in it does not take the panel down.
///
/// The backend is the only writer, so a missing field is a backend change
/// and not a reason for the page to die.
test "an empty society payload does not take the panel down" {
  let summary = @frontend.society_summary(Json::empty_object())
  assert_eq(summary.state, "")
  assert_eq(summary.moves.length(), 0)
  assert_eq(summary.gaps.length(), 0)
}

///|
/// The panel says what the last move did, and where it started.
test "the society panel says what the last move did" {
  let summary = @frontend.society_summary(society_payload())
  assert_eq(
    @frontend.society_outcome_sentence(summary, en()),
    "The collective moved from Lifeworld to Validity claim.",
  )
}

///|
/// A collective that has not moved yet has no sentence to say.
///
/// An empty sentence and a sentence about a move that did not happen look
/// the same to a reader, so the panel has to keep them apart.
test "a collective that has not moved has nothing to say" {
  let payload : Json = { "state": "World", "state_label": "Lifeworld" }
  let summary = @frontend.society_summary(payload)
  assert_eq(@frontend.society_outcome_sentence(summary, en()), "")
}

///|
/// A refusal keeps the panel showing where the collective stands.
///
/// The refusal and the machine arrive in the same body, so a move that does
/// not land does not blank the panel.
test "a refused move still leaves the collective where it was" {
  let payload : Json = {
    "state": "World",
    "state_label": "Lifeworld",
    "kind": "block",
    "reason": "From Lifeworld there is no \"Distort communication\" to take.",
    "moves": [
      {
        "trigger": "RaiseClaims",
        "trigger_label": "Raise a validity claim",
        "to": "Claim",
        "to_label": "Validity claim",
      },
    ],
  }
  let summary = @frontend.society_summary(payload)
  assert_eq(summary.kind, "block")
  assert_true(summary.reason.contains("Distort communication"))
  assert_eq(summary.state_label, "Lifeworld")
  assert_eq(summary.moves.length(), 1)
}

///|
/// The gaps in the vocabulary are read, not dropped.
///
/// A vocabulary that has fallen behind the machine is a defect, and the
/// panel's job is to show it.
test "the society panel reads the gaps in the vocabulary" {
  let payload : Json = { "gaps": ["position Nowhere"] }
  let summary = @frontend.society_summary(payload)
  assert_eq(summary.gaps.length(), 1)
  assert_eq(summary.gaps[0], "position Nowhere")
}

///|
/// The panel's button asks for the collective.
test "the society panel sends the read click" {
  let seen : Array[@frontend.Msg] = []
  let _ = @frontend.society_view(capturing_emit(seen), bare_model())
  let mut reads = 0
  for msg in seen {
    match msg {
      @frontend.Msg::SocietyReadClicked => reads += 1
      _ => ()
    }
  }
  assert_eq(reads, 1)
}

///|
/// Every move the machine offers is a button, and the button carries the
/// move's own name.
///
/// The label is for the reader and can be changed in the vocabulary file,
/// so the name is what has to travel.
test "the society panel offers a button for every move" {
  let seen : Array[@frontend.Msg] = []
  let model = { ..bare_model(), society: Some(society_payload()), }
  let _ = @frontend.society_view(capturing_emit(seen), model)
  let chosen : Array[String] = []
  for msg in seen {
    match msg {
      @frontend.Msg::SocietyStepClicked(trigger) => chosen.push(trigger)
      _ => ()
    }
  }
  assert_eq(chosen.length(), 2)
  assert_eq(chosen[0], "EnterDiscourse")
  assert_eq(chosen[1], "Justify")
}

///|
/// The click has to become a request to the society step endpoint.
test "the collective's move reaches the society step endpoint" {
  let (_, cmd) = @frontend.update(
    bare_model(),
    @frontend.Msg::SocietyStepClicked("EnterDiscourse"),
    silent_emit(),
  )
  let request = cmd.to_repr().to_string()
  assert_true(request.contains("/api/society/step"))
}

///|
/// The request names the move the reader picked.
///
/// The path carries the language as well: the names of the collective's
/// positions and moves come back in the language the request asked for.
test "the request names the move the reader picked" {
  let (path, body) = @frontend.society_step_request(
    "EnterDiscourse",
    @frontend.UiLang::chinese(),
  )
  assert_eq(path, "/api/society/step?lang=zh")
  assert_eq(@frontend.get_string(body, "trigger", ""), "EnterDiscourse")
}

///|
/// The request for the collective itself carries the language.
///
/// The names of the collective's positions and moves come back in the
/// language the request asked for, so a reader who has switched the interface
/// to Chinese is not handed the English names of the same machine.
test "the request for the collective carries the language" {
  assert_eq(
    @frontend.society_request(@frontend.UiLang::chinese()),
    "/api/society?lang=zh",
  )
  assert_eq(
    @frontend.society_request(@frontend.UiLang::english()),
    "/api/society?lang=en",
  )
}

///|
/// The request for the causal estimate carries the language.
///
/// The estimate is not only numbers. The overlap reading, the sensitivity
/// reading and the names of the controlled variables are sentences, and a
/// request that left the language off would hand a reader who had turned the
/// page into Chinese an English conclusion under Chinese headings.
test "the request for the causal estimate carries the language" {
  assert_eq(
    @frontend.causal_request(@frontend.UiLang::chinese()),
    "/api/research/causal?lang=zh",
  )
  assert_eq(
    @frontend.causal_request(@frontend.UiLang::english()),
    "/api/research/causal?lang=en",
  )
}

///|
/// The link that takes an exploration away carries the language.
///
/// The document the server sends is in the language the request asked for, so
/// a link that left the language off would hand a reader who had turned the
/// page into Chinese an English document -- with the download still working.
test "the export link carries the language" {
  assert_eq(
    @frontend.export_link(3, "md", @frontend.UiLang::chinese()),
    "/api/sessions/3/export?format=md&lang=zh",
  )
  assert_eq(
    @frontend.export_link(3, "json", @frontend.UiLang::english()),
    "/api/sessions/3/export?format=json&lang=en",
  )
}

///|
/// The collective's fields are distinguished by Eq.
///
/// rabbita drops an update whose new model compares equal to the old one,
/// so a society field that compared equal would be a field the screen
/// silently refuses to show.
test "Model Eq distinguishes the society fields" {
  let m = bare_model()
  assert_true(
    !Eq::equal(m, { ..m, society_error: "the collective is unavailable", }),
  )
}

///|
/// The language of the interface, and the words it is made of.
///
/// These are the tests for the layer the frontend carries on its own: the
/// backend's `Lang` is not reachable from here, because the two are separate
/// packages and separate targets, so the frontend has its own language type
/// and its own table of words.
///
/// The rules the layer has to keep:
///
///   - `zh` means Chinese and everything else means English, including a
///     language nobody has heard of.
///   - the query string that carries the language is the one the server
///     reads on the other end of the same request.
///   - the Chinese is Chinese. A word that is still English in the Chinese
///     table is a translation that did not happen, and a word that is the
///     same in both tables is a word nobody translated.
///   - a sentence with a hole in it is written in the language it is asked
///     for, rather than assembled from an English sentence.
test "the language is read out of the query string" {
  assert_true(
    Eq::equal(@frontend.UiLang::parse("zh"), @frontend.UiLang::chinese()),
  )
  assert_true(
    Eq::equal(@frontend.UiLang::parse("ZH"), @frontend.UiLang::chinese()),
  )
  assert_true(
    Eq::equal(@frontend.UiLang::parse("zh-CN"), @frontend.UiLang::chinese()),
  )
  assert_true(
    Eq::equal(@frontend.UiLang::parse("zh_Hant"), @frontend.UiLang::chinese()),
  )
  assert_true(
    Eq::equal(@frontend.UiLang::parse("en"), @frontend.UiLang::english()),
  )
  // A language this client has never heard of is answered rather than
  // refused: the reader still gets the interface, in the language it would
  // have got without asking.
  assert_true(
    Eq::equal(@frontend.UiLang::parse("fr"), @frontend.UiLang::english()),
  )
  assert_true(
    Eq::equal(@frontend.UiLang::parse(""), @frontend.UiLang::english()),
  )
  assert_true(
    Eq::equal(@frontend.UiLang::parse("zhongwen"), @frontend.UiLang::english()),
  )
}

///|
/// The tag the language is written as is the tag it is read from.
///
/// A round trip that did not come back would be a language the server and
/// the client disagreed about, and the disagreement would show up as a
/// panel in one language and a position name in another.
test "a language survives the round trip through its tag" {
  assert_eq(@frontend.UiLang::english().code(), "en")
  assert_eq(@frontend.UiLang::chinese().code(), "zh")
  assert_true(
    Eq::equal(
      @frontend.UiLang::parse(@frontend.UiLang::english().code()),
      @frontend.UiLang::english(),
    ),
  )
  assert_true(
    Eq::equal(
      @frontend.UiLang::parse(@frontend.UiLang::chinese().code()),
      @frontend.UiLang::chinese(),
    ),
  )
}

///|
/// The switch in the header switches to the other language.
test "the language switch switches to the other language" {
  assert_true(
    Eq::equal(@frontend.UiLang::english().other(), @frontend.UiLang::chinese()),
  )
  assert_true(
    Eq::equal(@frontend.UiLang::chinese().other(), @frontend.UiLang::english()),
  )
}

///|
/// The switch has to be a switch, not a label.
///
/// The header is the one place the reader can change the language from, and
/// the click has to reach the update: a button that renders and does nothing
/// is a control that lies.
test "the header offers a switch that asks for the other language" {
  let seen : Array[@frontend.Msg] = []
  let _ = @frontend.header(
    capturing_emit(seen),
    "index",
    [],
    @frontend.UiLang::english(),
  )
  let mut switches = 0
  for msg in seen {
    match msg {
      @frontend.Msg::LangToggled => switches += 1
      _ => ()
    }
  }
  assert_eq(switches, 1)
}

///|
/// The whole interface moves at once.
///
/// The words the client owns are the client's, but the words the machine
/// owns come back from the server, in the language the request asked for. A
/// switch that changed only the first kind would leave the panel saying "环"
/// above a position called Standing.
test "the language switch asks the server for the other language" {
  let (_, cmd) = @frontend.update(
    bare_model(),
    @frontend.Msg::LangToggled,
    silent_emit(),
  )
  let request = cmd.to_repr().to_string()
  assert_true(request.contains("?lang=zh"))
  assert_true(request.contains("/api/bootstrap"))
}

///|
/// The model carries the language, and the switch moves it.
///
/// rabbita drops an update whose new model compares equal to the old one, so
/// a language that compared equal would be a switch that changes nothing
/// visible.
test "the model carries the language and the switch moves it" {
  let m = bare_model()
  assert_true(Eq::equal(m.lang, @frontend.UiLang::english()))
  let (next, _) = @frontend.update(m, @frontend.Msg::LangToggled, silent_emit())
  assert_true(Eq::equal(next.lang, @frontend.UiLang::chinese()))
  assert_true(!Eq::equal(m, next))
}

///|
/// The interface opens in English.
///
/// The reader asks for the other language; nobody else does. An interface
/// that opened in Chinese on its own would be a page that had been asked a
/// question nobody asked.
test "the interface opens in English" {
  assert_true(Eq::equal(@frontend.initial().lang, @frontend.UiLang::english()))
}

///|
/// The Chinese is Chinese.
///
/// Every word of the interface's own table is checked against the English it
/// sits beside. A word that is the same in both is a word nobody
/// translated, and a word that is empty in the Chinese is a blank where a
/// button caption should be.
test "the Chinese table is Chinese" {
  assert_eq(zh().nav.workspace, "工作台")
  assert_eq(zh().nav.sessions, "会话")
  assert_eq(zh().nav.timeline, "时间线")
  assert_eq(zh().nav.not_found, "未找到")
  assert_eq(zh().nav.loading, "加载中…")
  assert_eq(zh().nav.server_unavailable, "服务不可用")
  assert_eq(zh().loop_panel.title, "环")
  assert_eq(zh().loop_panel.reset, "复位")
  assert_eq(zh().loop_panel.what_happened, "刚刚发生了什么")
  assert_eq(zh().loop_panel.run_so_far, "到此为止的记录")
  assert_eq(zh().loop_panel.open_sessions, "打开会话列表")
  assert_eq(zh().loop_panel.no_steps, "还没有步进。")
  assert_eq(zh().loop_panel.how_doing, "这段过程目前如何")
  assert_eq(zh().research.corpus_title, "语料")
  assert_eq(zh().research.read_corpus, "读取语料")
  assert_eq(zh().research.drive_with, "用它们驱动环")
  assert_eq(zh().research.untitled, "无标题")
  assert_eq(zh().research.trigger_mappings, "触发映射")
  assert_eq(zh().research.mapping_table, "映射表")
  assert_eq(zh().research.show_table, "显示表格")
  assert_eq(zh().research.the_table, "表格")
  assert_eq(zh().research.run_table, "运行这张表")
  assert_eq(zh().sessions.title, "会话")
  assert_eq(zh().sessions.new_session, "新建会话")
  assert_eq(zh().sessions.export_md, "导出 Markdown")
  assert_eq(zh().sessions.export_json, "导出 JSON")
  assert_eq(zh().sessions.rename, "重命名")
  assert_eq(zh().sessions.go_back, "回到这里")
  assert_eq(zh().sessions.fork, "从这里分叉")
  assert_eq(zh().sessions.other_roads, "走过的其他岔路")
  assert_eq(zh().sessions.really_delete, "真的要删除吗？")
  assert_eq(zh().sessions.delete, "删除")
  assert_eq(zh().sessions.open, "打开")
  assert_eq(zh().sessions.all_sessions, "所有会话")
  assert_eq(zh().sessions.no_sessions, "还没有会话。")
  assert_eq(zh().sessions.branch, "分叉")
  assert_eq(zh().sessions.branch_suffix, "（分叉）")
  assert_eq(zh().workspace.title, "工作台")
  assert_eq(zh().workspace.your_records, "你的记录")
  assert_eq(zh().workspace.question, "这属于哪个域？")
  assert_eq(zh().workspace.title_label, "标题")
  assert_eq(zh().workspace.body_label, "发生了什么")
  assert_eq(zh().workspace.delete, "删除")
  assert_eq(zh().workspace.target_none, "某个域")
  assert_eq(zh().workspace.no_domain, "先选一个域")
  assert_eq(zh().workspace.no_title, "给这条记录起个标题")
  assert_eq(zh().status.server_unreachable, "连不上服务器")
  assert_eq(zh().status.step_failed, "步进失败")
  assert_eq(zh().status.reset_failed, "复位失败")
  assert_eq(zh().status.loop_unavailable, "环的状态不可用")
  assert_eq(zh().status.research_unavailable, "研究数据不可用")
  assert_eq(zh().status.research_drive_failed, "研究驱动失败")
  assert_eq(zh().status.causal_unavailable, "因果推断不可用")
  assert_eq(zh().status.society_unavailable, "集体不可用")
  assert_eq(zh().status.move_unreached, "这一步没有到达服务器")
  assert_eq(zh().causal.title, "因果推断")
  assert_eq(zh().causal.estimate_button, "估计因果效应（DoubleML）")
  assert_eq(zh().causal.treatment, "处理变量")
  assert_eq(zh().causal.outcome, "结果变量")
  assert_eq(zh().causal.effect, "效应（θ）")
  assert_eq(zh().causal.standard_error, "标准误")
  assert_eq(zh().causal.confidence_interval, "95% 置信区间")
  assert_eq(zh().causal.documents, "文档")
  assert_eq(zh().causal.yes, "是")
  assert_eq(zh().causal.no, "否")
  assert_eq(zh().causal.variable, "变量")
  assert_eq(zh().causal.treated, "处理组")
  assert_eq(zh().causal.untreated, "未处理组")
  assert_eq(zh().causal.difference, "差异")
  assert_eq(zh().causal.verdict, "判定")
  assert_eq(zh().causal.overlap, "重叠")
  assert_eq(zh().causal.balance, "两组的均衡")
  assert_eq(zh().causal.how_wrong, "这可能错到什么程度？")
  assert_eq(zh().society.title, "社会")
  assert_eq(zh().society.read, "读取集体")
  assert_eq(zh().society.position, "位置")
  assert_eq(zh().society.phase, "阶段")
  assert_eq(zh().society.what_it_means, "这意味着什么")
  assert_eq(zh().society.what_it_can_do, "从这里能做什么")
  assert_eq(zh().society.the_machine, "机器")
  assert_eq(zh().society.positions, "位置")
  assert_eq(zh().society.moves_in_machine, "机器里的迁移")
  assert_eq(zh().society.words_from, "这些词来自")
  assert_eq(zh().society.shipped_words, "MAKED 自带的词")
  assert_eq(zh().society.behind_machine, "词汇落后于机器")
  assert_eq(zh().society.move_word, "迁移")
  assert_eq(zh().society.lands_at, "落到")
  assert_eq(zh().society.stayed, "集体停在原地。")
  assert_eq(zh().society.multi, "这一步让集体同时身处不止一处。")
  assert_eq(zh().society.no_move, "集体没有移动。")
}

///|
/// The English is the English it was.
///
/// The Chinese was written alongside the English rather than over it, so the
/// English is unchanged -- and an English word that changed by accident would
/// be a reader of the English documentation reading a word that is not
/// there.
test "the English table is the English it was" {
  assert_eq(en().nav.workspace, "Workspace")
  assert_eq(en().nav.sessions, "Sessions")
  assert_eq(en().nav.timeline, "Timeline")
  assert_eq(en().nav.not_found, "Not found")
  assert_eq(en().nav.loading, "Loading…")
  assert_eq(en().nav.server_unavailable, "Server unavailable")
  assert_eq(en().loop_panel.title, "Loop")
  assert_eq(en().loop_panel.reset, "Reset")
  assert_eq(en().loop_panel.what_happened, "What just happened")
  assert_eq(en().loop_panel.run_so_far, "The run so far")
  assert_eq(en().loop_panel.open_sessions, "open the sessions")
  assert_eq(en().loop_panel.no_steps, "No steps yet.")
  assert_eq(en().loop_panel.how_doing, "How the run is doing")
  assert_eq(en().research.corpus_title, "The Corpus")
  assert_eq(en().research.read_corpus, "Read the corpus")
  assert_eq(en().research.drive_with, "Drive the loop with them")
  assert_eq(en().research.untitled, "Untitled")
  assert_eq(en().research.trigger_mappings, "Trigger Mappings")
  assert_eq(en().research.mapping_table, "The mapping table")
  assert_eq(en().research.show_table, "Show the table")
  assert_eq(en().research.the_table, "The table")
  assert_eq(en().research.run_table, "Run this table")
  assert_eq(en().sessions.title, "Sessions")
  assert_eq(en().sessions.new_session, "New session")
  assert_eq(en().sessions.export_md, "Export Markdown")
  assert_eq(en().sessions.export_json, "Export JSON")
  assert_eq(en().sessions.rename, "Rename")
  assert_eq(en().sessions.go_back, "Go back to here")
  assert_eq(en().sessions.fork, "Fork from here")
  assert_eq(en().sessions.other_roads, "Other roads taken")
  assert_eq(en().sessions.really_delete, "Really delete?")
  assert_eq(en().sessions.delete, "Delete")
  assert_eq(en().sessions.open, "Open")
  assert_eq(en().sessions.all_sessions, "All sessions")
  assert_eq(en().sessions.no_sessions, "No sessions yet.")
  assert_eq(en().sessions.branch, "Branch")
  assert_eq(en().sessions.branch_suffix, " (branch)")
  assert_eq(en().workspace.title, "Workspace")
  assert_eq(en().workspace.your_records, "Your records")
  assert_eq(en().workspace.question, "Which domain does this belong to?")
  assert_eq(en().workspace.title_label, "Title")
  assert_eq(en().workspace.body_label, "What happened")
  assert_eq(en().workspace.delete, "Delete")
  assert_eq(en().workspace.target_none, "a domain")
  assert_eq(en().workspace.no_domain, "choose a domain first")
  assert_eq(en().workspace.no_title, "give the entry a title")
  assert_eq(en().status.server_unreachable, "could not reach the server")
  assert_eq(en().status.step_failed, "step failed")
  assert_eq(en().status.reset_failed, "reset failed")
  assert_eq(en().status.loop_unavailable, "loop status unavailable")
  assert_eq(en().status.research_unavailable, "research data unavailable")
  assert_eq(en().status.research_drive_failed, "research drive failed")
  assert_eq(en().status.causal_unavailable, "causal inference unavailable")
  assert_eq(en().status.society_unavailable, "the collective is unavailable")
  assert_eq(en().status.move_unreached, "the move did not reach the server")
  assert_eq(en().causal.title, "Causal Inference")
  assert_eq(en().causal.estimate_button, "Estimate Causal Effect (DoubleML)")
  assert_eq(en().causal.treatment, "Treatment")
  assert_eq(en().causal.outcome, "Outcome")
  assert_eq(en().causal.effect, "Effect (θ)")
  assert_eq(en().causal.standard_error, "Standard error")
  assert_eq(en().causal.confidence_interval, "95% confidence interval")
  assert_eq(en().causal.documents, "Documents")
  assert_eq(en().causal.yes, "yes")
  assert_eq(en().causal.no, "no")
  assert_eq(en().causal.variable, "Variable")
  assert_eq(en().causal.treated, "Treated")
  assert_eq(en().causal.untreated, "Untreated")
  assert_eq(en().causal.difference, "Difference")
  assert_eq(en().causal.verdict, "Verdict")
  assert_eq(en().causal.overlap, "Overlap")
  assert_eq(en().causal.balance, "Balance of the two groups")
  assert_eq(en().causal.how_wrong, "How wrong could this be?")
  assert_eq(en().society.title, "Society")
  assert_eq(en().society.read, "Read the Collective")
  assert_eq(en().society.position, "Position")
  assert_eq(en().society.phase, "Phase")
  assert_eq(en().society.what_it_means, "What it means")
  assert_eq(en().society.what_it_can_do, "What it can do from here")
  assert_eq(en().society.the_machine, "The machine")
  assert_eq(en().society.positions, "Positions")
  assert_eq(en().society.moves_in_machine, "Moves in the machine")
  assert_eq(en().society.words_from, "The words come from")
  assert_eq(en().society.shipped_words, "the words MAKED ships with")
  assert_eq(en().society.behind_machine, "The vocabulary is behind the machine")
  assert_eq(en().society.move_word, "Move")
  assert_eq(en().society.lands_at, "Lands at")
  assert_eq(en().society.stayed, "The collective stayed where it was.")
  assert_eq(
    en().society.multi,
    "The move left the collective more than one place to be.",
  )
  assert_eq(en().society.no_move, "The collective did not move.")
}

///|
/// No word of the interface is the same word in both languages.
///
/// A word that is the same in both is a word nobody translated, and it is
/// the failure a reader sees: a button that says "Reset" on a page that is
/// otherwise Chinese. The brand is not a word -- "MAKED" is "MAKED" in
/// both -- and it is not in the table.
test "no word of the interface is the same word in both languages" {
  let english = en()
  let chinese = zh()
  let pairs : Array[(String, String)] = [
    (english.nav.tagline, chinese.nav.tagline),
    (english.nav.workspace, chinese.nav.workspace),
    (english.nav.sessions, chinese.nav.sessions),
    (english.nav.timeline, chinese.nav.timeline),
    (english.nav.not_found, chinese.nav.not_found),
    (english.nav.loading, chinese.nav.loading),
    (english.nav.server_unavailable, chinese.nav.server_unavailable),
    (english.loop_panel.title, chinese.loop_panel.title),
    (english.loop_panel.loading_status, chinese.loop_panel.loading_status),
    (english.loop_panel.reset, chinese.loop_panel.reset),
    (english.loop_panel.blocked, chinese.loop_panel.blocked),
    (english.loop_panel.drive_slots, chinese.loop_panel.drive_slots),
    (english.loop_panel.what_happened, chinese.loop_panel.what_happened),
    (english.loop_panel.run_so_far, chinese.loop_panel.run_so_far),
    (english.loop_panel.open_sessions, chinese.loop_panel.open_sessions),
    (english.loop_panel.no_steps, chinese.loop_panel.no_steps),
    (english.loop_panel.how_doing, chinese.loop_panel.how_doing),
    (english.research.corpus_title, chinese.research.corpus_title),
    (english.research.read_corpus, chinese.research.read_corpus),
    (english.research.drive_with, chinese.research.drive_with),
    (english.research.not_read, chinese.research.not_read),
    (english.research.no_documents, chinese.research.no_documents),
    (english.research.untitled, chinese.research.untitled),
    (english.research.trigger_mappings, chinese.research.trigger_mappings),
    (english.research.mapping_table, chinese.research.mapping_table),
    (english.research.show_table, chinese.research.show_table),
    (english.research.the_table, chinese.research.the_table),
    (english.research.run_table, chinese.research.run_table),
    (english.research.table_running, chinese.research.table_running),
    (english.research.saving, chinese.research.saving),
    (english.research.table_unavailable, chinese.research.table_unavailable),
    (english.research.table_refused, chinese.research.table_refused),
    (english.research.table_not_saved, chinese.research.table_not_saved),
    (english.sessions.title, chinese.sessions.title),
    (english.sessions.lede, chinese.sessions.lede),
    (english.sessions.name_label, chinese.sessions.name_label),
    (english.sessions.name_placeholder, chinese.sessions.name_placeholder),
    (english.sessions.new_session, chinese.sessions.new_session),
    (english.sessions.export_md, chinese.sessions.export_md),
    (english.sessions.export_json, chinese.sessions.export_json),
    (english.sessions.rename, chinese.sessions.rename),
    (english.sessions.go_back, chinese.sessions.go_back),
    (english.sessions.fork, chinese.sessions.fork),
    (english.sessions.no_steps, chinese.sessions.no_steps),
    (english.sessions.other_roads, chinese.sessions.other_roads),
    (english.sessions.other_roads_note, chinese.sessions.other_roads_note),
    (english.sessions.really_delete, chinese.sessions.really_delete),
    (english.sessions.delete, chinese.sessions.delete),
    (english.sessions.delete_title, chinese.sessions.delete_title),
    (english.sessions.open, chinese.sessions.open),
    (english.sessions.all_sessions, chinese.sessions.all_sessions),
    (english.sessions.no_sessions, chinese.sessions.no_sessions),
    (english.sessions.run_so_far, chinese.sessions.run_so_far),
    (english.sessions.timeline, chinese.sessions.timeline),
    (english.sessions.started, chinese.sessions.started),
    (english.sessions.opened, chinese.sessions.opened),
    (english.sessions.went_back, chinese.sessions.went_back),
    (english.sessions.forked, chinese.sessions.forked),
    (english.sessions.renamed, chinese.sessions.renamed),
    (english.sessions.forgot, chinese.sessions.forgot),
    (english.sessions.give_name, chinese.sessions.give_name),
    (english.sessions.starting, chinese.sessions.starting),
    (english.sessions.opening, chinese.sessions.opening),
    (english.sessions.going_back, chinese.sessions.going_back),
    (english.sessions.forking, chinese.sessions.forking),
    (english.sessions.renaming, chinese.sessions.renaming),
    (english.sessions.deleting, chinese.sessions.deleting),
    (english.sessions.confirm_delete, chinese.sessions.confirm_delete),
    (english.sessions.branch, chinese.sessions.branch),
    (english.sessions.branch_suffix, chinese.sessions.branch_suffix),
    (english.workspace.title, chinese.workspace.title),
    (english.workspace.lede, chinese.workspace.lede),
    (english.workspace.your_records, chinese.workspace.your_records),
    (english.workspace.question, chinese.workspace.question),
    (english.workspace.title_label, chinese.workspace.title_label),
    (english.workspace.title_placeholder, chinese.workspace.title_placeholder),
    (english.workspace.body_label, chinese.workspace.body_label),
    (english.workspace.body_placeholder, chinese.workspace.body_placeholder),
    (english.workspace.save_to, chinese.workspace.save_to),
    (english.workspace.target_none, chinese.workspace.target_none),
    (english.workspace.delete, chinese.workspace.delete),
    (english.workspace.saving, chinese.workspace.saving),
    (english.workspace.deleting, chinese.workspace.deleting),
    (english.workspace.empty, chinese.workspace.empty),
    (english.workspace.refused, chinese.workspace.refused),
    (english.workspace.removed, chinese.workspace.removed),
    (english.workspace.no_domain, chinese.workspace.no_domain),
    (english.workspace.wrong_domain, chinese.workspace.wrong_domain),
    (english.workspace.no_title, chinese.workspace.no_title),
    (english.status.server_unreachable, chinese.status.server_unreachable),
    (english.status.loop_unavailable, chinese.status.loop_unavailable),
    (english.status.step_failed, chinese.status.step_failed),
    (english.status.reset_failed, chinese.status.reset_failed),
    (english.status.research_unavailable, chinese.status.research_unavailable),
    (english.status.research_drive_failed, chinese.status.research_drive_failed),
    (english.status.causal_unavailable, chinese.status.causal_unavailable),
    (english.status.society_unavailable, chinese.status.society_unavailable),
    (english.status.move_unreached, chinese.status.move_unreached),
    (english.causal.title, chinese.causal.title),
    (english.causal.lede, chinese.causal.lede),
    (english.causal.estimate_button, chinese.causal.estimate_button),
    (english.causal.empty, chinese.causal.empty),
    (english.causal.not_made, chinese.causal.not_made),
    (english.causal.groups_looked, chinese.causal.groups_looked),
    (english.causal.treatment, chinese.causal.treatment),
    (english.causal.outcome, chinese.causal.outcome),
    (english.causal.effect, chinese.causal.effect),
    (english.causal.standard_error, chinese.causal.standard_error),
    (english.causal.confidence_interval, chinese.causal.confidence_interval),
    (english.causal.documents, chinese.causal.documents),
    (english.causal.controlled_nothing, chinese.causal.controlled_nothing),
    (english.causal.robustness, chinese.causal.robustness),
    (english.causal.worst_case, chinese.causal.worst_case),
    (english.causal.sign_survives, chinese.causal.sign_survives),
    (english.causal.yes, chinese.causal.yes),
    (english.causal.no, chinese.causal.no),
    (english.causal.what_estimated, chinese.causal.what_estimated),
    (english.causal.what_controlled, chinese.causal.what_controlled),
    (english.causal.confounders_note, chinese.causal.confounders_note),
    (english.causal.balance, chinese.causal.balance),
    (english.causal.overlap, chinese.causal.overlap),
    (english.causal.overlap_yes, chinese.causal.overlap_yes),
    (english.causal.what_that_means, chinese.causal.what_that_means),
    (english.causal.how_wrong, chinese.causal.how_wrong),
    (english.causal.impact_note, chinese.causal.impact_note),
    (english.causal.no_balance, chinese.causal.no_balance),
    (english.causal.variable, chinese.causal.variable),
    (english.causal.treated, chinese.causal.treated),
    (english.causal.untreated, chinese.causal.untreated),
    (english.causal.difference, chinese.causal.difference),
    (english.causal.verdict, chinese.causal.verdict),
    (english.causal.verdict_no_overlap, chinese.causal.verdict_no_overlap),
    (english.causal.verdict_close, chinese.causal.verdict_close),
    (english.causal.verdict_differ, chinese.causal.verdict_differ),
    (english.society.title, chinese.society.title),
    (english.society.lede, chinese.society.lede),
    (english.society.read, chinese.society.read),
    (english.society.not_read, chinese.society.not_read),
    (english.society.stayed, chinese.society.stayed),
    (english.society.multi, chinese.society.multi),
    (english.society.no_move, chinese.society.no_move),
    (english.society.where_stands, chinese.society.where_stands),
    (english.society.position, chinese.society.position),
    (english.society.phase, chinese.society.phase),
    (english.society.what_it_means, chinese.society.what_it_means),
    (english.society.what_it_can_do, chinese.society.what_it_can_do),
    (english.society.the_machine, chinese.society.the_machine),
    (english.society.positions, chinese.society.positions),
    (english.society.moves_in_machine, chinese.society.moves_in_machine),
    (english.society.words_from, chinese.society.words_from),
    (english.society.shipped_words, chinese.society.shipped_words),
    (english.society.behind_machine, chinese.society.behind_machine),
    (english.society.behind_machine_note, chinese.society.behind_machine_note),
    (english.society.no_move_out, chinese.society.no_move_out),
    (english.society.move_word, chinese.society.move_word),
    (english.society.lands_at, chinese.society.lands_at),
  ]
  for pair in pairs {
    assert_true(pair.0 != pair.1)
    assert_true(pair.1 != "")
  }
}

///|
/// A sentence with a hole in it is written in the language it is asked for.
///
/// These are the sentences the interface assembles rather than reads: the
/// number of steps, the name of a slot, the place the collective moved to. A
/// template that produced the English in both cases would be a Chinese
/// sentence with an English sentence inside it.
test "the sentences with a hole in them are written in the language" {
  assert_eq(@frontend.step_caption(en(), "Attack"), "Step → Attack")
  assert_eq(@frontend.step_caption(zh(), "攻击"), "步进 → 攻击")
  assert_eq(@frontend.no_edge(en(), "Action"), "Action · no edge here")
  assert_eq(@frontend.no_edge(zh(), "行动"), "行动 · 此处无出边")
  assert_eq(
    @frontend.undecided_situation(en(), "2"),
    "The table offers 2 outgoing edges here and declines to choose between them. Pick one on purpose.",
  )
  assert_eq(
    @frontend.undecided_situation(zh(), "2"),
    "表格在这里给出 2 条出边，却不肯替你在其中选一条。请自己选一条。",
  )
  assert_eq(
    @frontend.normal_situation(en(), "3"),
    "3 of the 8 slots can move this position. The rest have no outgoing edge here and will do nothing.",
  )
  assert_eq(
    @frontend.normal_situation(zh(), "3"),
    "8 个槽里有 3 个能移动这个位置。其余的在这里没有出边，按下去什么也不会发生。",
  )
  assert_eq(
    @frontend.way_out(en(), "2", "Situation"),
    "The table offered 2 ways out of here through Situation and would not choose between them. Pick one:",
  )
  assert_eq(
    @frontend.way_out(zh(), "2", "处境"),
    "表格通过处境给出 2 条出路，却不肯替你选。请选一条：",
  )
  assert_eq(@frontend.drive_slot(en(), "act"), "drive: act")
  assert_eq(@frontend.drive_slot(zh(), "act"), "驱动槽：act")
  assert_eq(
    @frontend.recording_into(en(), "First run", "4"),
    "Recording into “First run” · 4 steps · ",
  )
  assert_eq(
    @frontend.recording_into(zh(), "First run", "4"),
    "正记录到“First run” · 4 步 · ",
  )
  assert_eq(@frontend.metric_reading(en(), "2", "8"), "2 of 8")
  assert_eq(@frontend.metric_reading(zh(), "2", "8"), "2 / 8")
  assert_eq(@frontend.corpus_source(en(), "arxiv"), "Reading: arxiv")
  assert_eq(@frontend.corpus_source(zh(), "arxiv"), "正在读取：arxiv")
  assert_eq(@frontend.not_json(en(), "boom"), "that is not JSON: boom")
  assert_eq(@frontend.not_json(zh(), "boom"), "那不是 JSON：boom")
  assert_eq(@frontend.steps_on_path(en(), "4"), "4 steps on this path")
  assert_eq(@frontend.steps_on_path(zh(), "4"), "这条路径上有 4 步")
  assert_eq(@frontend.other_steps(en(), "2"), " · 2 other steps recorded")
  assert_eq(@frontend.other_steps(zh(), "2"), " · 另有 2 步被记录")
  assert_eq(@frontend.session_steps(en(), "7"), "7 steps")
  assert_eq(@frontend.session_steps(zh(), "7"), "7 步")
  assert_eq(@frontend.save_to(en(), "the M domain"), "Save to the M domain")
  assert_eq(@frontend.save_to(zh(), "M 域"), "保存到M 域")
  assert_eq(@frontend.domain_target(en(), "M"), "the M domain")
  assert_eq(@frontend.domain_target(zh(), "M"), "M 域")
  assert_eq(
    @frontend.saved_entry(en(), "A failure", "M"),
    "Saved “A failure” to the M domain.",
  )
  assert_eq(
    @frontend.saved_entry(zh(), "A failure", "M"),
    "已把“A failure”保存到 M 域。",
  )
  assert_eq(@frontend.documents_count(en(), "40", "20"), "40 (20 treated)")
  assert_eq(
    @frontend.documents_count(zh(), "40", "20"),
    "40（其中 20 被处理）",
  )
  assert_eq(
    @frontend.collective_moved_to(en(), "Validity claim"),
    "The collective moved to Validity claim.",
  )
  assert_eq(
    @frontend.collective_moved_to(zh(), "有效性主张"),
    "集体移到了有效性主张。",
  )
  assert_eq(
    @frontend.collective_moved_from(en(), "Lifeworld", "Validity claim"),
    "The collective moved from Lifeworld to Validity claim.",
  )
  assert_eq(
    @frontend.collective_moved_from(zh(), "生活世界", "有效性主张"),
    "集体从生活世界移到了有效性主张。",
  )
  assert_eq(
    @frontend.nothing_at(en(), "nowhere"),
    "Nothing at /nowhere. Try one of the five domains, or head back to the index.",
  )
  assert_eq(
    @frontend.nothing_at(zh(), "nowhere"),
    "/nowhere 上什么都没有。可以去看看五个域中的一个，或者回到首页。",
  )
}

///|
/// The name of a domain comes from the server, not from a table in here.
///
/// The client used to keep its own list of the five domain names, in both
/// languages, and keep it in step with the machine by hand -- nothing checked
/// it, so a name could change in the model and stay in the client. The server
/// holds both languages of a page now and sends the one that was asked for,
/// so the client asks and is told.
///
/// What the client can be checked on is the record it holds: the name in it
/// is the name the server sent, in the language the server sent it in.
test "the domain name comes from the server" {
  let pages = @frontend.decode_pages({
    "pages": [
      {
        "slug": "model",
        "title": "模型",
        "letter": "M",
        "role": "模型构建者",
        "summary": "模型构建者",
        "body": "<p>迁移表。</p>",
        "in_navigation": true,
        "sort": 1,
      },
    ],
  })
  assert_eq(pages.length(), 1)
  assert_eq(pages[0].title, "模型")
  assert_eq(pages[0].role, "模型构建者")
  assert_eq(pages[0].body, "<p>迁移表。</p>")
  // The letter is still the stable name of a domain: the page behind the
  // letter is the same page whichever language it is read in.
  assert_eq(pages[0].letter, "M")
}

///|
/// The requests carry the language.
///
/// The words the machine owns come back in the language the request asked
/// for, so a request that does not carry the language gets the English
/// positions under a Chinese panel.
test "the requests carry the language" {
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::LangToggled,
    silent_emit(),
  )
  let (_, cmd) = @frontend.update(
    model,
    @frontend.Msg::StepClicked,
    silent_emit(),
  )
  let request = cmd.to_repr().to_string()
  assert_true(request.contains("/api/loop/step"))
  assert_true(request.contains("?lang=zh"))
}

///|
/// The choice of a successor carries the language too.
///
/// The path is built in one place, and a path that lost the language would
/// answer in English while everything else answered in Chinese.
test "the choice of a successor carries the language" {
  let (path, body) = @frontend.target_step_request(
    "occasion",
    "Urgency",
    @frontend.UiLang::chinese(),
  )
  assert_eq(path, "/api/loop/step/occasion?lang=zh")
  assert_eq(@frontend.get_string(body, "target", ""), "Urgency")
}

///|
/// The loop status carries the mode, the modes, and the domains.
///
/// The backend computed all three and the frontend threw all three away, so
/// the page could not say how the loop was running and could not offer to
/// change it: the reader was shown a machine whose rules they could not see
/// and could not touch.
test "the loop status carries the mode, the modes, and the domains" {
  let status = @frontend.decode_loop_status(mode_status())
  assert_eq(status.mode, "structured")
  assert_eq(status.modes.length(), 2)
  assert_eq(status.modes[0].key, "structured")
  assert_eq(status.modes[0].designation, "Structured")
  assert_eq(status.modes[1].key, "free")
  assert_eq(status.modes[1].designation, "Free")
  assert_eq(status.domains.length(), 3)
  assert_eq(status.domains[0].letter, "M")
  assert_eq(status.domains[0].title, "Model")
  assert_eq(status.domains[2].letter, "K")
  assert_eq(status.domains[2].title, "Knowledge")
}

///|
/// The mode that is in force is found by its machine word.
///
/// The word is the one the server sent and the one the server parses, so the
/// page and the server are talking about the same mode rather than two that
/// happen to look alike.
test "the mode in force is found by its machine word" {
  let status = @frontend.decode_loop_status(mode_status())
  match @frontend.find_mode(status, "free") {
    Some(mode) => assert_eq(mode.designation, "Free")
    None => assert_true(false)
  }
  assert_true(@frontend.find_mode(status, "sideways") is None)
}

///|
/// The reader can choose how the loop runs.
///
/// The server answers `POST /api/loop/mode/:mode` and before this the page
/// had no way to ask for it: a capability the server has and the reader
/// cannot reach is a capability the reader does not have.
test "the reader can choose how the loop runs" {
  let (_, cmd) = @frontend.update(
    bare_model(),
    @frontend.Msg::ModeClicked("free"),
    silent_emit(),
  )
  let request = cmd.to_repr().to_string()
  assert_true(request.contains("/api/loop/mode/free"))
  assert_true(request.contains("Post"))
}

///|
/// The reader can start the run again from a domain of the ring.
///
/// The server answers `POST /api/loop/reset/:domain` and the page could only
/// reset to the domain the run began in.
test "the reader can start the run again from a domain" {
  let (_, cmd) = @frontend.update(
    bare_model(),
    @frontend.Msg::DomainResetClicked("K"),
    silent_emit(),
  )
  let request = cmd.to_repr().to_string()
  assert_true(request.contains("/api/loop/reset/K"))
  assert_true(request.contains("Post"))
}

///|
/// A refused mode says why.
///
/// The status code never reaches the client -- rabbita hands over the body
/// whatever the status was -- so the body is the only place a reason can come
/// from. A refusal without one is a shrug.
test "a refused mode says why" {
  let body : Json = {
    "error": "unknown_mode",
    "mode": "nonsense",
    "reason": "The server does not know a mode called 'nonsense'.",
  }
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::LoopModeSet(Ok(body)),
    silent_emit(),
  )
  assert_eq(
    model.loop_error,
    "The server does not know a mode called 'nonsense'.",
  )
}

///|
/// A domain the server does not know says why, too.
///
/// The same rule as the mode: the run that could not be started is refused
/// with a reason, and the reason is what the reader is shown.
test "a refused domain says why" {
  let body : Json = {
    "error": "unknown_domain",
    "domain": "ZZ",
    "reason": "The server does not know a domain called 'ZZ'.",
  }
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::LoopReset(Ok(body)),
    silent_emit(),
  )
  assert_eq(model.loop_error, "The server does not know a domain called 'ZZ'.")
}

///|
/// The loop panel offers the modes and the domains.
///
/// A reader who cannot see how to change the mode, or where the run can
/// start, has not got the choice at all: the control has to be on the panel,
/// not in the source.
test "the loop panel offers the modes and the domains" {
  let seen : Array[@frontend.Msg] = []
  let status = @frontend.decode_loop_status(mode_status())
  let model = { ..bare_model(), loop_status: Some(status), }
  let _ = @frontend.loop_view(capturing_emit(seen), model)
  let modes : Array[String] = []
  let domains : Array[String] = []
  for msg in seen {
    match msg {
      @frontend.Msg::ModeClicked(key) => modes.push(key)
      @frontend.Msg::DomainResetClicked(letter) => domains.push(letter)
      _ => ()
    }
  }
  assert_eq(modes.length(), 2)
  assert_true(modes.contains("structured"))
  assert_true(modes.contains("free"))
  assert_eq(domains.length(), 3)
  assert_true(domains.contains("M"))
  assert_true(domains.contains("D"))
  assert_true(domains.contains("K"))
}

///|
/// The loop panel says which mode is in force.
///
/// A reader who cannot tell which mode they are in cannot tell what the
/// buttons will do -- and a mode that is in force but not marked is a rule
/// the reader is living under without knowing it.
test "the loop panel says which mode is in force" {
  let status = @frontend.decode_loop_status(mode_status())
  assert_eq(
    @frontend.mode_class(status, "structured"),
    " maked-loop-mode--current",
  )
  assert_eq(@frontend.mode_class(status, "free"), "")
}

///|
/// The panel's sentences are in the language the reader is reading in.
test "the mode and the domain sentences are in the language" {
  assert_eq(
    @frontend.mode_now(en(), "Structured"),
    "How the loop runs. Now: Structured.",
  )
  assert_eq(
    @frontend.mode_now(zh(), "结构化"),
    "环现在这样跑：结构化。",
  )
  assert_eq(@frontend.domain_label(en(), "M", "Model"), "M · Model")
  assert_eq(@frontend.domain_label(zh(), "M", "模型"), "M · 模型")
}

///|
/// A loop status that carries a mode and a ring of domains.
fn mode_status() -> Json {
  {
    "current_domain": "M",
    "current_title": "Model",
    "current_position": "Standing",
    "current_position_label": "Standing",
    "current_gloss": "A person standing.",
    "next_domain": "D",
    "drive_slot": "Ask",
    "drive_slot_name": "ask",
    "blocked": false,
    "undecided": false,
    "open_slots": [],
    "history_length": 0,
    "history": [],
    "mode_key": "structured",
    "modes": [
      {
        "key": "structured",
        "designation": "Structured",
        "gloss": "Follows the ring order, each domain driven by its slot.",
      },
      {
        "key": "free",
        "designation": "Free",
        "gloss": "Any slot may drive, exploring the state space.",
      },
    ],
    "domain_states": [
      { "domain": "M", "title": "Model" },
      { "domain": "D", "title": "Data" },
      { "domain": "K", "title": "Knowledge" },
    ],
  }
}

///|
/// The record being corrected goes into the form.
///
/// The reader corrects what is on the screen, not what they remember of it,
/// so the form is filled from the record itself.
test "the record being corrected goes into the form" {
  let entries = @frontend.decode_entries(workspace_entries())
  let model = { ..bare_model(), entries, }
  let (after, _) = @frontend.update(
    model,
    @frontend.Msg::EntryEditClicked(7),
    silent_emit(),
  )
  assert_eq(after.entry_editing, 7)
  assert_eq(after.draft_domain, "M")
  assert_eq(after.draft_title, "my model")
  assert_eq(after.draft_body, "what I believe")
}

///|
/// The correction reaches the server as a request to that record.
///
/// The verb matters as much as the path: a record is *changed*, and the
/// server's route is a PUT. And the id in the path is the record's own, so
/// the correction lands on the record the reader picked.
test "the correction reaches the server as a request to that record" {
  let entries = @frontend.decode_entries(workspace_entries())
  let model = {
    ..bare_model(),
    entries,
    entry_editing: 7,
    draft_domain: "D",
    draft_title: "my model, corrected",
    draft_body: "and more",
  }
  let (_, cmd) = @frontend.update(
    model,
    @frontend.Msg::EntryUpdateClicked,
    silent_emit(),
  )
  let request = cmd.to_repr().to_string()
  assert_true(request.contains("/api/entries/7"))
  assert_true(request.contains("Put"))
}

///|
/// A correction leaves the record where it was.
///
/// The id and the time are the record's own: a corrected record is not a new
/// record, and the workspace's order is the order the records were written
/// in.
test "a correction leaves the record where it was" {
  let entries = @frontend.decode_entries(workspace_entries())
  let model = { ..bare_model(), entries, entry_editing: 7, }
  let body : Json = {
    "entry": {
      "id": "7",
      "domain": "D",
      "title": "my model, corrected",
      "body": "and more",
    },
    "updated": true,
  }
  let (after, _) = @frontend.update(
    model,
    @frontend.Msg::EntryUpdated(Ok(body)),
    silent_emit(),
  )
  assert_eq(after.entries.length(), 1)
  assert_eq(after.entries[0].id, 7)
  assert_eq(after.entries[0].created_at, "2026-11-01T00:00:00Z")
  assert_eq(after.entries[0].domain, "D")
  assert_eq(after.entries[0].title, "my model, corrected")
  assert_eq(after.entry_editing, 0)
  assert_eq(after.draft_title, "")
}

///|
/// A refused entry correction says why.
///
/// The status code never reaches the client, so the body is the only place a
/// reason can come from.
test "a refused entry correction says why" {
  let body : Json = {
    "error": "not_found",
    "id": 7,
    "reason": "There is no record numbered 7.",
  }
  let (after, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::EntryUpdated(Ok(body)),
    silent_emit(),
  )
  assert_eq(after.workspace_error, "There is no record numbered 7.")
}

///|
/// The workspace offers the way to correct a record.
///
/// A record that could only be created and removed could not be corrected, and
/// a correction the reader has to find in the source is not one they can make.
test "the workspace offers the way to correct a record" {
  let seen : Array[@frontend.Msg] = []
  let entries = @frontend.decode_entries(workspace_entries())
  let model = { ..bare_model(), entries, }
  let _ = @frontend.workspace_view(capturing_emit(seen), model)
  let mut edits = 0
  for msg in seen {
    match msg {
      @frontend.Msg::EntryEditClicked(id) => {
        edits += 1
        assert_eq(id, 7)
      }
      _ => ()
    }
  }
  assert_eq(edits, 1)
}

///|
/// Leaving a correction alone leaves the record alone.
test "leaving a correction alone leaves the record alone" {
  let entries = @frontend.decode_entries(workspace_entries())
  let model = {
    ..bare_model(),
    entries,
    entry_editing: 7,
    draft_title: "half written",
    draft_body: "half written",
  }
  let (after, _) = @frontend.update(
    model,
    @frontend.Msg::EntryEditCancelled,
    silent_emit(),
  )
  assert_eq(after.entry_editing, 0)
  assert_eq(after.draft_title, "")
  assert_eq(after.entries[0].title, "my model")
}

///|
/// The panel says how much of the corpus was read.
///
/// A corpus of two hundred read as twenty is not a corpus of twenty, and the
/// panel that shows twenty without saying why is a panel that misreports what
/// it looked at.
test "the panel says how much of the corpus was read" {
  let documents : Array[Json] = [{ "title": "one" }, { "title": "two" }]
  let model = {
    ..bare_model(),
    research_documents: documents,
    research_total: 200,
    research_capped: true,
  }
  let sentence = @frontend.corpus_read_sentence(en(), model)
  assert_true(sentence.contains("2"))
  assert_true(sentence.contains("200"))
  assert_true(sentence.contains("left unread"))
}

///|
/// A corpus that was read whole is not said to have been capped.
test "a corpus that was read whole says so" {
  let documents : Array[Json] = [{ "title": "one" }, { "title": "two" }]
  let model = {
    ..bare_model(),
    research_documents: documents,
    research_total: 2,
    research_capped: false,
  }
  let sentence = @frontend.corpus_read_sentence(en(), model)
  assert_true(sentence.contains("all 2"))
  assert_true(!sentence.contains("left unread"))
}

///|
/// A corpus that could not be read has no size to report.
///
/// The size of a corpus that was never read is not a fact, and the panel
/// already says why it could not be read.
test "a corpus that was not read says nothing about its size" {
  let model = { ..bare_model(), research_total: 0, research_capped: false, }
  assert_eq(@frontend.corpus_read_sentence(en(), model), "")
}

///|
/// The count comes from the server's answer, not from the client's own count.
test "the corpus count comes from the server's answer" {
  let body : Json = {
    "documents": [{ "id": "1", "title": "one" }],
    "count": 1,
    "total": 200,
    "capped": true,
  }
  let (after, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::ResearchLoaded(Ok(body)),
    silent_emit(),
  )
  assert_eq(after.research_total, 200)
  assert_true(after.research_capped)
}

///|
/// The sentence is in the reader's language.
test "the corpus count sentence is in the language" {
  assert_eq(
    @frontend.corpus_read(en(), "20", "200", true),
    "Read 20 of 200 documents. The rest were left unread — the limit you set is why.",
  )
  assert_eq(
    @frontend.corpus_read(en(), "20", "20", false),
    "Read all 20 documents.",
  )
  assert_eq(
    @frontend.corpus_read(zh(), "20", "200", true),
    "读了 200 份文档中的 20 份。其余的没有读——这是你设的上限。",
  )
}

///|
/// The workspace's records, as the server sends them.
fn workspace_entries() -> Json {
  {
    "entries": [
      {
        "id": "7",
        "domain": "M",
        "title": "my model",
        "body": "what I believe",
        "created_at": "2026-11-01T00:00:00Z",
      },
    ],
  }
}

///|
/// The client's own sentences are in the language too.
///
/// The workspace's refusals are written by the client rather than the
/// server, and they are the sentences a reader sees first when something is
/// wrong.
test "the client's own refusals are in the language" {
  let domains = ["M", "D", "E", "A", "K"]
  assert_eq(
    @frontend.draft_problem(domains, "", "a title", en()),
    "choose a domain first",
  )
  assert_eq(
    @frontend.draft_problem(domains, "", "a title", zh()),
    "先选一个域",
  )
  assert_eq(
    @frontend.draft_problem(domains, "M", "", zh()),
    "给这条记录起个标题",
  )
  assert_eq(
    @frontend.branch_name("First exploration", zh()),
    "First exploration（分叉）",
  )
  assert_eq(@frontend.branch_name("", zh()), "分叉")
}

///|
/// The reader's own words go into the form.
///
/// What the reader corrects has to be what is on the screen and not what they
/// remember of it, so the page's own title and body are the form's starting
/// point.
test "the reader's words go into the form" {
  let model = { ..bare_model(), pages: [page("model", "M", 0, true)], }
  let (after, _) = @frontend.update(
    model,
    @frontend.Msg::PageEditClicked("model"),
    silent_emit(),
  )
  assert_eq(after.page_editing, "model")
  assert_eq(after.page_draft_title, "model")
  assert_eq(after.page_draft_body, "<p>body</p>")
}

///|
/// The correction goes to the page it corrects.
///
/// The request names the page the reader picked. A correction that went to
/// whatever page the client happened to be holding would be a correction of
/// the wrong page, and the server would answer "not found" with no reason.
test "the correction reaches the page it corrects" {
  let model = {
    ..bare_model(),
    pages: [page("model", "M", 0, true)],
    page_editing: "model",
    page_draft_title: "A better name",
    page_draft_body: "The body I meant.",
  }
  let (_, cmd) = @frontend.update(
    model,
    @frontend.Msg::PageUpdateClicked,
    silent_emit(),
  )
  let request = cmd.to_repr().to_string()
  assert_true(request.contains("/api/pages/model"))
}

///|
/// The correction says which language it is in.
///
/// A page is said twice, in two languages, and the reader corrects the one
/// they are reading. A correction that did not say so would land in the
/// wrong language, and the reader's words would appear on the other side of
/// the page.
test "the correction says which language it is in" {
  let model = {
    ..bare_model(),
    pages: [page("model", "M", 0, true)],
    page_editing: "model",
    page_draft_title: "A better name",
    page_draft_body: "The body I meant.",
    lang: @frontend.UiLang::chinese(),
  }
  let (_, cmd) = @frontend.update(
    model,
    @frontend.Msg::PageUpdateClicked,
    silent_emit(),
  )
  let request = cmd.to_repr().to_string()
  assert_true(request.contains("lang=zh"))
}

///|
/// A correction without a title does not go out.
///
/// The same rule the server applies, checked here so that the common mistake
/// gives a sentence straight away instead of a round trip that comes back
/// refused.
test "a correction without a title is refused before it is sent" {
  let model = {
    ..bare_model(),
    pages: [page("model", "M", 0, true)],
    page_editing: "model",
    page_draft_title: "   ",
    page_draft_body: "The body I meant.",
  }
  let (after, cmd) = @frontend.update(
    model,
    @frontend.Msg::PageUpdateClicked,
    silent_emit(),
  )
  assert_eq(after.page_error, en().pages.no_title)
  assert_eq(after.page_notice, "")
  // Nothing was sent: the command is the "none" the model always returns
  // when it has nothing to ask the server for.
  assert_true(!cmd.to_repr().to_string().contains("/api/pages/"))
}

///|
/// The corrected page is put back on the screen.
///
/// The server answers with the page as it now stands, so the client puts the
/// reader's own words back rather than guessing what was stored.
test "the corrected page is put back on the screen" {
  let body : Json = {
    "page": {
      "slug": "model",
      "title": "A better name",
      "body": "The body I meant.",
      "corrected": true,
      "corrected_at": "2026-11-01T00:00:00Z",
    },
  }
  let model = {
    ..bare_model(),
    pages: [page("model", "M", 0, true)],
    page_editing: "model",
  }
  let (after, _) = @frontend.update(
    model,
    @frontend.Msg::PageUpdated(Ok(body)),
    silent_emit(),
  )
  assert_eq(after.pages.length(), 1)
  assert_eq(after.pages[0].title, "A better name")
  assert_eq(after.pages[0].body, "The body I meant.")
  assert_true(after.pages[0].corrected)
  assert_eq(after.pages[0].corrected_at, "2026-11-01T00:00:00Z")
  // The form is closed: the correction is done.
  assert_eq(after.page_editing, "")
  assert_eq(after.page_draft_title, "")
  assert_true(after.page_notice != "")
}

///|
/// The corrected page keeps its place.
///
/// Correcting a page does not make it a new page: it keeps its slug and its
/// order, so the navigation does not reshuffle under the reader.
test "the corrected page keeps its place" {
  let body : Json = {
    "page": {
      "slug": "model",
      "title": "A better name",
      "body": "The body I meant.",
      "corrected": true,
    },
  }
  let model = {
    ..bare_model(),
    pages: [
      page("index", "", -1, false),
      page("model", "M", 0, true),
      page("data", "D", 1, true),
    ],
    page_editing: "model",
  }
  let (after, _) = @frontend.update(
    model,
    @frontend.Msg::PageUpdated(Ok(body)),
    silent_emit(),
  )
  assert_eq(after.pages.length(), 3)
  assert_eq(after.pages[0].slug, "index")
  assert_eq(after.pages[1].slug, "model")
  assert_eq(after.pages[2].slug, "data")
  assert_eq(after.pages[1].sort, 0)
  assert_true(after.pages[1].in_navigation)
}

///|
/// A refused page correction says why.
///
/// The status code never reaches the client -- rabbita's HTTP client hands
/// over the body whatever the status was -- so the body is the only place a
/// reason can come from. A refusal that lost its reason would be a click
/// that did nothing and said nothing.
test "a refused page correction says why" {
  let body : Json = {
    "error": "not_found",
    "slug": "model",
    "reason": "There is no page called 'model'.",
  }
  let model = { ..bare_model(), page_editing: "model", }
  let (after, _) = @frontend.update(
    model,
    @frontend.Msg::PageUpdated(Ok(body)),
    silent_emit(),
  )
  assert_eq(after.page_error, "There is no page called 'model'.")
  assert_eq(after.page_notice, "")
}

///|
/// A refusal with no reason still says something.
///
/// The server's reason is used when there is one, and the server's own code
/// is used when there is not -- a refusal that said nothing at all would be a
/// click that did nothing and said nothing.
test "a refusal with no reason still says something" {
  let model = { ..bare_model(), page_editing: "model", }
  let (after, _) = @frontend.update(
    model,
    @frontend.Msg::PageUpdated(Ok({ "error": "not_found" })),
    silent_emit(),
  )
  assert_eq(after.page_error, "not_found")
  // And with neither a reason nor a code, the client says it in its own
  // words rather than showing a blank.
  let (bare, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::PageUpdated(Ok({})),
    silent_emit(),
  )
  assert_eq(bare.page_error, en().pages.refused)
}

///|
/// A correction that cannot reach the server says so.
test "a correction that cannot reach the server says so" {
  let model = { ..bare_model(), page_editing: "model", }
  let (after, _) = @frontend.update(
    model,
    @frontend.Msg::PageUpdated(Err(TestError("down"))),
    silent_emit(),
  )
  assert_eq(after.page_error, en().status.server_unreachable)
}

///|
/// The page says whose words they are.
///
/// The reader has to be able to tell their own words from the seed's. A page
/// that speaks the reader's words without saying so is a page they cannot
/// trust.
test "the page says whose words they are" {
  assert_eq(@frontend.page_corrected_mark(en()), en().pages.corrected)
  assert_eq(@frontend.page_corrected_mark(zh()), zh().pages.corrected)
}

///|
/// The client says what is missing, in the reader's language.
test "the client's own sentences about a page are in the language" {
  assert_eq(
    @frontend.page_correction_problem(en(), "   "),
    "give the page a title",
  )
  assert_eq(
    @frontend.page_correction_problem(zh(), "   "),
    "给这一页起个标题",
  )
  assert_eq(@frontend.page_correction_problem(en(), "a title"), "")
}

///|
/// The sentences about a page are in both languages.
test "the words about a page are in both languages" {
  assert_eq(en().pages.edit, "Correct this page")
  assert_eq(en().pages.save_change, "Save the change")
  assert_eq(en().pages.cancel, "Leave it")
  assert_eq(en().pages.no_title, "give the page a title")
  assert_eq(zh().pages.edit, "改一改这一页")
  assert_eq(zh().pages.save_change, "保存修改")
  assert_eq(zh().pages.cancel, "不改了")
  assert_eq(zh().pages.no_title, "给这一页起个标题")
}

///|
/// A refused step says why.
///
/// The reader clicked a slot the machine does not have. The server refuses
/// with a reason in the body -- the status code never reaches the client, so
/// the body is the only place a reason can come from -- and this client used
/// to swallow the refusal: it took every answer as a step that had happened,
/// cleared the error and decoded a status out of a body that carries no
/// status at all. The page looked normal, the button looked broken, and
/// nothing said what had been refused.
test "a refused step says why instead of looking like a step that did nothing" {
  let refusal = Json::object({
    "error": "unknown_slot",
    "slot": "nope",
    "reason": "The server does not know a slot called 'nope'.",
  })
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::LoopStepped(Ok(refusal)),
    silent_emit(),
  )
  assert_true(model.loop_error.contains("does not know a slot"))
  // And the panel is not taken apart by the refusal. A refusal is not a
  // status, so decoding one out of a body that carries no status would
  // replace the panel's own with an empty one -- the reader would lose what
  // the panel was showing to be told about a refusal.
  assert_true(model.loop_status is None)
}

///|
/// A step that happened still updates the panel.
///
/// The refusal is read out of the body, so a body that carries no refusal
/// must still be taken as the step it is -- otherwise every ordinary step
/// would be reported as a failure and the panel would never move.
test "a step that happened still updates the panel" {
  let answer = Json::object({
    "current_domain": "D",
    "current_position": "Data",
    "history_length": 1,
    "slots": [],
  })
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::LoopStepped(Ok(answer)),
    silent_emit(),
  )
  assert_eq(model.loop_error, "")
  assert_true(model.loop_status is Some(_))
}

///
/// The machine panel: which machine is running, and the machines on offer.
///
/// The machine is a file, and it decides what every other panel means -- the
/// domains, the positions, the slots and the words for them. Until the panel
/// existed the only way to change it was to restart the server with a
/// different variable, which a reader of a page cannot do. So the claim is a
/// chain, and every link in it is a test: the list is asked for, the switch is
/// a PUT that names the file, the answer moves the loop with the machine, a
/// refusal leaves the machine running, and a file the server cannot read is
/// offered without a button that would do nothing.

///|
/// The machines on offer reach the server as a request to the models endpoint.
test "the machines reach the server as a request to the models endpoint" {
  let (_, cmd) = @frontend.update(
    bare_model(),
    @frontend.Msg::MachinesReadClicked,
    silent_emit(),
  )
  let request = cmd.to_repr().to_string()
  assert_true(request.contains("/api/models"))
  assert_true(request.contains("Get"))
}

///|
/// The request asks for the list in the reader's language.
///
/// The name of a machine is written by the machine, so a Chinese reader wants
/// the Chinese name back -- the same rule the collective's request follows.
test "the machines request carries the language" {
  let zh = @frontend.machines_request(@frontend.UiLang::chinese())
  let en = @frontend.machines_request(@frontend.UiLang::english())
  assert_true(zh.contains("?lang=zh"))
  assert_true(en.contains("?lang=en"))
}

///|
/// The switch is a PUT that names the machine's file.
///
/// The verb matters as much as the path: a machine is *replaced*, and the
/// server's route is a PUT. The body names the file rather than an index into
/// a list the client is holding, because a list is a copy and a copy can be
/// one machine out of date.
test "the switch reaches the server as a PUT naming the file" {
  let (_, cmd) = @frontend.update(
    bare_model(),
    @frontend.Msg::MachineSwitchClicked("models/toy.json"),
    silent_emit(),
  )
  let request = cmd.to_repr().to_string()
  assert_true(request.contains("/api/model"))
  assert_true(request.contains("Put"))
}

///|
/// The body the switch sends is the path the reader chose, under `path`.
///
/// The command's own rendering does not show the body, so the body is read off
/// the builder the arm uses -- the same builder, so what is checked is what
/// goes over the wire. The server reads the file out of this one field and
/// answers a request without it with the built-in machine, which would look
/// like a switch that silently ignored the reader.
test "the switch body names the file under path" {
  let (_, body) = @frontend.machine_switch_request("models/toy.json")
  match body {
    Object(fields) =>
      match fields.get("path") {
        Some(@json.String(value)) => assert_eq(value, "models/toy.json")
        _ => fail("the body should carry the path as a string")
      }
    _ => fail("the body should be an object")
  }
}

///|
/// The built-in machine is the empty path, which is the way back to it.
test "the built-in machine is the empty path" {
  let (path, _body) = @frontend.machine_switch_request("")
  assert_eq(path, "/api/model")
}

///|
/// The list the server sent becomes the list the panel shows.
test "the machines the server offered become the panel's list" {
  let answer : Json = {
    "directory": "models",
    "current": "models/toy.json",
    "models": [
      {
        "path": "",
        "name": "MAKED (pyroduct)",
        "current": false,
        "readable": true,
        "builtin": true,
        "reason": "",
      },
      {
        "path": "models/toy.json",
        "name": "Toy machine",
        "current": true,
        "readable": true,
        "builtin": false,
        "reason": "",
      },
    ],
  }
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::MachinesLoaded(Ok(answer)),
    silent_emit(),
  )
  assert_eq(model.machines.length(), 2)
  assert_eq(model.machine_directory, "models")
  assert_eq(model.machine_path, "models/toy.json")
  assert_eq(model.machine_error, "")
}

///|
/// The answer to a switch moves the loop with the machine.
///
/// A switch resets the loop and opens a new exploration on the new machine, so
/// the position, the slot vocabulary and the session state are all the new
/// machine's. They travel in the same body as the machine -- one click, one
/// hop -- because this client's request chain is the shape it is known to
/// survive.
test "the answer to a switch moves the loop with the machine" {
  let answer : Json = {
    "current_domain": "I",
    "current_position": "Raw idea",
    "drive_slot": "Ask",
    "blocked": false,
    "undecided": true,
    "open_slots": [],
    "history": [],
    "slots": [],
    "model": { "id": "toy", "name": "Toy machine" },
    "name": "Toy machine",
    "path": "models/toy.json",
    "session": { "id": 7, "name": "Toy machine" },
    "research_slot": "",
  }
  let (model, _) = @frontend.update(
    bare_model(),
    @frontend.Msg::MachineSwitched(Ok(answer)),
    silent_emit(),
  )
  assert_eq(model.machine_error, "")
  assert_eq(model.machine_path, "models/toy.json")
  assert_true(model.machine_notice.contains("Toy machine"))
  // The position and the vocabulary came with it, from the same body.
  assert_true(model.loop_status is Some(_))
}

///|
/// A refused switch leaves the machine that was running where it was.
///
/// Half a machine is worse than the one that was there: the server refuses a
/// file it cannot read as a machine and changes nothing, and the panel has to
/// say that rather than going blank or claiming the switch landed.
test "a refused switch leaves the machine running and says why" {
  let refusal : Json = {
    "error": "unreadable_model",
    "path": "models/broken.json",
    "reason": "the file could not be read as a machine this version understands",
  }
  let (model, _) = @frontend.update(
    { ..bare_model(), machine_path: "models/toy.json", },
    @frontend.Msg::MachineSwitched(Ok(refusal)),
    silent_emit(),
  )
  assert_eq(model.machine_path, "models/toy.json")
  assert_true(model.machine_error.contains("could not be read"))
  assert_eq(model.machine_notice, "")
}

///|
/// The panel marks the machine that is now running.
///
/// The mark is derived from the answer's path rather than from a list fetched
/// again: a second request would be a second hop for a fact the answer already
/// carried, and the list a reader is looking at would flicker.
test "the list marks the machine that is now running" {
  let items : Array[Json] = [
    { "path": "", "name": "MAKED (pyroduct)", "current": true },
    { "path": "models/toy.json", "name": "Toy machine", "current": false },
  ]
  let marked = @frontend.mark_current_machine(items, "models/toy.json")
  assert_eq(marked.length(), 2)
  assert_eq(@frontend.get_bool(marked[0], "current", true), false)
  assert_eq(@frontend.get_bool(marked[1], "current", false), true)
}

///|
/// The panel sends the fetch click.
test "the machine panel sends the fetch click" {
  let seen : Array[@frontend.Msg] = []
  let _ = @frontend.machine_view(capturing_emit(seen), bare_model())
  let mut fetches = 0
  for msg in seen {
    match msg {
      @frontend.Msg::MachinesReadClicked => fetches += 1
      _ => ()
    }
  }
  assert_eq(fetches, 1)
}

///|
/// The panel offers a button for every machine that can be run, and no other.
///
/// A button that exists and cannot work is worse than no button: pressing it
/// and seeing nothing is how a working refusal reads as a broken page. So the
/// machine that is running gets no button (it is already running) and a file
/// the server cannot read gets no button (it cannot be run) -- and the
/// built-in one, which is neither, gets one, carrying the empty path.
test "the panel offers a button for every machine that can be run" {
  let seen : Array[@frontend.Msg] = []
  let items : Array[Json] = [
    {
      "path": "",
      "name": "MAKED (pyroduct)",
      "current": false,
      "readable": true,
      "builtin": true,
      "reason": "",
    },
    {
      "path": "models/toy.json",
      "name": "Toy machine",
      "current": true,
      "readable": true,
      "builtin": false,
      "reason": "",
    },
    {
      "path": "models/broken.json",
      "name": "",
      "current": false,
      "readable": false,
      "builtin": false,
      "reason": "this file cannot be read as a machine",
    },
  ]
  let model = {
    ..bare_model(),
    machines: items,
    machine_path: "models/toy.json",
    machine_directory: "models",
  }
  let _ = @frontend.machine_view(capturing_emit(seen), model)
  let paths : Array[String] = []
  for msg in seen {
    match msg {
      @frontend.Msg::MachineSwitchClicked(path) => paths.push(path)
      _ => ()
    }
  }
  assert_eq(paths.length(), 1)
  assert_eq(paths[0], "")
}
