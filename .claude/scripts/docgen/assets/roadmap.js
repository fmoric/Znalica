(function () {
  "use strict";
  var DATA = JSON.parse(document.getElementById("data").textContent);
  var BASE = document.querySelector("main").getAttribute("data-base");
  var COLOUR = { "designed": "designed", "in progress": "progress", "blocked": "unknown", "unknown": "unknown",
    "done": "done", "deferred": "deferred", "rejected": "deferred", "superseded": "deferred" };
  function colour(state) { return "--c:var(--s-" + (Object.prototype.hasOwnProperty.call(COLOUR, state) ? COLOUR[state] : "planned") + ")"; }
  function h(tag, attrs) {
    var el = document.createElement(tag);
    for (var k in (attrs || {})) { el.setAttribute(k, attrs[k]); }
    for (var i = 2; i < arguments.length; i++) {
      var c = arguments[i];
      if (c) { el.appendChild(typeof c === "string" ? document.createTextNode(c) : c); }
    }
    return el;
  }
  // A web address or a path with a file ending is a link; any other source, such as a person's answer, is text.
  function source(src) {
    if (/^https?:\/\/\S+$/.test(src)) { return h("a", { href: src }, src.replace(/^https?:\/\/(www\.)?/, "")); }
    if (/^(?!\/)[\w.\/-]+\.\w+(#\S+)?$/.test(src)) { return h("a", { href: BASE + src }, src); }
    return h("span", {}, src);
  }

  var items = DATA.items, byId = Object.create(null);
  items.forEach(function (it) { byId[it.id] = it; });
  var counted = items.filter(function (it) { return !it.container; });
  document.getElementById("meta").textContent = "Built at " + DATA.commit + " (" + DATA.generated + ")" +
    (DATA.uncommitted_changes ? " plus uncommitted changes" : "") + ". " + counted.length + " items in " + (items.length - counted.length) + " themes.";

  // ---- state buttons
  var active = Object.create(null), buttons = [], cards = [], lanes = [];
  var filters = document.getElementById("filters");
  function apply() {
    buttons.forEach(function (b) { b.el.setAttribute("aria-pressed", active[b.state] ? "true" : "false"); });
    cards.forEach(function (c) { c.el.hidden = !active[c.state]; });
    lanes.forEach(function (l) { l.none.hidden = !l.cards.length || l.cards.some(function (c) { return active[c.state]; }); });
  }
  DATA.states.forEach(function (s) {
    var n = counted.filter(function (it) { return it.state === s; }).length;
    if (!n) { return; }      // a state that only a theme has
    active[s] = true;
    var b = h("button", { type: "button", style: colour(s) }, h("span", { "class": "dot" }), s + " (" + n + ")");
    b.addEventListener("click", function () { active[s] = !active[s]; apply(); });
    buttons.push({ el: b, state: s });
    filters.appendChild(b);
  });
  var all = h("button", { type: "button" }, "show all");
  all.addEventListener("click", function () { DATA.states.forEach(function (s) { active[s] = true; }); apply(); });
  filters.appendChild(all);

  // ---- one lane per theme, open work first
  function theme(it) {
    var up = it.parent;
    while (up && !byId[up].container) { up = byId[up].parent; }
    return up || null;
  }
  // As roadmap.py, ordered(): by the marks.
  var RANK = { high: 0, medium: 1, low: 3 };
  function byMark(a, b) {
    function key(it) { return [it.importance ? RANK[it.importance] : 2, it.due || "9999", it.blocks ? 0 : 1, items.indexOf(it)]; }
    var x = key(a), y = key(b);
    for (var i = 0; i < x.length; i++) { if (x[i] !== y[i]) { return x[i] < y[i] ? -1 : 1; } }
    return 0;
  }
  function two(n) { return (n < 10 ? "0" : "") + n; }
  var now = new Date(), today = now.getFullYear() + "-" + two(now.getMonth() + 1) + "-" + two(now.getDate());
  function ended(it) { return it.state === "done" || it.state === "rejected" || it.state === "superseded"; }
  function card(it) {
    var c = h("div", { "class": "card", style: colour(it.state) }, h("div", { "class": "id" }, it.id), h("div", { "class": "st" }, it.state), h("h4", {}, it.title));
    if (it.parent && !byId[it.parent].container) { c.appendChild(h("p", {}, "Part of " + it.parent)); }
    if (it.requires) { c.appendChild(h("p", {}, "Needs " + it.requires.join(", "))); }
    if (it.importance) { c.appendChild(h("p", it.importance === "high" ? { "class": "strong" } : {}, "Importance " + it.importance)); }
    if (it.due) { c.appendChild(h("p", it.due < today ? { "class": "late" } : {}, "Due " + it.due + (it.due < today ? ", passed" : ""))); }
    if (it.blocks) { c.appendChild(h("p", {}, "Blocks: " + it.blocks)); }
    if (it.target) { c.appendChild(h("p", {}, "Target " + it.target)); }
    if (it.note) { c.appendChild(h("p", {}, it.note)); }
    c.appendChild(h("p", {}, source(it.source)));
    return { el: c, state: it.state };
  }
  function lane(title, sub, id) {
    var own = counted.filter(function (it) { return theme(it) === id; });
    if (id === null && !own.length) { return; }
    var track = h("div", { "class": "track" }), none = h("p", { "class": "sub" }, "No item in the states shown.");
    var made = own.filter(function (it) { return !ended(it); }).sort(byMark).concat(own.filter(ended)).map(card);
    made.forEach(function (c) { track.appendChild(c.el); cards.push(c); });
    lanes.push({ cards: made, none: none });
    document.getElementById("lanes").appendChild(h("section", { "class": "lane" }, h("h3", {}, title), sub ? h("p", { "class": "sub" }, sub) : null, track, none));
  }
  items.filter(function (it) { return it.container; }).forEach(function (t) {
    lane(t.title, t.id + ": " + t.state + ", from its items. " + (t.parent ? "Part of " + t.parent + ". " : "") + t.dates +
      (t.requires ? " Needs " + t.requires.join(", ") + "." : "") + (t.note ? " " + t.note : ""), t.id);
  });
  lane("In no theme", "", null);
  apply();

  // ---- tables
  function table(id, head, rows, empty) {
    var t = document.getElementById(id), tr = h("tr", {});
    if (!rows.length) { t.parentNode.replaceChild(h("p", { "class": "meta" }, empty), t); return; }
    head.forEach(function (x) { tr.appendChild(h("th", { scope: "col" }, x)); });
    t.appendChild(tr);
    rows.forEach(function (r) {
      var row = h("tr", {});
      r.forEach(function (x, i) { row.appendChild(h("td", i === 0 ? { "class": "nowrap" } : {}, x)); });
      t.appendChild(row);
    });
  }
  table("decided", ["When", "Decision", "Source"], DATA.decided.map(function (d) { return [d.when || "not recorded", d.decision, source(d.source || "not recorded")]; }),
    "No decision is recorded in the notes.");
  table("rules", ["Rule", "Meaning", "Items"], DATA.rules.map(function (r) { return [r.id, r.meaning, String(r.items)]; }), "");
  var w = document.getElementById("warnings");
  if (!DATA.warnings.length) { w.appendChild(h("p", { "class": "meta" }, "None.")); }
  DATA.warnings.forEach(function (t) { w.appendChild(h("div", { "class": "warn" }, t)); });
})();
