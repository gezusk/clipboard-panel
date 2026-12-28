// The Clipboard Panel page. It draws what the helper gives it and passes clicks on. The helper decides everything else.
//
// The page must stay in Internet Explorer's old page mode. In the newest one, the sidebar's "System" object arrives as
// plain text and its background isn't drawn. So: no JSON, no addEventListener, no array helpers, and icons are images.
//
// Copied text is only ever set with innerText, never as HTML, so web code inside a clip can't run.
(function () {
  var CLASS_ID = "{A4E0C6D1-53B7-4F0E-8A2B-91D7C35E6F28}";
  var CLASS_NAME = "ClipboardPanel.Panel";
  var ASSEMBLY = "ClipboardPanel, Version=@VERSION@, Culture=neutral, PublicKeyToken=null";
  var THUMB_HEIGHT = 96, EDGE = 5, ROUND = 6, FOOT = 14; // FOOT: the strip under the list, which the bottom edge is dragged by
  var LOOK_MS = 250, WATCH_MS = 50, SIZE_MS = 30, SETTLE_MS = 150, TYPING_MS = 150, RETRY_MS = 10000, PAGE_ROWS = 60;

  var TABS = [
    { name: "text", title: "Text", empty: "Text and links you copy will appear here." },
    { name: "media", title: "Media", empty: "Pictures, audio and video you copy will appear here." },
    { name: "files", title: "Files", empty: "Files and folders you copy will appear here." },
    { name: "pinned", title: "Pinned", empty: "To keep a clip here, right-click it and choose Pin." }
  ];
  var ICONS = { Text: "text", Link: "web", Image: "media", Picture: "media", Audio: "play", Video: "play", File: "files", Folder: "files", Mixed: "files" };

  var helper = null, timer = null, retry = null;
  var arrivals = null; // the helper's count of new clips when last drawn
  var seen = -1, current = "text", wanted = PAGE_ROWS, total = 0;
  var drawn = {};      // rows on the page, by clip id
  var hovered = null, paused = false;
  // Searching. The page looks at the search box many times a second, because the sidebar doesn't pass on every event.
  var watcher = null;
  var typed = "", typedAt = 0; // what's in the box, and since when
  var searched = "";           // what the list was last searched for
  var cursor = false;          // the cursor is in the box and typing goes to the panel
  var shortcuts = 0;           // the helper's count when last looked at
  var chosen = null;           // the clip picked with the arrow keys
  var order = [], counts = {}; // ids of the rows as listed, and how many clips each tab has
  // Filters
  var SPANS = ["Today", "Yesterday", "Last 7 days", "Last 30 days"];
  var MONTHS = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];
  var WEEK = ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"];
  var filtering = false;  // the filter choices are open
  var month = null;       // the month the calendar shows, or null when it's closed
  var picked = null;      // the days lit in the calendar, until OK
  var filtersDrawn = "", labelsDrawn = "";
  // Size
  var width = 280, height = 1000;
  var sizing = null;      // the timer that follows the mouse while an edge is dragged
  var inset = 0;          // how far the drag strips keep off the edges, while the size is changing
  var resized = false;    // something still has to be drawn again for a new size
  var room = 0;           // how tall the screen lets the panel be, when last looked at
  // The look
  var looks = 0;          // the helper's number for the look that's shown
  var sheet = null;       // main.css as it came
  var pics = {};          // the pictures in the chosen colors, by name. The others are the ones that came with the gadget.
  var face = "Segoe UI", px = 13; // the interface font
  var taller = 0, taller12 = 0;   // how much taller its lines are than usual, at the main size and the size for pills
  var tight = false;      // the filter box needs a scroll bar
  // See-through
  var solid = "images/panel.png"; // the background without any content on it
  var faded = 0;       // how see-through the panel is shown, in percent
  var stale = false;   // something on the page has changed since its picture was made
  var again = [];      // when to look once more, because small pictures arrive a little later
  var wait = 0;        // no more tries until then
  var icons = {};      // addresses of the programs' icons, by the helper's key for them

  function el(id) { return document.getElementById(id); }
  function make(kind, className, parent, text) {
    var n = document.createElement(kind);
    n.className = className;
    if (text) n.innerText = text;
    if (parent) parent.appendChild(n);
    return n;
  }
  function picture(file, className, size, parent) {
    var n = make("img", className, parent);
    n.width = n.height = size;
    setPicture(n, file);
    return n;
  }
  function setPicture(n, file) {
    var address = pics[file] || "images/" + file + ".png";
    n.file = file; // so it can be changed when the colors do
    if (n.address !== address) n.src = n.address = address;
  }
  function setText(node, text) {
    if (node.shown === text) return;
    node.shown = text;
    node.innerText = text;
  }
  // Shows text with the searched words marked in it. Like setText, it only ever adds plain text.
  function setMarked(node, text, words) {
    if (!words) {
      if (node.marks) { node.marks = node.shown = null; }
      setText(node, text);
      return;
    }
    if (node.marks === words && node.shown === text) return;
    node.marks = words;
    node.shown = text;
    node.innerText = "";
    var low = text.toLowerCase(), list = words.toLowerCase().split(/\s+/), i, at, from = 0;
    if (low.length !== text.length) list = []; // a few letters change length, and the marks would be off
    while (from < text.length) {
      var first = -1, long = 0;
      for (i = 0; i < list.length; i++) {
        at = list[i] ? low.indexOf(list[i], from) : -1;
        if (at >= 0 && (first < 0 || at < first || (at === first && list[i].length > long))) { first = at; long = list[i].length; }
      }
      node.appendChild(document.createTextNode(text.substring(from, first < 0 ? text.length : first)));
      if (first < 0) break;
      make("span", "hit", node, text.substr(first, long));
      from = first + long;
    }
  }
  function bar(id, text) {
    setText(el(id), text);
    el(id).style.display = text ? "block" : "none";
  }

  // The usual safe way to read JSON without JSON.parse: check that it's only data before evaluating it.
  function parse(s) {
    s = String(s).replace(/[\u0085\u2028\u2029]/g, " ");
    var bare = s.replace(/\\(?:["\\\/bfnrt]|u[0-9a-fA-F]{4})/g, "@")
      .replace(/"[^"\\\n\r]*"|true|false|null|-?\d+(?:\.\d*)?(?:[eE][+\-]?\d+)?/g, "]")
      .replace(/(?:^|:|,)(?:\s*\[)+/g, "");
    if (!/^[\],:{}\s]*$/.test(bare)) throw new Error("The helper's answer can't be read");
    return eval("(" + s + ")");
  }

  // ---- The helper
  // The registration is needed only while the helper is created, so it's removed right after.
  function createHelper() {
    var shell = new ActiveXObject("WScript.Shell");
    var classes = "HKCU\\Software\\Classes\\";
    var name = classes + CLASS_NAME + "\\";
    var id = classes + "CLSID\\" + CLASS_ID + "\\";
    var server = id + "InprocServer32\\";
    var file = "file:///" + System.Gadget.path.replace(/\\/g, "/") + "/ClipboardPanel.dll";
    try {
      shell.RegWrite(name, CLASS_NAME);
      shell.RegWrite(name + "CLSID\\", CLASS_ID);
      shell.RegWrite(id, CLASS_NAME);
      shell.RegWrite(server, "mscoree.dll");
      shell.RegWrite(server + "ThreadingModel", "Apartment");
      shell.RegWrite(server + "Class", CLASS_NAME);
      shell.RegWrite(server + "Assembly", ASSEMBLY);
      shell.RegWrite(server + "RuntimeVersion", "v4.0.30319");
      shell.RegWrite(server + "CodeBase", file);
      return new ActiveXObject(CLASS_NAME);
    } finally {
      var keys = [server, id, name + "CLSID\\", name];
      for (var i = 0; i < keys.length; i++) {
        try { shell.RegDelete(keys[i]); } catch (e) { }
      }
    }
  }

  function start() {
    retry = null;
    var problem = "";
    try {
      if (!helper) helper = createHelper();
      var folder = new ActiveXObject("WScript.Shell").ExpandEnvironmentStrings("%LOCALAPPDATA%") + "\\ClipboardPanel";
      problem = parse(helper.Start(folder)).error || "";
      if (problem) problem += ".";
    } catch (e) {
      helper = null;
      problem = "Clipboard Panel couldn't load its helper, so nothing is being kept. Remove the gadget and add it again. (" + e.message + ")";
    }
    bar("problem", problem);
    if (problem) { retry = setTimeout(start, RETRY_MS); return; }
    seen = -1;
    arrivals = null;
    try { helper.Attach(document); shortcuts = helper.Shortcut(); } catch (e) { }
    looks = 0;
    wear();
    window.clipboardPanel = { helper: helper, parse: parse }; // for the settings window
    follow();
    look();
    timer = setInterval(look, LOOK_MS);
    watcher = setInterval(watch, WATCH_MS);
  }

  function stop() {
    if (timer) clearInterval(timer);
    if (watcher) clearInterval(watcher);
    if (retry) clearTimeout(retry);
    if (sizing) clearInterval(sizing);
    timer = watcher = retry = sizing = null;
    window.clipboardPanel = null;
    try { if (helper) helper.Stop(); } catch (e) { }
    helper = null;
  }

  // Asks the helper to do something, then shows the result. The helper supplies the notice if it fails.
  function ask(name, a, b, c) {
    try {
      if (name === "Press") helper.Press(a, b);
      if (name === "Keep") helper.Keep(a);
      if (name === "Delete") helper.Delete(a);
      if (name === "Menu") helper.Menu(a);
      if (name === "Pause") helper.Pause(a);
      if (name === "Drop") helper.Drop(a, b);
      if (name === "Search") helper.Search(a);
      if (name === "Filter") helper.Filter(a, b, c);
      if (name === "Choose") helper.Choose(a, b, c);
      if (name === "ClearChoices") helper.ClearChoices();
      if (name === "ApplyFilters") helper.ApplyFilters();
      if (name === "PickProgram") helper.PickProgram();
      if (name === "Fold") helper.Fold(a);
      if (name === "GroupMenu") helper.GroupMenu(a);
      if (name === "Type") helper.Type();
      if (name === "Leave") helper.Leave();
      if (name === "Paste") helper.Paste(a, b);
      if (name === "StartResize") helper.StartResize(a);
    } catch (e) { }
    look();
  }

  // ---- Drawing
  // Without a picture, the one that's there is stretched.
  function drawBackground(file) {
    var bg = el("bg");
    try {
      bg.style.width = width + "px";
      bg.style.height = height + "px";
      if (file) solid = file;
      if (file && !faded) bg.src = file;
    } catch (e) { }
    stale = true;
  }

  // ---- See-through
  // The sidebar can only draw smooth text on something solid. So while the panel is see-through, the helper makes one picture
  // of the page's content on a faded background, and that's what shows. The page is out of sight, but still gets the mouse.
  function fade() {
    var s = helper.Fade(filtering || cursor).split(" "), clear = +s[0], time = new Date().getTime();
    if (clear && time < wait) clear = 0;
    if (!clear) { unfade(); return; }
    if (s[1] !== "1") hover(null); // the page may not hear the mouse leave
    if (faded) helper.CatchMouse(true);
    if (clear === faded && !stale && !(again.length && time >= again[0])) return;
    if (stale) again = [time + 400, time + 2000];
    else while (again.length && time >= again[0]) again.shift();
    stale = false;
    var f = el("frame"), list = el("list"), r = null;
    // All in one go, so none of this is ever on screen.
    f.style.filter = "";
    try {
      f.style.backgroundColor = "#000000";
      if (helper.Shot(f, false)) {
        f.style.backgroundColor = "#ffffff";
        if (helper.Shot(f, true)) r = parse(helper.SeeThrough(faded > 0, list.clientWidth, list.offsetTop, list.offsetWidth - list.clientWidth, list.offsetHeight));
      }
    } catch (e) { }
    f.style.backgroundColor = "";
    if (!r || r.error) { wait = time + RETRY_MS; faded = faded || clear; unfade(); return; }
    if (r.picture) el("bg").src = r.picture;
    hide(true);
    faded = clear;
    helper.CatchMouse(true); // only now, with nothing left on the page to show
  }
  function hide(on) {
    for (var i = 0, all = ["frame", "right", "bottom", "corner"]; i < all.length; i++) el(all[i]).style.filter = on ? "alpha(opacity=0)" : "";
  }
  function unfade() {
    if (!faded) return;
    faded = 0;
    try { helper.CatchMouse(false); } catch (e) { }
    hide(false);
    el("bg").src = solid;
  }

  // ---- The look
  // Shows the look the helper gives, when it's a new one. In main.css every color is swapped for its new one, and every
  // picture for the same one in the new colors. Rules for the size of the font are added at the end.
  function wear() {
    var now = helper.Looks();
    if (now === looks) return;
    looks = now; // even if it fails, or it would be tried many times a second
    var a = parse(helper.Appearance());
    if (a.error) return;
    if (a.usual && sheet === null) { follow(); return; } // a wallpaper can change without changing any color
    if (sheet === null) sheet = document.styleSheets[0].cssText;
    face = a.font;
    px = scaled(13, a.fontSize);
    taller = lineOf(face, px) - lineOf("Segoe UI", 13);
    taller12 = lineOf(face, scaled(12, a.fontSize)) - lineOf("Segoe UI", 12);
    pics = a.usual ? {} : parse(helper.Pictures(30 + taller, 24 + taller12));
    if (pics.error) pics = {};
    var css = sheet;
    if (!a.usual) css = css.replace(/#[0-9a-f]{6}/gi, function (c) { return a.colors[c.toLowerCase()] || c; })
      .replace(/images\/([\w\-]+)\.png/g, function (all, file) { return pics[file] || all; }) + sizes(a);
    document.styleSheets[0].cssText = css;
    for (var i = 0; i < document.images.length; i++) if (document.images[i].file) setPicture(document.images[i], document.images[i].file);
    labelsDrawn = filtersDrawn = null;
    layout();
    follow();
    if (seen !== -1) redraw();
  }
  function scaled(n, points) { return Math.max(9, Math.round(n * points / 10)); }
  // How tall a line is, and how wide some words are.
  function measure(font, size, words, bold) {
    var n = make("div", "", document.body, words), s = n.style;
    s.position = "absolute";
    s.top = s.left = "0";
    s.visibility = "hidden";
    s.whiteSpace = "nowrap";
    s.fontFamily = '"' + font + '"';
    s.fontSize = size + "px";
    if (bold) s.fontWeight = "bold";
    var r = { w: n.offsetWidth, h: n.offsetHeight };
    document.body.removeChild(n);
    return r;
  }
  function lineOf(font, size) { return measure(font, size, "\u00C1gjpq").h; }
  // What changes in main.css for a taller font. The badges and the calendar have no room for one, so they keep to a size that fits.
  function sizes(a) {
    var half = Math.floor(taller / 2), font = 'font-family:"' + face + '"', small = scaled(12, a.fontSize), least = scaled(11, a.fontSize);
    var keep = Math.max(48, measure(face, small, "Keep").w + 20);
    return "\nbody{" + font + ";font-size:" + px + "px}"
      + "#bar{height:" + (46 + taller) + "px}"
      + "#search,#sleft,#sright{height:" + (30 + taller) + "px}"
      + "#q{height:" + (20 + taller) + "px;" + font + ";font-size:" + px + "px}"
      + "#hint{height:" + (18 + taller) + "px}"
      + "#clear,#funnel{top:" + (5 + half) + "px}"
      + "#pause{top:" + (8 + half) + "px}"
      + ".pill{height:" + (24 + taller12) + "px;font-size:" + small + "px}"
      + ".pill .cap,.pill .in{height:" + (24 + taller12) + "px}"
      + "#filters{top:" + (44 + taller) + "px}"
      + "#filters .box{height:" + (28 + taller) + "px}"
      + "#filters .arrow{top:" + (8 + half) + "px}"
      + "#filters .go{height:" + (26 + taller) + "px}"
      + "#filters .foot{height:" + (36 + taller) + "px}"
      + "#days div{line-height:20px}"
      + ".group{height:" + (30 + taller) + "px}"
      + ".group img{top:" + (7 + half) + "px}"
      + ".group .name{height:" + (18 + taller) + "px}"
      + ".s{font-size:" + least + "px}"
      + ".small{height:" + (22 + taller12) + "px;font-size:" + small + "px}"
      + ".keep{width:" + keep + "px}"
      + ".secret .body{padding-right:" + (keep + 12) + "px}"
      + '.t{font-family:"Segoe UI";font-size:13px;color:' + a.clip + "}";
  }

  // ---- Size
  function place(id, x, y, w, h) {
    var s = el(id).style;
    if (x !== null) s.left = x + "px";
    if (y !== null) s.top = y + "px";
    if (w !== null) s.width = w + "px";
    if (h !== null) s.height = h + "px";
  }
  function layout() {
    var inner = width - 2, box = width - 57, i, ids = ["bar", "labels", "tabs", "paused", "notice", "problem", "list"];
    document.body.style.width = width + "px";
    document.body.style.height = height + "px";
    place("frame", null, null, inner, height - 2);
    for (i = 0; i < ids.length; i++) place(ids[i], null, null, inner, null);
    place("search", null, null, box, null);
    place("sleft", null, null, box - 10, null);
    place("sright", box - 10, null, null, null);
    place("q", null, null, box - 56, null);
    place("hint", null, null, box - 63, null);
    place("clear", box - 46, null, null, null);
    place("funnel", box - 24, null, null, null);
    place("pause", width - 40, null, null, null);
    // The sidebar marks see-through pixels with magenta, and even a nearly invisible picture over one makes the magenta show.
    // So these stay off the rounded corners, and off the edges of a stretched background, which aren't quite solid.
    var corner = inset ? 3 * ROUND : ROUND;
    place("right", width - EDGE - inset, corner, EDGE, height - corner - 17 - inset);
    place("bottom", corner, height - FOOT - inset, width - corner - 17 - inset, FOOT);
    place("corner", width - 17 - inset, height - 17 - inset, null, null);
    place("filters", null, null, Math.min(260, width - 20), null);
    for (i = 0; i < TABS.length; i++) {
      var left = Math.round(i * inner / 4), wide = Math.ceil(inner / 4);
      TABS[i].node.style.left = left + "px";
      TABS[i].node.style.width = Math.min(wide, inner - left) + "px";
      TABS[i].badge.style.left = Math.min(Math.round(wide / 2) + 3, wide - 28) + "px";
    }
    for (var id in drawn) {
      if (drawn[id].heading) drawn[id].name.style.width = nameRoom() + "px";
      else if (drawn[id].fit) drawn[id].fit();
    }
    fitList();
    stale = true;
  }
  function fitList() { el("list").style.height = Math.max(0, height - 2 - FOOT - el("list").offsetTop) + "px"; }

  function settle() { try { if (!sizing && inset) { inset = 0; layout(); } } catch (e) { } }

  // Takes on the size the helper gives. While an edge is dragged, that's many times a second.
  function follow() {
    try {
      var r = parse(helper.PanelSize());
      if (r.error) return;
      if (r.done && sizing) { clearInterval(sizing); sizing = null; }
      var changed = r.width !== width || r.height !== height;
      width = r.width;
      height = r.height;
      if (changed) { resized = true; if (!r.done) inset = 2; layout(); }
      drawBackground(r.background);
      if (r.done && inset) setTimeout(settle, SETTLE_MS); // once the new background is there
      if (!r.done || !resized) return;
      resized = false;
      labelsDrawn = filtersDrawn = null; // their words may need to be cut to a new width
      if (seen !== -1) redraw();
    } catch (e) { }
  }
  function onEdge(e) {
    var edge = near(e.srcElement, "data-edge");
    if (!leftPress(e) || !edge) return;
    hover(null);
    ask("StartResize", edge);
    try { fade(); } catch (x) { } // solid before the size changes
    if (!sizing) sizing = setInterval(follow, SIZE_MS);
    follow();
  }

  function look() {
    try {
      if (helper.Room() !== room) { room = helper.Room(); if (!sizing) follow(); }
      var version = helper.Version();
      if (version === seen) return;
      var view = parse(helper.View(current, 0, wanted));
      if (view.error) return; // keep what's shown and try again next time
      var fresh = arrivals !== null && view.arrivals !== arrivals;
      arrivals = view.arrivals;
      if (fresh && cursor && el("q").value) fresh = false; // the search in progress stays as it is
      if (fresh && el("q").value) { clearSearch(); openTab(view.arrivedIn); return; }
      if (fresh && view.arrivedIn !== current) { openTab(view.arrivedIn); return; }
      seen = version;
      draw(view);
      if (fresh) el("list").scrollTop = 0;
    } catch (e) { }
  }
  function redraw() { seen = -1; look(); }

  function draw(view) {
    paused = view.paused;
    total = view.total;
    el("paused").style.display = paused ? "block" : "none";
    setPicture(el("pause"), paused ? "resume" : "pause");
    el("pause").title = paused ? "Start keeping copies again" : "Pause: stop keeping copies";
    bar("notice", view.notice);
    drawLabels(view.labels);
    for (var i = 0; i < TABS.length; i++) {
      var t = TABS[i], on = t.name === current;
      t.node.className = on ? "on" : "";
      setPicture(t.icon, "tab-" + t.name + (on ? "-on" : ""));
      counts[t.name] = view.tabs[t.name].count;
      t.badge.className = counts[t.name] ? "badge" : "badge none";
      setText(t.badge, view.searching ? String(counts[t.name]) : "");
      t.badge.style.display = view.searching ? "block" : "none";
    }
    fitList();
    drawRows(view.rows, whyEmpty(view));
    if (filtering) drawFilters();
    stale = true;
  }

  function whyEmpty(view) {
    if (!view.searching) return tabNamed(current).empty;
    if (view.reading) return "Still reading saved clips...";
    for (var name in counts) if (counts[name]) return "No matches here";
    return "No clips match";
  }

  // Changes only what's different, so a row is never replaced under the mouse.
  function drawRows(rows, empty) {
    var list = el("list"), ids = {}, copied = null, i, id;
    order = [];
    for (i = 0; i < rows.length; i++) {
      if (rows[i].heading) { rows[i].id = "group " + rows[i].heading; ids[rows[i].id] = true; continue; }
      order.push(rows[i].id);
      ids[rows[i].id] = true;
      if (rows[i].copied) copied = rows[i].id;
    }
    var hold = anchor(list, copied);
    for (id in drawn) {
      if (ids[id]) continue;
      list.removeChild(drawn[id].node);
      delete drawn[id];
      if (hovered === id) hover(null);
    }
    if (list.firstChild && list.firstChild.className === "empty") list.removeChild(list.firstChild);
    if (!ids[chosen]) chosen = null;
    if (!rows.length) make("div", "empty", list, empty);
    var next = list.firstChild;
    for (i = 0; i < rows.length; i++) {
      var r = rows[i], row = drawn[r.id] || (drawn[r.id] = r.heading ? newHeading(r.heading) : newRow(r.id));
      if (row.node === next) next = next.nextSibling;
      else list.insertBefore(row.node, next || null);
      if (r.heading) fillHeading(row, r);
      else fill(row, r);
    }
    if (hold) list.scrollTop = hold.node.offsetTop - hold.above;
  }

  // When scrolled down, the first fully visible row stays where it is as rows come and go above it.
  // A clip that was just copied moves to the top, so it can't be that row.
  function anchor(list, copied) {
    if (list.scrollTop === 0) return null;
    for (var n = list.firstChild; n; n = n.nextSibling) {
      var id = n.getAttribute("data-id");
      if (id && id !== copied && n.offsetTop >= list.scrollTop) return { node: n, above: n.offsetTop - list.scrollTop };
    }
    return null;
  }

  function newRow(id) {
    var row = { id: id, node: make("div", "row") };
    row.node.setAttribute("data-id", id);
    row.body = make("div", "body", row.node);
    return row;
  }

  // The heading of a group of pinned clips.
  function newHeading(group) {
    var row = { heading: group, node: make("div", "group") };
    row.node.setAttribute("data-group", group);
    row.arrow = picture("open", "", 16, row.node);
    row.name = make("div", "name", row.node, group);
    row.name.style.width = nameRoom() + "px";
    row.many = make("div", "many", row.node);
    return row;
  }
  function nameRoom() { return width - 50 - Math.max(30, px === 13 ? 0 : measure(face, px, "8888").w); } // less the arrow, and the number of clips
  function fillHeading(row, r) {
    setPicture(row.arrow, r.folded ? "closed" : "open");
    setText(row.many, String(r.clips));
  }

  function dress(row) {
    if (row.heading) return;
    var name = "row" + (row.secret ? " secret" : "") + (row.gone ? " gone" : "") + (row.ready ? " ready" : "") + (row.copied ? " copied" : cursor && lit() === row.id ? " chosen" : hovered === row.id ? " hover" : "");
    if (row.node.className === name) return;
    row.node.className = name;
    stale = true;
  }

  function fill(row, r) {
    row.secret = r.secret;
    row.gone = r.gone;
    row.copied = r.copied;
    row.ready = r.ready;
    dress(row);
    drawIcon(row, r);

    // The body is rebuilt only when it has different parts, not when its words change.
    var shape = (r.thumb ? "thumb" : "plain") + (r.secret ? " secret" : "");
    if (row.shape !== shape) {
      row.shape = shape;
      while (row.body.firstChild) row.body.removeChild(row.body.firstChild);
      if (row.keep) { row.node.removeChild(row.keep); row.keep = null; }
      if (r.thumb) thumbnail(row, r.id);
      row.title = make("div", "t", row.body);
      row.small = make("div", "s", row.body);
      if (r.secret) {
        row.keep = make("div", "small keep", row.node, "Keep");
        row.keep.setAttribute("data-act", "keep");
      }
    }
    setMarked(row.title, r.title, r.secret ? "" : searched);
    var face = (r.font ? '"' + r.font + '"' : "") + "|" + r.bold + "|" + r.italic, style = row.title.style;
    if (row.title.face !== face) {
      row.title.face = face;
      style.fontFamily = r.font ? '"' + r.font + '"' : "Segoe UI";
      style.fontWeight = r.bold ? "bold" : "normal";
      style.fontStyle = r.italic ? "italic" : "normal";
    }
    if (r.named) { setMarked(row.small, r.detail, searched); return; } // the start of its contents
    setMarked(row.small, r.secret ? "Clears in " + r.secondsLeft + (r.secondsLeft === 1 ? " second" : " seconds")
      : r.detail ? r.detail + ", " + r.when.replace("Yesterday", "yesterday") : r.when, "");
  }

  // The icon of the program that opens the clip, on a tile. Without one, a drawn icon that has its own tile.
  function drawIcon(row, r) {
    var address = "", drawn = "clip-" + (r.secret ? "lock" : ICONS[r.look] || "files");
    if (!r.secret) {
      if (icons[r.icon] === undefined) {
        try { icons[r.icon] = helper.Icon(r.icon); } catch (e) { icons[r.icon] = ""; }
      }
      address = icons[r.icon];
    }
    if (!row.tile) {
      row.tile = make("div", "open", row.node);
      row.tile.setAttribute("data-part", "icon");
    }
    if (row.tile.title !== r.tip) row.tile.title = r.tip;
    if (row.kind === (address || drawn)) return;
    row.kind = address || drawn;
    if (row.icon) row.tile.removeChild(row.icon);
    row.icon = document.createElement("img");
    row.icon.className = address ? "" : "drawn";
    row.tile.appendChild(row.icon);
    row.icon.width = row.icon.height = address ? 24 : 28;
    if (address) row.icon.src = address;
    else setPicture(row.icon, drawn);
  }

  // This page mode can't limit a picture's size by itself, so it's worked out here once the picture is ready.
  function thumbnail(row, id) {
    if (row.src === undefined) {
      try { row.src = helper.Thumb(id); } catch (e) { row.src = ""; }
    }
    if (!row.src) return;
    var img = document.createElement("img"), w = 0, h = 0;
    img.className = "thumb";
    function fit() {
      if (!w) return;
      var scale = Math.min(1, (row.body.offsetWidth || width - 60) / w, THUMB_HEIGHT / h);
      img.width = Math.max(1, Math.round(w * scale));
      img.height = Math.max(1, Math.round(h * scale));
    }
    row.fit = fit; // again after a change of width
    img.onload = function () {
      img.onload = null;
      w = img.width;
      h = img.height;
      fit();
    };
    img.src = row.src;
    row.body.appendChild(img);
  }

  function tabNamed(name) {
    for (var i = 0; i < TABS.length; i++) if (TABS[i].name === name) return TABS[i];
  }

  function buildTabs() {
    for (var i = 0; i < TABS.length; i++) {
      var t = TABS[i];
      t.node = make("div", "", el("tabs"));
      t.node.setAttribute("data-tab", t.name);
      t.node.title = t.title;
      t.icon = picture("tab-" + t.name, "", 20, t.node);
      t.badge = make("div", "badge", t.node);
      t.badge.style.display = "none";
    }
  }

  function openTab(name) {
    if (name !== current) {
      current = name;
      wanted = PAGE_ROWS;
      chosen = null;
      hover(null);
      for (var id in drawn) el("list").removeChild(drawn[id].node);
      drawn = {};
      el("list").scrollTop = 0;
    }
    redraw();
  }

  // ---- Searching and the keyboard
  // Looks at the search box, the shortcut, and whether typing goes to the panel.
  function watch() {
    try {
      wear();
      var q = el("q"), count = helper.Shortcut();
      if (count !== shortcuts) {
        shortcuts = count;
        if (cursor) leave();
        else { q.focus(); q.select(); }
      }
      var here = document.activeElement === q && helper.InFront();
      if (here !== cursor) { cursor = here; el("search").className = cursor ? "on" : ""; dressAll(); }
      if (q.value !== typed) { typed = q.value; typedAt = new Date().getTime(); showBox(); closeFilters(); }
      if (tidy(typed) !== searched && new Date().getTime() - typedAt >= TYPING_MS) search();
    } catch (e) { }
    try { fade(); } catch (e) { }
  }
  function tidy(s) { return s.replace(/^\s+|\s+$/g, ""); }
  function showBox() {
    el("hint").style.display = typed ? "none" : "block";
    el("clear").style.display = typed ? "block" : "none";
    stale = true;
  }

  // Searches for what's in the box now. If this tab has no matches, the first one that does is opened.
  function search() {
    typed = el("q").value;
    showBox();
    if (tidy(typed) === searched) return;
    searched = tidy(typed);
    chosen = null;
    wanted = PAGE_ROWS;
    el("list").scrollTop = 0;
    ask("Search", searched);
    if (searched) findTab();
  }
  function findTab() {
    if (counts[current]) return;
    for (var i = 0; i < TABS.length; i++) if (counts[TABS[i].name]) { openTab(TABS[i].name); return; }
  }
  function clearSearch() {
    el("q").value = "";
    search();
  }
  // Takes the cursor out of the box. blur alone does nothing when the panel's window isn't the active one.
  function letGo() {
    el("q").blur();
    if (document.activeElement === el("q")) document.body.setActive();
  }
  function leave() {
    letGo();
    ask("Leave");
  }

  // ---- Filters
  // A small button with rounded ends.
  function pill(parent, text, action, lit) {
    var p = make("div", lit ? "pill lit" : "pill", parent);
    make("div", "cap", p);
    p.words = make("div", "in", p, text);
    if (action) p.setAttribute("data-do", action);
    fit(p);
    return p;
  }
  // This page mode leaves out the gap when it decides whether a pill fits in a row, and then squeezes the pill to make room
  // for it. A set width stops that. The pill has to be on screen to be measured.
  function fit(p) { p.style.width = 10 + p.words.offsetWidth + 6 + "px"; }
  // Cuts the words of a pill that's wider than the panel. extra is room for what else goes in it.
  function shorten(p, most, extra) {
    var words = p.words.innerText;
    for (var n = words.length - 1; n > 3 && 16 + p.words.offsetWidth + extra > most; n--) { p.title = words; p.words.innerText = words.substring(0, n) + "\u2026"; fit(p); }
  }
  function link(parent, className, text, action) {
    var n = make("div", className, parent, text);
    if (action) n.setAttribute("data-do", action);
    return n;
  }
  function empty(node) { while (node.firstChild) node.removeChild(node.firstChild); }
  function holds(list, x) { for (var i = 0; i < list.length; i++) if (list[i] === x) return true; return false; }

  function drawLabels(labels) {
    var box = el("labels"), key = "", i;
    for (i = 0; i < labels.length; i++) key += labels[i].kind + "|" + labels[i].text + "\n";
    if (key === labelsDrawn) return;
    labelsDrawn = key;
    setPicture(el("funnel"), "funnel" + (labels.length ? "-on" : ""));
    box.style.display = labels.length ? "block" : "none";
    empty(box);
    for (i = 0; i < labels.length; i++) {
      var p = pill(box, labels[i].text, null, true);
      shorten(p, width - 13, 20);
      var x = picture("off", "off", 16, p.words);
      p.setAttribute("data-label", labels[i].kind);
      x.setAttribute("data-off", labels[i].kind);
      x.title = "Remove this filter";
      fit(p);
    }
  }

  function drawFilters() {
    var said = helper.FilterChoices(), key = said + (month ? month.y + "-" + month.m + picked.first + picked.last : "");
    if (key === filtersDrawn) return;
    var now = parse(said), box = el("filters");
    if (now.error) return;
    filtersDrawn = key;
    box.now = now;
    // In a short panel the box scrolls, so Apply and OK can always be reached. Then it's drawn again, to leave room for the bar.
    var most = height - box.offsetTop - FOOT - 4;
    tight = false;
    drawBox(box, now);
    if (box.offsetHeight > most) { tight = true; drawBox(box, now); }
    box.style.overflowY = tight ? "auto" : "visible";
    if (tight) box.style.height = most + "px";
  }
  function drawBox(box, now) {
    empty(box);
    box.style.height = "";
    if (month) drawDays(box, now);
    else drawChoices(box, now);
  }
  // The room inside the filter box, less a scroll bar when it needs one.
  function inside() { return Math.min(236, el("filters").offsetWidth - 24 - (tight ? 17 : 0)); }
  // The bottom of the filter box: a link on the left, and the button. They share the row, so a large font is made to fit.
  function foot(box, words, action) {
    var n = make("div", "foot", box), size = Math.min(px, Math.floor(inside() / 9)), wide = Math.max(70, measure(face, size, words, true).w + 20);
    n.style.width = inside() + "px";
    n.style.fontSize = size + "px";
    var go = link(n, "go", words, action);
    go.style.width = wide + "px";
    go.style.left = inside() - wide + "px";
    return n;
  }

  function drawChoices(box, now) {
    var i, named = holds(SPANS, now.date);
    function add(words, action, lit) { shorten(pill(box, words, action, lit), inside() + 6, 0); }
    make("div", "head", box, "Date");
    for (i = 0; i < SPANS.length; i++) add(SPANS[i], "date:" + SPANS[i], now.date === SPANS[i]);
    add(now.date && !named ? now.date : "Pick days...", "days", now.date && !named);
    if (now.offered.length) make("div", "head", box, "Type");
    for (i = 0; i < now.offered.length; i++) add(now.offered[i], "type:" + now.offered[i], holds(now.types, now.offered[i]));
    make("div", "head", box, "Copied from");
    var from = link(box, "box", now.from || "Any program", "program");
    from.style.width = inside() + "px";
    make("div", "arrow", from, "\u25BC").style.left = inside() - 21 + "px";
    var end = foot(box, "Apply", "apply");
    if (now.date || now.types.length || now.from) link(end, "link", "Clear all", "clear");
  }

  function two(n) { return n < 10 ? "0" + n : String(n); }
  function monthOf(day) { return { y: +day.substr(0, 4), m: +day.substr(5, 2) }; }
  function drawDays(box, now) {
    var this_ = monthOf(now.today), first = new Date(month.y, month.m - 1, 1).getDay(), length = new Date(month.y, month.m, 0).getDate(), i;
    link(box, "link back", "\u2039 All filters", "back");
    var days = make("div", "", box), cell = Math.floor(inside() / 7);
    days.id = "days";
    days.style.width = inside() + "px";
    days.style.fontSize = Math.min(px, Math.floor(cell * 0.52)) + "px";
    link(days, "turn", "\u2039", "prev").style.left = "0";
    var name = make("div", "month", days, MONTHS[month.m - 1] + " " + month.y);
    name.style.left = cell + "px";
    name.style.width = 5 * cell + "px";
    if (month.y < this_.y || month.m < this_.m) link(days, "turn", "\u203A", "next").style.left = 6 * cell + "px";
    for (i = 0; i < 7; i++) {
      var wd = make("div", "wd", days, WEEK[i]).style;
      wd.left = i * cell + "px";
      wd.fontSize = Math.min(11, Math.floor(cell * 0.45)) + "px";
    }
    for (i = 1; i <= length; i++) {
      var day = month.y + "-" + two(month.m) + "-" + two(i), later = day > now.today, place = first + i - 1;
      var look = later ? "later" : day === picked.first || day === picked.last ? "end" : picked.first && day > picked.first && day < picked.last ? "between" : "";
      var n = link(days, look + (day === now.today ? " today" : ""), String(i), later ? null : "day:" + day);
      n.style.left = (place % 7) * cell + "px";
      n.style.top = 54 + Math.floor(place / 7) * 28 + "px";
    }
    foot(box, "OK", "ok");
    for (var d = days.firstChild; d; d = d.nextSibling) if (d.className !== "month") d.style.width = cell + "px";
  }

  function turn(by) {
    var m = month.y * 12 + month.m - 1 + by;
    month = { y: Math.floor(m / 12), m: m % 12 + 1 };
  }

  function openFilters() {
    filtering = true;
    month = null;
    filtersDrawn = "";
    hover(null);
    helper.StartFilters();
    el("filters").style.display = "block";
    drawFilters();
  }
  // Without Apply, what was chosen is forgotten.
  function closeFilters() {
    filtering = false;
    el("filters").style.display = "none";
  }

  function applyFilters() {
    closeFilters();
    ask("ApplyFilters");
    findTab();
  }
  function takeDays() {
    month = null;
    if (picked.first) ask("Choose", "date", picked.first + " " + picked.last, true);
    drawFilters();
  }

  function onFilters(e) {
    var box = el("filters");
    if (e.srcElement === box && box.scrollHeight > box.clientHeight && e.offsetX >= box.clientWidth) return; // its scroll bar
    if (!leftPress(e)) return;
    var what = near(e.srcElement, "data-do"), now = el("filters").now;
    if (!what) return;
    var cut = what.indexOf(":"), kind = cut < 0 ? what : what.substring(0, cut), value = what.substring(cut + 1);
    if (kind === "apply") { applyFilters(); return; }
    if (kind === "ok") { takeDays(); return; }
    if (kind === "date") ask("Choose", "date", value, now.date !== value);
    if (kind === "type") ask("Choose", "type", value, !holds(now.types, value));
    // The first day picked stands alone. The next one picks everything between the two, and one after that starts over.
    if (kind === "day") {
      var from = picked.first && picked.first === picked.last ? picked.first : value;
      picked = from < value ? { first: from, last: value } : { first: value, last: from };
    }
    if (kind === "program") ask("PickProgram");
    if (kind === "clear") ask("ClearChoices");
    if (kind === "days") { month = monthOf(now.last || now.today); picked = { first: now.first, last: now.last }; }
    if (kind === "back") month = null;
    if (kind === "prev") turn(-1);
    if (kind === "next") turn(1);
    drawFilters();
  }

  // The clip Enter would paste: the one chosen with the arrows, or else the first.
  function lit() { return chosen || order[0]; }
  function dressAll() { for (var id in drawn) dress(drawn[id]); }

  function move(by) {
    var i, at = 0, list = el("list");
    for (i = 0; i < order.length; i++) if (order[i] === lit()) at = i;
    if (at + by >= order.length && wanted < total) { wanted += PAGE_ROWS; redraw(); }
    at = Math.max(0, Math.min(order.length - 1, at + by));
    chosen = order[at] || null;
    dressAll();
    if (!chosen) return;
    var node = drawn[chosen].node;
    if (node.offsetTop < list.scrollTop) list.scrollTop = node.offsetTop;
    if (node.offsetTop + node.offsetHeight > list.scrollTop + list.clientHeight) list.scrollTop = node.offsetTop + node.offsetHeight - list.clientHeight;
  }

  function onKey(e) {
    var key = e.keyCode;
    if (key !== 9 && key !== 13 && key !== 27 && key !== 38 && key !== 40) return;
    no(e);
    e.cancelBubble = true;
    if (filtering && key === 13) { // the box's own button, so nothing is pasted
      if (month) takeDays();
      else applyFilters();
      return;
    }
    var wasOpen = filtering;
    closeFilters();
    if (wasOpen && key === 27) return;
    if (key === 27) { clearSearch(); leave(); return; }
    search(); // in case the last letters haven't been searched for yet
    if (key === 38) move(-1);
    if (key === 40) move(1);
    if (key === 9) {
      for (var i = 0; TABS[i].name !== current; i++) { }
      openTab(TABS[(i + (e.shiftKey ? TABS.length - 1 : 1)) % TABS.length].name);
    }
    if (key === 13 && lit()) {
      var id = lit();
      letGo();
      ask("Paste", id, e.shiftKey ? true : false);
      clearSearch();
    }
  }

  // ---- Clicks
  function near(node, attribute) {
    for (; node && node.getAttribute; node = node.parentNode) if (node.getAttribute(attribute)) return node.getAttribute(attribute);
    return null;
  }
  function on(node, type, action) { node.attachEvent("on" + type, action); }
  function no(e) { e.returnValue = false; }
  // For what's dragged. The sidebar gets each press before the page does, and moves the gadget with the mouse unless what's
  // pressed, or something around it, has an onmousedown property (ondblclick for a second press). It doesn't notice
  // attachEvent, and nothing the page does with the press afterwards stops it.
  function onDrag(node, action) {
    node.onmousedown = function () { action(window.event); };
    node.ondblclick = function () { };
  }

  // In the sidebar the page is only sure to hear the press. It may never hear the release or the click, so nothing here
  // waits for them. Presses on anything clickable stop here, so nothing else in the page takes them too.
  function leftPress(e) {
    if (e.button !== 1) return false;
    e.cancelBubble = true;
    no(e);
    return true;
  }

  function onListPress(e) {
    var id = near(e.srcElement, "data-id"), group = near(e.srcElement, "data-group");
    if (group && leftPress(e)) ask("Fold", group);
    if (e.button === 4) no(e); // no scrolling by middle button
    if (!id) return;
    if (e.button === 4) ask("Delete", id);
    if (!leftPress(e)) return;
    if (near(e.srcElement, "data-act") === "keep") ask("Keep", id);
    else ask("Press", id, near(e.srcElement, "data-part") || "row"); // the helper decides if it's a click or a drag
  }

  // ---- Dropping things in
  function onDragOver(e) {
    no(e); // says the page takes drops
    try { e.dataTransfer.dropEffect = "copy"; } catch (x) { }
  }

  function onDrop(e) {
    var data = e.dataTransfer, files = [], words = "", item, i;
    no(e);
    e.cancelBubble = true;
    try {
      for (i = 0; (item = System.Shell.itemFromFileDrop(data, i)); i++) if (item.path) files.push(item.path);
    } catch (x) { }
    if (!files.length) {
      try { words = data.getData("Text") || ""; } catch (x) { }
      try { words = words || data.getData("URL") || ""; } catch (x) { }
    }
    ask("Drop", words, files.join("\n"));
  }

  function hover(id) {
    var before = hovered;
    if (sizing) id = null; // the mouse only passes over clips while an edge is dragged
    if (before === id) return;
    hovered = id;
    if (before && drawn[before]) dress(drawn[before]);
    if (id && drawn[id]) dress(drawn[id]);
    try { helper.Hover(id || ""); } catch (e) { } // for the preview
  }

  var wired = false;
  function wire() {
    if (wired) return;
    wired = true;
    buildTabs();
    setPicture(el("clear"), "clear");
    setPicture(el("funnel"), "funnel");
    setPicture(el("pause"), "pause");
    setPicture(el("corner"), "grip");
    layout();
    var list = el("list"), q = el("q");
    on(list, "mousedown", onListPress);
    function toBox(e) {
      if (e.button !== 1) return;
      e.cancelBubble = true; // but not no(e), so the box still places the cursor and selects
      q.focus();
      ask("Type");
    }
    on(q, "mousedown", toBox);
    on(el("hint"), "mousedown", function (e) { toBox(e); no(e); });
    on(el("clear"), "mousedown", function (e) { if (leftPress(e)) { clearSearch(); q.focus(); } });
    on(q, "keydown", onKey);
    on(document.body, "keydown", function (e) { if (e.keyCode === 27) closeFilters(); });
    on(el("funnel"), "mousedown", function (e) {
      if (!leftPress(e)) return;
      if (filtering) closeFilters();
      else openFilters();
    });
    on(el("filters"), "mousedown", onFilters);
    on(el("labels"), "mousedown", function (e) {
      if (!near(e.srcElement, "data-label") || !leftPress(e)) return;
      var kind = near(e.srcElement, "data-off");
      if (kind) ask("Filter", kind, "", false);
    });
    on(el("pause"), "mousedown", function (e) { if (leftPress(e)) ask("Pause", !paused); });
    on(el("tabs"), "mousedown", function (e) {
      var name = near(e.srcElement, "data-tab");
      if (leftPress(e) && name) openTab(name);
    });
    onDrag(el("right"), onEdge);
    onDrag(el("bottom"), onEdge);
    onDrag(el("corner"), onEdge);
    on(document.body, "dragenter", onDragOver);
    on(document.body, "dragover", onDragOver);
    on(document.body, "drop", onDrop);
    // Only on clips, so the sidebar's own menu still works everywhere else. The helper opens the menu and does
    // what's chosen, and a Windows menu isn't cut off at the panel's edge.
    on(list, "contextmenu", function (e) {
      var id = near(e.srcElement, "data-id"), group = near(e.srcElement, "data-group");
      if (!id && !group) return;
      no(e);
      if (group) ask("GroupMenu", group);
      else ask("Menu", id);
    });
    on(list, "mouseover", function (e) { hover(near(e.srcElement, "data-id")); });
    on(list, "mouseout", function (e) { hover(near(e.toElement, "data-id")); });
    on(list, "scroll", function () {
      stale = true;
      if (wanted >= total || list.scrollTop + list.clientHeight < list.scrollHeight - 200) return;
      wanted += PAGE_ROWS;
      redraw();
    });
    on(document, "dragstart", no);
    on(document, "selectstart", function (e) { if (e.srcElement !== q) no(e); });
  }

  window.onload = function () {
    try { System.Gadget.settingsUI = "settings.html"; } catch (e) { } // gives the gadget its wrench
    drawBackground("images/panel.png");
    wire();
    start();
  };
  window.onunload = stop;
})();
