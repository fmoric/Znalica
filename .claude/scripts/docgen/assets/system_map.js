(function () {
  "use strict";
  var DATA = JSON.parse(document.getElementById("data").textContent);
  var NS = "http://www.w3.org/2000/svg", PARTS = DATA.components, AT = DATA.layout.at, W = DATA.layout.box[0], H = DATA.layout.box[1];
  function h(tag, attrs, text) {
    var el = document.createElement(tag);
    for (var k in (attrs || {})) { el.setAttribute(k, attrs[k]); }
    if (text !== undefined) { el.textContent = text; }
    return el;
  }
  function s(tag, attrs, text) {
    var el = document.createElementNS(NS, tag);
    for (var k in (attrs || {})) { el.setAttribute(k, attrs[k]); }
    if (text !== undefined) { el.textContent = text; }
    return el;
  }
  function most(a, b) { return (b.refs || 0) - (a.refs || 0) || (a.id < b.id ? -1 : 1); }
  var byId = Object.create(null), used = Object.create(null);
  PARTS.forEach(function (c) { byId[c.id] = c; used[c.id] = []; });
  PARTS.forEach(function (c) { c.depends_on.forEach(function (d) { used[d.id].push({ id: c.id, refs: d.refs }); }); });

  PARTS.forEach(function (c) { used[c.id].sort(most); });

  // ---- the graph; the script that wrote this page computed where each box goes
  var g = document.getElementById("graph");
  g.setAttribute("viewBox", "0 0 " + DATA.layout.width + " " + DATA.layout.height);
  g.setAttribute("width", DATA.layout.width);
  g.setAttribute("height", DATA.layout.height);
  var defs = s("defs");
  [["arr", "--arrow"], ["arr-dep", "--dep"], ["arr-used", "--used"]].forEach(function (m) {
    var mark = s("marker", { id: m[0], viewBox: "0 0 10 10", refX: 9, refY: 5, markerUnits: "userSpaceOnUse", markerWidth: 9, markerHeight: 9, orient: "auto" });
    var tip = s("path", { d: "M0,0 L10,5 L0,10 z" });
    tip.style.fill = "var(" + m[1] + ")";
    mark.appendChild(tip); defs.appendChild(mark);
  });
  g.appendChild(defs);
  var edges = [], nodes = Object.create(null);
  PARTS.forEach(function (c) {
    c.depends_on.forEach(function (d) {
      var x1 = AT[c.id][0], y1 = AT[c.id][1] + H / 2, x2 = AT[d.id][0] + W, y2 = AT[d.id][1] + H / 2, mx = (x1 + x2) / 2, bend = mx;
      if (AT[c.id][0] === AT[d.id][0]) { x1 += W; bend = x1 + 50; mx = x1 + 37; }      // a cycle: both in one column
      var line = s("path", { "class": "edge", d: "M" + x1 + "," + y1 + " C" + bend + "," + y1 + " " + bend + "," + y2 + " " + x2 + "," + y2, "marker-end": "url(#arr)" });
      var count = s("text", { "class": "count", x: mx, y: (y1 + y2) / 2 + 3.5, "text-anchor": "middle" }, d.refs === null ? "" : String(d.refs));
      g.appendChild(line); g.appendChild(count);
      edges.push({ from: c.id, to: d.id, line: line, count: count });
    });
  });
  var pick = document.getElementById("pick");
  PARTS.forEach(function (c) {
    var n = s("g", { "class": "node", tabindex: "0", role: "button", "aria-label": c.title, transform: "translate(" + AT[c.id].join(",") + ")" });
    n.appendChild(s("title", {}, c.title));
    n.appendChild(s("rect", { width: W, height: H, rx: 6 }));
    n.appendChild(s("text", { x: W / 2, y: H / 2 + 4, "text-anchor": "middle" }, c.id.length > 24 ? c.id.slice(0, 23) + "\u2026" : c.id));
    n.addEventListener("click", function () { select(c.id); });
    n.addEventListener("keydown", function (e) { if (e.key === "Enter" || e.key === " ") { e.preventDefault(); select(c.id); } });
    g.appendChild(n); nodes[c.id] = n;
    pick.appendChild(h("option", { value: c.id }, c.id));
  });
  pick.addEventListener("change", function () { select(pick.value); });

  function select(id) {
    var c = byId[id], deps = Object.create(null), users = Object.create(null), d = document.getElementById("detail"), dl = h("dl");
    c.depends_on.forEach(function (x) { deps[x.id] = 1; });
    used[id].forEach(function (x) { users[x.id] = 1; });
    PARTS.forEach(function (x) {
      nodes[x.id].setAttribute("class", "node " + (x.id === id ? "sel" : deps[x.id] && users[x.id] ? "both" : deps[x.id] ? "dep" : users[x.id] ? "used" : "dim"));
      nodes[x.id].setAttribute("aria-pressed", x.id === id ? "true" : "false");
    });
    edges.forEach(function (e) {
      var kind = e.from === id ? "dep" : e.to === id ? "used" : "dim";
      e.line.setAttribute("class", "edge " + kind);
      e.line.setAttribute("marker-end", "url(#arr" + (kind === "dim" ? "" : "-" + kind) + ")");
      e.count.setAttribute("class", "count " + kind);
    });
    pick.value = id;
    var view = g.parentNode, x = AT[id][0];
    if (x < view.scrollLeft || x + W > view.scrollLeft + view.clientWidth) { view.scrollLeft = x + W / 2 - view.clientWidth / 2; }
    d.textContent = "";
    d.appendChild(h("h3", {}, c.title));
    d.appendChild(h("div", {}, c.purpose));
    function row(name, value) {
      var dd = h("dd", {}, typeof value === "string" ? value : undefined);
      if (typeof value !== "string") {
        value.forEach(function (x, i) {
          var b = h("button", { type: "button" }, x.id);
          b.addEventListener("click", function () { select(x.id); });
          dd.appendChild(b);
          dd.appendChild(document.createTextNode((x.refs === null ? "" : " [" + x.refs + "]") + (i < value.length - 1 ? ", " : "")));
        });
        if (!value.length) { dd.textContent = "none"; }
      }
      dl.appendChild(h("dt", {}, name)); dl.appendChild(dd);
    }
    row("Where", c.paths.join(", "));
    row("Size", c.files + (c.files === 1 ? " file" : " files") + (c.lines ? ", " + c.lines + " lines of Python" : ""));
    row("Depends on", c.depends_on);
    row("Used by", used[id]);
    row("Tested by", c.tested_by.join(", ") || "none");
    if (c.parent) { row("Inside", c.parent); }
    if (c["implements"]) { row("Implements", c["implements"].join(", ")); }
    (c.specs || []).forEach(function (x) { row("Spec", x.path + (x.status ? ": " + x.status : "")); });
    d.appendChild(dl);
  }
  // Open on the component with the most links.
  var first = PARTS[0];
  PARTS.forEach(function (c) { if (c.depends_on.length + used[c.id].length > first.depends_on.length + used[first.id].length) { first = c; } });
  select(first.id);
})();
