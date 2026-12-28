// A stand-in sidebar and helper, then the checks. Loaded before main.js by PageTests.ps1.
// It runs in the same old page mode as the gadget, so it has the same limits: no JSON, no querySelector, no addEventListener.
var dropFiles = []; function setDropFiles(names) { dropFiles = names ? names.split("|") : []; }
var calls = [], registry = {}, out = [], done = false, boom = 0, created = 0;
var CLASS = "HKCU\\Software\\Classes\\CLSID\\{A4E0C6D1-53B7-4F0E-8A2B-91D7C35E6F28}\\InprocServer32\\";
var PNG = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==";
if (MODE !== "sidebar") window.System = { Gadget: { path: "C:\\Gadgets\\Clipboard Panel.gadget" }, Shell: { itemFromFileDrop: function (data, i) { return data && dropFiles[i] ? { path: dropFiles[i] } : null; } } }; // otherwise PageTests.ps1 hands it in

function each(a, f) { for (var i = 0; i < a.length; i++) f(a[i], i); }
function pick(a, f) { var r = []; each(a, function (x) { if (f(x)) r.push(x); }); return r; }
function text(o) {
  var parts = [], k;
  if (o === null || typeof o !== "object") return typeof o === "string" ? '"' + o.replace(/[\\"]/g, "\\$&").replace(/[^ -~]|[<>]/g, function (c) { return "\\u" + ("000" + c.charCodeAt(0).toString(16)).slice(-4); }) + '"' : String(o);
  if (o.push) { each(o, function (x) { parts.push(text(x)); }); return "[" + parts.join(",") + "]"; }
  for (k in o) parts.push(text(k) + ":" + text(o[k]));
  return "{" + parts.join(",") + "}";
}

var fake = {
  fade: 0, over: 0, busy: false, shots: [], pictured: 0, asked: "", same: false, cantDraw: false,
  version: 1, looks: 1, look: { usual: true, font: "Segoe UI", fontSize: 10, clip: "#ffffff", colors: {} }, pictures: {}, room: 1392, size: { width: 280, height: 1000, done: true, background: "images/panel.png" }, labels: [], choices: { date: "", first: "", last: "", types: [], offered: ["Plain text", "Formatted text", "Links", "Pictures", "Audio", "Video", "Documents", "Spreadsheets", "PDFs", "Scripts", "Folders", "Other files"], from: "", today: "2026-12-26" }, words: "", shortcut: 0, front: false, reading: false, paused: false, notice: "", arrivals: 7, arrivedIn: "files", broken: false,
  lists: { text: [], media: [], files: [], pinned: [] },
  add: function (tab, o) {
    var r = { id: "id" + (++created), look: "Text", title: "clip " + created, detail: "", when: "3:41 PM", pinned: tab === "pinned", secret: false, secondsLeft: 0, thumb: false, icon: ".txt", tip: "Open in Notepad++", gone: false, copied: false, ready: false, font: "", bold: false, italic: false };
    for (var k in o) r[k] = o[k];
    fake.lists[tab].unshift(r); fake.version++; return r;
  },
  arrive: function (tab, o) { fake.arrivals++; fake.arrivedIn = tab; return fake.add(tab, o); },
  remove: function (id) { for (var t in fake.lists) fake.lists[t] = pick(fake.lists[t], function (r) { return r.id !== id; }); fake.version++; }
};
function matching(t) { return pick(fake.lists[t], function (r) { return r.heading ? !fake.words : r.title.toLowerCase().indexOf(fake.words.toLowerCase()) >= 0; }); }
function key(code, shift) { var e = document.createEventObject(); e.keyCode = code; e.shiftKey = !!shift; return el("q").fireEvent("onkeydown", e); }
function cursorIn() { return document.activeElement === el("q"); }
function badges() { var r = []; each(tabs(), function (t) { var b = within(t, "badge")[0]; r.push(b && b.style.display !== "none" ? words(b) + (has(b, "none") ? "-" : "") : "."); }); return r.join(" "); }
function hits(row) { var r = []; each(within(row, "hit"), function (h) { r.push(h.innerText); }); return r.join(","); }
// Where things really are on the page, measured from the edge of the list.
function spot(n) { var a = n.getBoundingClientRect(), b = el("list").getBoundingClientRect(); return [a.left - b.left, a.top - b.top, a.right - a.left, a.bottom - a.top].join(","); }
function where() { var r = []; each(rows().slice(0, 3), function (n) { r.push(spot(n), spot(within(n, "open")[0]), spot(within(n, "t")[0]), spot(within(n, "s")[0])); }); return r.join(" "); }
function chosen() { var r = []; each(rows(), function (n) { if (has(n, "chosen")) r.push(title(n)); }); return r.join(","); }
function inside(id, right) { var n = el(id); return n.offsetWidth > 0 && n.offsetLeft >= 0 && n.offsetLeft + n.offsetWidth <= right; }
function hidden() { var r = []; each(["frame", "right", "bottom", "corner"], function (id) { r.push(/opacity=0\)/.test(el(id).style.filter) ? 1 : 0); }); return r.join(""); }
var helper = {
  Start: function (f) { calls.push("start " + f); return MODE === "open" ? '{"error":"Clipboard Panel is already open"}' : "{}"; },
  Stop: function () { calls.push("stop"); },
  Version: function () { return fake.version; },
  View: function (tab, first, count) {
    calls.push("view " + tab + " " + first + " " + count);
    if (fake.broken === "error") return '{"error":"Something went wrong"}';
    if (fake.broken) return 'boom++';
    var tabs = {}; for (var t in fake.lists) tabs[t] = { count: pick(matching(t), function (r) { return !r.heading; }).length };
    return text({ searching: fake.words !== "" || fake.labels.length > 0, labels: fake.labels, reading: fake.reading, arrivals: fake.arrivals, arrivedIn: fake.arrivedIn, paused: fake.paused, notice: fake.notice, tabs: tabs, total: matching(tab).length, rows: matching(tab).slice(first, first + count) });
  },
  Attach: function (d) { calls.push("attach " + (d === document)); },
  Search: function (w) { calls.push("search " + w); fake.words = w; fake.version++; return "{}"; },
  Filter: function (kind, value, on) { calls.push("filter " + kind + "|" + value + "|" + on); fake.version++; return "{}"; },
  StartFilters: function () { calls.push("opened filters"); return "{}"; },
  Choose: function (kind, value, on) { calls.push("choose " + kind + "|" + value + "|" + on); fake.version++; return "{}"; },
  ApplyFilters: function () { calls.push("apply"); fake.version++; return "{}"; },
  ClearChoices: function () { calls.push("clear"); fake.labels = []; fake.choices.types = []; fake.choices.date = fake.choices.first = fake.choices.last = fake.choices.from = ""; fake.version++; return "{}"; },
  FilterChoices: function () { return text(fake.choices); },
  PickProgram: function () { calls.push("program"); return "{}"; },
  Fold: function (g) { calls.push("fold " + g); return "{}"; },
  GroupMenu: function (g) { calls.push("groupmenu " + g); return "{}"; },
  Looks: function () { return fake.looks; },
  Appearance: function () { calls.push("appearance"); return text(fake.look); },
  Pictures: function (box, pill) { calls.push("pictures " + box + " " + pill); return text(fake.look.usual ? {} : fake.pictures); },
  Room: function () { return fake.room; },
  StartResize: function (edge) { calls.push("resize " + edge); return "{}"; },
  PanelSize: function () { calls.push("size"); return text(fake.size); },
  Fade: function (busy) { fake.busy = busy; return busy && fake.fade ? "0 " + fake.over : fake.fade + " " + fake.over; },
  CatchMouse: function (on) { fake.caught = on + " " + hidden(); },
  Shot: function (n, white) { fake.shots.push(n.id + " " + n.style.backgroundColor + " " + (n.style.filter || "plain")); return !fake.cantDraw; },
  SeeThrough: function (showing, left, top, width, height) { fake.asked = [showing, left, top, width, height].join(" "); if (fake.same && showing) return '{"picture":""}'; return '{"picture":"look/see-' + (++fake.pictured) + '.png"}'; },
  Shortcut: function () { return fake.shortcut; },
  InFront: function () { return fake.front; },
  Type: function () { calls.push("type"); fake.front = true; return "{}"; },
  Leave: function () { calls.push("leave"); fake.front = false; return "{}"; },
  Paste: function (id, plain) { calls.push("paste " + id + " " + plain); fake.front = false; return "{}"; },
  Thumb: function (id) { calls.push("thumb " + id); return PNG; },
  Icon: function (key) { calls.push("icon " + key); return key === ".none" ? "" : PNG; },
  Press: function (id, part) { calls.push("press " + id + " " + part); return "{}"; },
  Hover: function (id) { calls.push("hover " + id); return "{}"; },
  Drop: function (words, files) { calls.push("drop " + words + "|" + files); return "{}"; },
  Pin: function (id, on) { calls.push("pin " + id + " " + on); return "{}"; },
  Keep: function (id) { calls.push("keep " + id); return "{}"; },
  Delete: function (id) {
    calls.push("delete " + id);
    fake.remove(id);
    return "{}";
  },
  Menu: function (id) { calls.push("menu " + id); return "{}"; },
  Pause: function (on) { calls.push("pause " + on); fake.paused = on; fake.version++; return "{}"; }
};
window.ActiveXObject = function (name) {
  if (MODE === "real" && name !== "WScript.Shell") return window.external;
  if (name === "WScript.Shell") return {
    ExpandEnvironmentStrings: function (s) { return s.replace("%LOCALAPPDATA%", MODE === "real" ? REAL_FOLDER : "C:\\Local"); },
    RegWrite: function (k, v) { registry[k] = v; },
    RegDelete: function (k) {
      for (var o in registry) if (o !== k && o.indexOf(k) === 0 && o.charAt(o.length - 1) === "\\") throw new Error("has subkeys: " + k);
      for (var v in registry) if (v.indexOf(k) === 0) delete registry[v];
    }
  };
  if (MODE === "broken") throw new Error("Automation server can't create object");
  if (name !== "ClipboardPanel.Panel" || registry[CLASS] !== "mscoree.dll") throw new Error("not registered");
  calls.push("codebase " + registry[CLASS + "CodeBase"]); calls.push("assembly " + registry[CLASS + "Assembly"]);
  return helper;
};

function el(id) { return document.getElementById(id); }
function has(n, c) { return (" " + n.className + " ").indexOf(" " + c + " ") >= 0; }
function within(root, c) { return pick(root.getElementsByTagName("*"), function (n) { return has(n, c); }); }
function act(root, name) { return pick(root.getElementsByTagName("*"), function (n) { return n.getAttribute("data-act") === name; })[0]; }
function words(n) { return n.innerText.replace(/\s+/g, " ").replace(/^ | $/g, ""); }
function check(name, actual, expected) { out.push((actual === expected ? "PASS  " : "FAIL  ") + name + (actual === expected ? "" : "  (expected '" + expected + "', got '" + actual + "')")); }
// Buttons are numbered as old Internet Explorer does: 1 left, 2 right, 4 middle, and 0 in a click.
function mouse(node, type, button, x, y) {
  var e = document.createEventObject();
  e.button = button || 0; e.clientX = x || 0; e.clientY = y || 0;
  return node.fireEvent("on" + type, e);
}
function click(node) { mouse(node, "mousedown", 1); mouse(node, "mouseup", 1); mouse(node, "click"); }
function middle(node) { mouse(node, "mousedown", 4); mouse(node, "mouseup", 4); }
function shown(id) { return el(id).offsetHeight > 0 && el(id).style.display !== "none"; }
function count(what) { return pick(calls, function (c) { return c.indexOf(what) === 0; }).length; }
function last(what) { return pick(calls, function (c) { return c.indexOf(what) === 0; }).pop(); }
function rows() { return within(el("list"), "row"); }
function title(row) { return words(within(row, "t")[0]); }
function small(row) { return words(within(row, "s")[0]); }
function titles() { var r = []; each(rows(), function (n) { if (within(n, "t").length) r.push(title(n)); }); return r.join(","); }
function tab(name) { return pick(el("tabs").getElementsByTagName("*"), function (n) { return n.getAttribute("data-tab") === name; })[0]; }
function tabs() { return pick(el("tabs").getElementsByTagName("*"), function (n) { return n.getAttribute("data-tab") !== null; }); }
function onTab() { var r = []; each(tabs(), function (t) { if (has(t, "on")) r.push(t.title); }); return r.join(","); }
function testReport() { return done ? out.join("\r\n") : ""; }
function testProgress() { return out[out.length - 1] || "nothing"; }
window.onerror = function (m, f, line) { out.push("FAIL  script error: " + m + " at line " + line); done = true; return true; };

var steps = [];
function step(f) { steps.push(f); }
function run() { if (!steps.length) { done = true; return; } var f = steps.shift(); f(); setTimeout(run, 400); } // longer than one look for changes
setTimeout(run, 900);

if (MODE === "sidebar") step(function () {
  check("sidebar: the page can use what the sidebar hands it", last("codebase"), "codebase file:///C:/Gadgets/Clipboard Panel.gadget/ClipboardPanel.dll");
  check("sidebar: and starts", shown("problem") ? words(el("problem")) : "started", "started");
});
if (MODE === "broken") step(function () {
  var left = 0; for (var k in registry) left++;
  check("no helper: says so", /couldn't load its helper/.test(words(el("problem"))), true);
  check("no helper: the message has its own dark background", el("problem").currentStyle.backgroundColor.toLowerCase(), "#1d252d");
  check("no helper: nothing left in the registry", left, 0);
});
if (MODE === "open") step(function () {
  check("already open: says so", /already open/.test(words(el("problem"))), true);
  check("already open: shows no list", count("view"), 0);
});
if (MODE === "normal") {
  step(function () {
    var left = 0, names = [], icons = 0; for (var k in registry) left++;
    each(tabs(), function (t) { names.push(t.title); if (t.getElementsByTagName("img")[0].offsetWidth === 20) icons++; });
    check("page mode is the one proven in the sidebar", document.documentMode, 5);
    check("helper file", last("codebase"), "codebase file:///C:/Gadgets/Clipboard Panel.gadget/ClipboardPanel.dll");
    check("saves in", last("start"), "start C:\\Local\\ClipboardPanel");
    check("nothing left in the registry", left, 0);
    check("background is set for the sidebar", el("bg").getAttribute("src") + " " + el("bg").style.width + " " + el("bg").style.height, "images/panel.png 280px 1000px");
    check("tab names", names.join(","), "Text,Media,Files,Pinned");
    check("tab icons", icons, 4);
    check("starts on Text", has(tab("text"), "on"), true);
    check("empty Text explains itself", /copy/i.test(words(el("list"))), true);
    fake.add("text", { title: "one" }); fake.add("text", { title: "https://example.com", look: "Link" });
  });
  step(function () {
    var tile = within(rows()[1], "open")[0], icon = tile.getElementsByTagName("img")[0], t = within(rows()[1], "t")[0];
    check("rows", titles(), "https://example.com,one");
    check("icon on its tile", tile.offsetWidth + "x" + tile.offsetHeight + " " + icon.offsetWidth + "x" + icon.offsetHeight + " " + (icon.src === PNG), "28x28 24x24 true");
    check("its hover text", tile.title, "Open in Notepad++");
    check("each icon is asked for once", count("icon"), 1);
    check("empty message gone", /will appear/.test(words(el("list"))), false);
    mouse(t, "mousedown", 1); check("the press alone goes to the helper", count("press") + " " + last("press"), "1 press id1 row");
    mouse(t, "mouseup", 1); mouse(t, "click"); check("and the click after it does nothing", count("press"), 1);
    click(icon); check("a press on the icon", count("press") + " " + last("press"), "2 press id1 icon");
    mouse(rows()[1], "mousedown", 2); mouse(rows()[1], "mouseup", 2); check("right button doesn't copy or delete", count("press") + count("delete"), 2);
    mouse(rows()[1], "mousedown", 4); check("a middle press deletes", last("delete"), "delete id1");
    mouse(document.body, "mouseup", 4); check("once", count("delete") + " " + count("press"), "1 2");
    fake.add("text", { title: "<img src=x onerror=boom++>" }); fake.add("text", { title: "\u2022\u2022\u2022", secret: true, secondsLeft: 48 });
    fake.add("text", { title: "odd \u2028 \u0085 \" \\ ' </script> end" });
  });
  step(function () {
    check("odd characters survive", /^odd .*" \\ ' <\/script> end$/.test(title(rows()[0])), true);
    fake.remove(fake.lists.text[0].id);
  });
  step(function () {
    check("web code shows as text", title(rows()[1]), "<img src=x onerror=boom++>");
    check("and never runs", boom + rows()[1].getElementsByTagName("img").length, 1); // only its own icon
    check("password countdown", small(rows()[0]), "Clears in 48 seconds");
    window.firstRow = rows()[0]; fake.lists.text[0].secondsLeft = 1; fake.version++;
  });
  step(function () {
    check("countdown updates", small(rows()[0]), "Clears in 1 second");
    check("without rebuilding the row", rows()[0] === firstRow, true);
    var keep = within(rows()[0], "keep")[0], t = within(rows()[0], "t")[0];
    check("Keep is on the row", keep.offsetLeft > 180 && keep.offsetLeft + keep.offsetWidth <= 278 && keep.offsetTop > 0, true);
    // The sidebar takes a press that reaches the top of the page as the start of a drag, and the release never comes.
    mouse(keep, "mousedown", 1); check("Keep works from the press alone", last("keep"), "keep " + fake.lists.text[0].id);
    mouse(rows()[0], "mouseup", 1); mouse(rows()[0], "click"); check("Keep doesn't copy", count("press"), 2);
    click(keep); check("a full click keeps once", count("keep"), 2);
    window.reached = 0; document.attachEvent("onmousedown", function (e) { if (e.button === 1) reached++; });
    mouse(keep, "mousedown", 1); mouse(t, "mousedown", 1); mouse(tab("text"), "mousedown", 1); mouse(tab("text").getElementsByTagName("img")[0], "mousedown", 1); mouse(el("pause"), "mousedown", 1); mouse(el("pause"), "mousedown", 1);
    check("presses on clips, tabs and pause don't start a drag", reached, 0);
    mouse(el("bar"), "mousedown", 1); mouse(el("list"), "mousedown", 1);
    check("pause works from the press alone", count("pause") + " " + last("pause"), "2 pause false");
    check("the panel can still be dragged by its title and empty space", reached, 2);
    fake.lists.text[0].secret = false; fake.version++;
    check("the panel's menu replaces the sidebar's on a clip", mouse(within(rows()[1], "t")[0], "contextmenu", 0, 50, 200), false);
    check("the helper opens it for the right clip", last("menu"), "menu " + fake.lists.text[1].id);
    check("the sidebar keeps its own menu elsewhere", mouse(el("bar"), "contextmenu", 0, 5, 5), true);
    check("and the helper isn't asked", count("menu"), 1);
    mouse(rows()[1], "mouseover"); check("the row under the mouse is highlighted", has(rows()[1], "hover"), true);
    check("and the helper hears of it, for the preview", last("hover"), "hover " + fake.lists.text[1].id);
    mouse(rows()[1], "mouseover"); check("once", count("hover"), 1);
    mouse(rows()[1], "mouseout"); check("and only while it's there", has(rows()[1], "hover") + " " + last("hover"), "false hover ");
    mouse(rows()[1], "mouseover");
    window.kept = fake.add("pinned", { title: "kept" }).id;
    mouse(tab("pinned"), "mousedown", 1);
  });
  step(function () {
    check("tabs work from the press alone", titles(), "kept");
    check("another tab ends the preview", last("hover"), "hover ");
    check("Keep isn't on ordinary clips", within(el("list"), "keep").length, 0);
    middle(rows()[0]); check("middle-click on a pinned clip goes to the helper, which asks", last("delete"), "delete " + kept);
    check("and doesn't copy", count("press"), 3);
  });
  step(function () {
    check("empty Pinned explains itself", /Pin/.test(words(el("list"))), true);
    click(el("pause")); check("Pause", last("pause"), "pause true");
  });
  step(function () {
    check("Paused bar", shown("paused") && /Paused/.test(words(el("paused"))), true);
    check("list still ends at the bottom", el("list").offsetTop + el("list").offsetHeight, 984);
    click(el("pause")); check("Pause again resumes", last("pause"), "pause false");
    fake.notice = "Too large to keep"; fake.version++;
  });
  step(function () {
    check("no Paused bar", shown("paused"), false);
    check("notice", shown("notice") && words(el("notice")), "Too large to keep");
    fake.notice = ""; fake.lists.text = []; for (var i = 0; i < 500; i++) fake.add("text", { title: "t" + i });
    click(tab("text"));
  });
  step(function () {
    var list = el("list");
    check("notice gone", shown("notice"), false);
    check("60 rows at first", rows().length, 60);
    check("newest on top", title(rows()[0]), "t499");
    check("list fits the panel", list.offsetTop + list.offsetHeight === 984 && list.offsetHeight > 800, true);
    check("nothing sticks out sideways", list.scrollWidth <= list.clientWidth, true);
    list.scrollTop = 1000;
  });
  step(function () {
    var list = el("list");
    window.anchor = pick(rows(), function (r) { return r.offsetTop >= list.scrollTop; })[0]; window.anchorAbove = anchor.offsetTop - list.scrollTop;
    fake.add("text", { title: "newer" });
  });
  step(function () {
    check("a clip that isn't new doesn't move what's being read", Math.abs(anchor.offsetTop - el("list").scrollTop - anchorAbove) < 2 && title(rows()[0]) === "newer", true);
    el("list").scrollTop = el("list").scrollHeight;
  });
  step(function () {
    check("more rows on scrolling", rows().length, 120);
    fake.arrive("text", { title: "newest" });
  });
  step(function () {
    check("a new clip scrolls the list to the top", title(rows()[0]) + el("list").scrollTop, "newest0");
    fake.arrive("files", { title: "report.pdf", look: "File" });
  });
  step(function () {
    check("a new clip in another tab switches to it", onTab() + " " + titles(), "Files report.pdf");
    click(tab("text")); fake.version++;
  });
  step(function () {
    check("and only once", onTab(), "Text");
    check("nothing about clicks is noted on the page", el("frame").getAttribute("data-clicks"), null);
    fake.lists.text = [];
    fake.add("text", { title: "plain" }); fake.add("text", { title: "styled", font: "Times New Roman", bold: true, italic: true, copied: true });
    fake.add("text", { title: "no icon", icon: ".none" }); fake.add("text", { title: "lost", gone: true, tip: "" });
  });
  step(function () {
    var r = rows(), a = within(r[2], "t")[0], b = within(r[3], "t")[0], heights = {}, n = 0;
    check("a clip in its own font", a.style.fontFamily.replace(/["']/g, "") + " " + a.currentStyle.fontWeight + " " + a.currentStyle.fontStyle, "Times New Roman 700 italic");
    check("its details stay in the panel's font", within(r[2], "s")[0].currentStyle.fontFamily.replace(/["']/g, "") + " " + within(r[2], "s")[0].currentStyle.fontStyle, "Segoe UI normal");
    check("plain text in the panel's font", b.currentStyle.fontFamily.replace(/["']/g, "") + " " + b.currentStyle.fontWeight, "Segoe UI 400");
    each(r, function (x) { if (!heights[x.offsetHeight]) n++; heights[x.offsetHeight] = 1; }); check("every row is the same height", n, 1);
    check("a copied clip flashes", has(r[2], "copied") + " " + has(r[3], "copied"), "true false");
    check("without an icon, a drawn one is used", within(r[1], "open")[0].getElementsByTagName("img")[0].src.replace(/.*images/, "images"), "images/clip-text.png");
    check("a missing file is dimmed", has(r[0], "gone") + " " + (within(r[0], "t")[0].currentStyle.color !== b.currentStyle.color), "true true");
    fake.lists.text[1].copied = fake.lists.text[2].copied = fake.lists.text[0].gone = false; fake.lists.text[2].font = ""; fake.lists.text[2].bold = false; fake.version++;
  });
  step(function () {
    fake.lists.text[2].ready = true; fake.lists.text[3].secret = true; window.places = where(); fake.version++;
  });
  step(function () {
    var r = rows(), c = r[2].currentStyle;
    check("the clip that's ready to paste has an amber border all round", [c.borderTopWidth, c.borderRightWidth, c.borderBottomWidth, c.borderLeftWidth, c.borderTopColor, c.borderLeftColor].join(" "), "2px 2px 2px 2px #f2b63c #f2b63c");
    check("only that one", r[1].currentStyle.borderTopWidth === "2px", false);
    check("and nothing in the list moves", where(), places);
    fake.lists.text[2].ready = false; fake.lists.text[3].ready = true; fake.version++;
  });
  step(function () {
    var k = within(rows()[3], "keep")[0]; window.keepAt = spot(k); fake.lists.text[3].ready = false; fake.version++;
  });
  step(function () {
    check("Keep doesn't move either", keepAt, spot(within(rows()[3], "keep")[0])); fake.lists.text[3].secret = false; fake.version++;
  });
  step(function () {
    var r = rows(); check("and all of it can change back", has(r[0], "gone") + " " + has(r[2], "copied") + " " + within(r[2], "t")[0].currentStyle.fontFamily.replace(/["']/g, "") + " " + within(r[2], "t")[0].currentStyle.fontWeight, "false false Segoe UI 400");
    PNG = BIG;
    fake.add("media", { look: "Image", icon: ".png", title: "Picture", detail: "1000 x 500", thumb: true }); fake.add("media", { look: "Video", title: "a.mp4", detail: "Video", when: "Yesterday" });
    click(tab("media"));
  });
  step(function () {
    var pics = within(rows()[1], "thumb"), t = pics[0];
    check("thumbnail of " + Math.round(BIG.length / 1024) + " KB shows, in proportion", t && t.complete && t.offsetWidth + "x" + t.offsetHeight, "192x96");
    check("no picture where there's no thumbnail", within(rows()[0], "thumb").length, 0);
    check("details", small(rows()[0]) + " | " + small(rows()[1]), "Video, yesterday | 1000 x 500, 3:41 PM");
    fake.version++;
  });
  step(function () {
    check("thumbnail loaded once", count("thumb"), 1);
    fake.broken = "error"; fake.version++;
  });
  step(function () {
    check("a failed look keeps the list", rows().length, 2);
    fake.broken = "code"; fake.version++;
  });
  step(function () {
    check("anything but plain data from the helper is refused", boom + " " + rows().length, "0 2");
    fake.broken = false; fake.version++;
    window.onunload(); window.onunload(); check("stops once", count("stop"), 1);
  });
}
// Searching and the keyboard
if (MODE === "keys") {
  step(function () {
    fake.lists = { text: [], media: [], files: [], pinned: [] }; fake.shortcut = 0; fake.front = false;
    fake.add("text", { title: "old printer" }); fake.add("text", { title: "lunch" }); fake.add("text", { title: "The PRINTer prints <b>print</b>" });
    fake.add("files", { title: "print.pdf", look: "File" }); click(tab("text"));
    check("the helper is told which window is the gadget's", last("attach"), "attach true");
    check("the search box says what it's for", shown("hint") + " " + words(el("hint")), "true Search clips...");
    check("the search box fits beside Pause", inside("q", el("search").offsetWidth) && el("search").offsetLeft + el("search").offsetWidth < el("pause").offsetLeft, true);
    check("no numbers on the tabs, and no x", badges() + " " + shown("clear"), ". . . . false");
    window.reached = 0; document.attachEvent("onmousedown", function () { reached++; }); mouse(el("q"), "mousedown", 1); check("a press on the box puts the cursor there", cursorIn() + " " + count("type") + " " + reached, "true 1 0");
    el("q").blur(); mouse(el("hint"), "mousedown", 1); check("on its gray words too", cursorIn() + " " + reached, "true 0");
    mouse(el("search"), "mousedown", 1); check("the magnifying glass still drags the panel", reached, 1);
    window.searches = count("search"); el("q").value = "pri"; setTimeout(function () { el("q").value = "print"; }, 60);
  });
  step(function () {
    check("typing searches once, for the last words", count("search") - searches + " " + last("search"), "1 search print");
    check("only matches show", titles(), "The PRINTer prints <b>print</b>,old printer");
    check("matching words are marked", hits(rows()[0]) + "|" + hits(rows()[1]) + "|" + boom, "PRINT,print,print|print|0");
    check("each tab shows its matches", badges(), "2 0- 1 0-");
    check("the gray words go and the x comes", shown("hint") + " " + shown("clear"), "false true");
    check("the box is lit while it has the cursor", has(el("search"), "on"), true);
    check("the clip Enter would paste is lit", chosen(), "The PRINTer prints <b>print</b>");
    key(40); check("Down", chosen(), "old printer"); check("Down is the panel's, not the box's", key(40), false); check("Down stops at the end", chosen(), "old printer");
    key(38); key(38); check("Up stops at the top", chosen(), "The PRINTer prints <b>print</b>");
    check("letters are the box's", key(65), true);
    key(9); check("Tab goes to the next tab", onTab(), "Media"); check("which says it has none", words(el("list")), "No matches here");
    key(9); check("and the next", onTab() + " " + titles(), "Files print.pdf"); key(9, true); key(9, true); check("Shift+Tab goes back", onTab(), "Text"); key(9, true); check("and around", onTab(), "Pinned"); key(9);
    key(40); window.want = fake.lists.text[2].id; key(13); check("Enter pastes the chosen clip", last("paste"), "paste " + want + " false");
    check("and clears the search", el("q").value + last("search") + cursorIn(), "search false");
    fake.arrive("files", { title: "new.pdf", look: "File" });
  });
  step(function () {
    check("a new clip shows itself as before", onTab() + " " + badges(), "Files . . . .");
    fake.front = true; fake.shortcut++;
  });
  step(function () {
    check("the shortcut puts the cursor in the box", cursorIn(), true);
    el("q").value = "lunch";
  });
  step(function () {
    check("with nothing in this tab, the first one that has some opens", onTab() + " " + titles(), "Text lunch");
    fake.arrive("files", { title: "other.pdf", look: "File" });
  });
  step(function () {
    check("a new clip waits while the cursor is in the box", onTab() + " " + el("q").value + " " + titles(), "Text lunch lunch");
    el("q").value = "nothing like it"; key(13); check("Enter searches first when typing was quick", last("search") + " " + count("paste"), "search nothing like it 1");
    check("nothing anywhere", words(el("list")) + " " + badges(), "No clips match 0- 0- 0- 0-");
    fake.reading = true; fake.version++;
  });
  step(function () {
    check("still reading", words(el("list")), "Still reading saved clips...");
    fake.reading = false; fake.version++;
    fake.shortcut++;
  });
  step(function () {
    check("the shortcut again goes back", cursorIn() + " " + count("leave"), "false 1");
    check("leaving what was typed", el("q").value, "nothing like it");
    fake.arrive("files", { title: "third.pdf", look: "File" });
  });
  step(function () {
    check("a new clip clears a search nobody is typing in", onTab() + " " + el("q").value + "|" + title(rows()[0]), "Files |third.pdf");
    fake.front = true; mouse(el("q"), "mousedown", 1); el("q").value = "pdf";
  });
  step(function () {
    mouse(el("clear"), "mousedown", 1); check("the x clears it and keeps the cursor", el("q").value + last("search") + cursorIn(), "search true");
    el("q").value = "pdf"; check("Esc", key(27), false); check("clears and goes back", el("q").value + last("search") + cursorIn() + count("leave"), "search false2");
    key(13, true); check("Shift+Enter with nothing typed pastes the top clip plain", last("paste"), "paste " + fake.lists.files[0].id + " true");
    mouse(el("q"), "mousedown", 1); fake.front = true;
  });
  step(function () {
    el("q").value = "thi"; fake.arrive("text", { title: "just then" }); click(el("pause")); click(el("pause"));
    check("a new clip doesn't wipe letters just typed", el("q").value + " " + onTab(), "thi Files"); key(27);
    check("only one x can be seen", el("q").offsetLeft + el("q").offsetWidth <= 219 && el("clear").style.zIndex, 1);
    fake.lists.text = []; for (var i = 0; i < 100; i++) fake.add("text", { title: "t" + i });
    click(tab("text")); fake.front = true; mouse(el("q"), "mousedown", 1);
  });
  step(function () {
    for (var i = 0; i < 70; i++) key(40);
    var r = pick(rows(), function (n) { return has(n, "chosen"); })[0], list = el("list");
    check("Down goes past the first 60", title(r), "t29");
    check("and keeps the chosen clip in view", r.offsetTop >= list.scrollTop && r.offsetTop + r.offsetHeight <= list.scrollTop + list.clientHeight, true);
    window.onunload();
  });
}

// Filters and groups
function choice(what) { return pick(el("filters").getElementsByTagName("*"), function (n) { return n.getAttribute("data-do") === what; })[0]; }
function litChoices() { var r = []; each(within(el("filters"), "pill"), function (n) { if (has(n, "lit")) r.push(words(n)); }); return r.join(","); }
function pressOn(node) { mouse(node, "mousedown", 1); } // the sidebar may never pass on more than this
function choose(o) { for (var k in o) fake.choices[k] = o[k]; fake.version++; }
function label(kind) { return pick(el("labels").getElementsByTagName("*"), function (n) { return n.getAttribute("data-label") === kind; })[0]; }
function ends() { return el("list").offsetTop + el("list").offsetHeight; }
if (MODE === "sort") {
  step(function () {
    fake.add("text", { title: "words" }); fake.add("media", { title: "http pic", look: "Image" });
    window.reached = 0; document.attachEvent("onmousedown", function (e) { if (e.button === 1) reached++; });
    check("no filter choices at first", shown("filters"), false);
    check("the funnel fits in the box, right of the x", el("funnel").offsetLeft >= el("clear").offsetLeft + 20 && el("funnel").offsetLeft + 20 < 223, true);
    pressOn(el("funnel")); check("the funnel opens them", shown("filters") + " " + count("opened filters"), "true 1");
    check("an Apply button, inside the box", words(choice("apply")) + " " + (choice("apply").offsetLeft + choice("apply").offsetWidth <= 242) + " " + (choice("apply").offsetWidth >= 60), "Apply true true");
    check("every choice", (function () { var r = []; each(within(el("filters"), "pill"), function (n) { r.push(words(n)); }); return r.join(","); })(), "Today,Yesterday,Last 7 days,Last 30 days,Pick days...,Plain text,Formatted text,Links,Pictures,Audio,Video,Documents,Spreadsheets,PDFs,Scripts,Folders,Other files");
    window.everyType = fake.choices.offered; window.heads = function () { var r = []; each(within(el("filters"), "head"), function (n) { r.push(words(n)); }); return r.join(","); };
    check("none is lit", litChoices(), ""); check("any program", /Any program/.test(words(choice("program"))), true);
    var wide = pick(within(el("filters"), "pill"), function (n) { return n.offsetLeft + n.offsetWidth > el("filters").offsetWidth; }).length;
    window.split = function (box) { return pick(within(box, "pill"), function (n) { var c = within(n, "cap")[0], w = within(n, "in")[0]; return c.offsetWidth !== 10 || c.offsetHeight !== 24 || c.offsetTop !== w.offsetTop || c.offsetLeft + 10 !== w.offsetLeft; }).length; };
    check("every pill has its left end beside its words", split(el("filters")), 0);
    check("nothing sticks out", wide + " " + (el("filters").offsetLeft >= 0 && el("filters").offsetLeft + el("filters").offsetWidth <= 278), "0 true");
    pressOn(choice("type:Links")); check("a type", last("choose"), "choose type|Links|true");
    pressOn(choice("date:Last 7 days")); check("a date", last("choose"), "choose date|Last 7 days|true"); check("nothing is filtered before Apply", count("filter") + " " + count("apply"), "0 0");
    pressOn(choice("program")); check("programs come from a Windows menu", count("program"), 1);
    fake.labels = [{ kind: "date", text: "Last 7 days" }, { kind: "type", text: "Links, PDFs" }]; choose({ date: "Last 7 days", types: ["Links", "PDFs"], from: "Chrome" });
  });
  step(function () {
    check("what's on is lit", litChoices(), "Last 7 days,Links,PDFs"); check("the program shows", /Chrome/.test(words(choice("program"))), true);
    check("the funnel is lit", /funnel-on/.test(el("funnel").src), true);
    pressOn(choice("type:Links")); check("a second press turns a type off", last("choose"), "choose type|Links|false");
    pressOn(choice("date:Last 7 days")); check("and a date", last("choose"), "choose date|Last 7 days|false");
    check("labels", words(label("date")) + "|" + words(label("type")), "Last 7 days|Links, PDFs"); check("the list still ends at the bottom", ends(), 984);
    window.oneLine = el("labels").offsetHeight; check("a label is only as wide as its words", label("date").offsetWidth < 130 && label("date").offsetTop === label("type").offsetTop, true);
    pressOn(el("filters")); check("no press on it drags the panel", reached, 0);
    pressOn(el("funnel")); check("the funnel closes them, without applying", shown("filters") + " " + count("apply"), "false 0");
    pressOn(el("funnel")); pressOn(choice("apply")); check("Apply applies them and closes the box", count("apply") + " " + shown("filters"), "1 false");
    fake.labels = [{ kind: "date", text: "Dec 14, 2025 to Dec 18, 2025" }, { kind: "type", text: "Formatted text, Spreadsheets, Documents" }, { kind: "from", text: "<b>Odd</b> program" }]; fake.version++;
  });
  step(function () {
    check("labels wrap onto more lines", el("labels").offsetHeight > oneLine, true);
    check("with their left ends beside their words", split(el("labels")), 0);
    check("inside the panel", pick([label("date"), label("type"), label("from")], function (n) { return n.offsetLeft + n.offsetWidth > 278; }).length, 0);
    check("the tabs move down and the list still ends at the bottom", (el("tabs").offsetTop >= el("labels").offsetTop + el("labels").offsetHeight) + " " + ends(), "true 984");
    check("web code in a label is only words", words(label("from")) + el("labels").getElementsByTagName("b").length, "<b>Odd</b> program0");
    pressOn(label("type")); check("a press on a label's words does nothing", count("filter"), 0);
    pressOn(within(label("type"), "off")[0]); check("its x takes that filter off", last("filter"), "filter type||false");
    pressOn(el("funnel")); pressOn(choice("clear")); check("Clear all, and the box stays open for Apply", count("clear") + " " + count("apply") + " " + shown("filters"), "1 1 true");
  });
  step(function () {
    check("then no labels, and the funnel is plain", shown("labels") + " " + /funnel-on/.test(el("funnel").src), "false false");
    check("and nothing to clear", choice("clear") === undefined, true);
    fake.front = true; pressOn(el("q")); check("Esc closes the choices", key(27) + " " + shown("filters") + " " + count("leave"), "false false 0"); key(27); check("and only then goes back", count("leave"), 1);
    pressOn(el("funnel")); var e = document.createEventObject(); e.keyCode = 27; document.body.fireEvent("onkeydown", e); check("Esc without the cursor in the box too", shown("filters"), false);
    pressOn(el("funnel")); pressOn(choice("days")); check("the calendar", words(within(el("filters"), "month")[0]), "December 2026");
    check("the week starts on Sunday", words(within(el("filters"), "wd")[0]), "Su");
    var first = choice("day:2026-12-01"); check("the 1st is under Tuesday", first.offsetLeft === within(el("filters"), "wd")[2].offsetLeft, true);
    check("today is marked", has(choice("day:2026-12-26"), "today"), true); check("days to come can't be picked", choice("day:2026-12-27") === undefined, true);
    check("nor months", choice("next") === undefined, true);
    window.chosenBefore = count("choose"); check("an OK button, inside the box", words(choice("ok")) + " " + (choice("ok").offsetLeft + choice("ok").offsetWidth <= 242), "OK true");
    check("below the last week", choice("ok").parentNode.offsetTop >= el("days").offsetTop + 54 + 5 * 28, true);
    pressOn(choice("day:2026-12-14"));
  });
  step(function () {
    check("the calendar stays open, with the day lit", has(choice("day:2026-12-14"), "end"), true);
    pressOn(choice("day:2026-12-10"));
  });
  step(function () {
    check("the days between are marked", has(choice("day:2026-12-12"), "between") + " " + has(choice("day:2026-12-10"), "end") + " " + has(choice("day:2026-12-15"), "between"), "true true false");
    check("days wait for OK", count("choose"), chosenBefore);
    pressOn(choice("day:2026-12-20")); check("a third day starts over", has(choice("day:2026-12-20"), "end") + " " + has(choice("day:2026-12-10"), "end"), "true false"); pressOn(choice("day:2026-12-18"));
    pressOn(choice("prev")); check("back a month", words(within(el("filters"), "month")[0]) + " " + (choice("day:2026-11-30") !== undefined) + " " + (choice("day:2026-11-31") === undefined), "November 2026 true true");
    pressOn(choice("next")); check("and forward", words(within(el("filters"), "month")[0]), "December 2026");
    for (var i = 0; i < 12; i++) pressOn(choice("prev")); check("across years", words(within(el("filters"), "month")[0]), "December 2025");
    pressOn(choice("back")); check("All filters goes back without the days", litChoices() + " " + count("choose"), " " + chosenBefore);
    pressOn(choice("days")); check("and they are forgotten", within(el("days"), "end").length, 0);
    pressOn(choice("ok")); check("OK with no day picked only goes back", count("choose") + " " + (choice("apply") !== undefined), chosenBefore + " true");
    pressOn(choice("days")); pressOn(choice("day:2026-12-20")); pressOn(choice("day:2026-12-18")); pressOn(choice("ok"));
    check("OK takes the days back to the filters", last("choose") + " " + (choice("apply") !== undefined) + " " + count("apply"), "choose date|2026-12-18 2026-12-20|true true 1");
    choose({ date: "Dec 18 to Dec 20", first: "2026-12-18", last: "2026-12-20" });
  });
  step(function () {
    check("where they are lit", litChoices(), "Dec 18 to Dec 20"); choose({ offered: ["Links", "Scripts"] });
  });
  step(function () {
    check("only the types the helper offers", (choice("type:Links") !== undefined) + " " + (choice("type:Scripts") !== undefined) + " " + (choice("type:PDFs") === undefined) + " " + heads(), "true true true Date,Type,Copied from");
    pressOn(choice("type:Scripts")); check("which work the same", last("choose"), "choose type|Scripts|true"); choose({ offered: [] });
  });
  step(function () {
    check("with none, no Type heading", heads(), "Date,Copied from");
    // Which buttons end up at the end of a row depends on the types there are, so try a usual set and every mix of up to three.
    var widths = {}; each(everyType, function (t) { broken([t]); }); // alone on its row, nothing squeezes it
    function broken(types) {
      fake.choices.offered = types; pressOn(choice("days")); pressOn(choice("back"));
      return split(el("filters")) + pick(within(el("filters"), "pill"), function (n) { // the gap after a pill may stick out, but not what's drawn
        var name = words(n), wide = within(n, "in")[0].offsetWidth; if (!widths[name]) widths[name] = wide;
        return n.offsetLeft + n.offsetWidth - 6 > 253 || wide !== widths[name];
      }).length;
    }
    check("no button is split with a usual set of types", broken(["Plain text", "Formatted text", "Pictures", "Scripts", "Other files"]), 0);
    var bad = 0, mixes = 0, n = everyType.length;
    for (var a = 0; a < n; a++) for (var b = a; b < n; b++) for (var c = b; c < n; c++) {
      if (a === b && b !== c) continue;
      mixes++; if (broken(a === c ? [everyType[a]] : b === c ? [everyType[a], everyType[b]] : [everyType[a], everyType[b], everyType[c]])) bad++;
    }
    check("nor with any of " + mixes + " mixes", bad, 0);
    choose({ offered: everyType });
  });
  step(function () {
    pressOn(choice("days")); check("and shown when the calendar opens again", within(el("days"), "end").length + " " + within(el("days"), "between").length, "2 1");
    fake.front = true; pressOn(el("q")); key(13); check("Enter is OK", (choice("apply") !== undefined) + " " + count("apply") + " " + count("paste"), "true 1 0");
    key(13); check("and then Apply, and pastes nothing", shown("filters") + " " + count("apply") + " " + count("paste"), "false 2 0"); key(27); pressOn(el("funnel"));
    pressOn(el("funnel")); check("no press on any of it drags the panel", reached, 0);
    check("starting on Text", onTab(), "Text"); pressOn(el("funnel")); fake.words = "http"; pressOn(choice("type:Pictures")); check("the tab stays until Apply", onTab(), "Text"); pressOn(choice("apply")); check("a filter with nothing here opens the first tab that has some", onTab(), "Media");
    fake.words = ""; helper.ClearChoices();
    fake.lists.pinned = [{ heading: "Scripts", clips: 2, folded: false }, { heading: "<b>Links</b>", clips: 4, folded: true }];
    window.kept = fake.add("pinned", { title: "Unlock an account", named: true, detail: "Unlock-ADAccount -Identity" }).id; fake.lists.pinned.splice(1, 0, fake.lists.pinned.shift());
    fake.add("pinned", { title: "loose" }); pressOn(tab("pinned"));
  });
  step(function () {
    var h = within(el("list"), "group"), r = rows();
    check("headings, with how many clips", words(h[0]) + "|" + words(h[1]), "Scripts2|<b>Links</b>4");
    check("in their places", h[0].offsetTop > r[0].offsetTop && h[0].offsetTop < r[1].offsetTop && h[1].offsetTop > r[1].offsetTop, true);
    check("open and folded look different", /open/.test(h[0].getElementsByTagName("img")[0].src) + " " + /closed/.test(h[1].getElementsByTagName("img")[0].src), "true true");
    check("a named clip shows its contents under the name", title(r[1]) + "|" + small(r[1]), "Unlock an account|Unlock-ADAccount -Identity");
    pressOn(h[0].getElementsByTagName("div")[0]); check("a press on a heading folds it", last("fold"), "fold Scripts"); check("and isn't a press on a clip", count("press"), 0);
    pressOn(h[1]); check("whatever it's called", last("fold"), "fold <b>Links</b>");
    middle(h[0]); check("the middle button does nothing there", count("delete"), 0);
    check("its own menu", mouse(h[0], "contextmenu", 0, 50, 90) + " " + last("groupmenu"), "false groupmenu Scripts");
    window.heading = h[0]; fake.front = true; pressOn(el("q"));
  });
  step(function () {
    key(40); check("the arrows skip headings", chosen(), "Unlock an account"); key(40); check("and stop at the last clip", chosen(), "Unlock an account"); key(27);
    fake.lists.pinned[1].folded = true; fake.lists.pinned.splice(2, 1); fake.version++;
  });
  step(function () {
    var h = within(el("list"), "group"); check("folded", titles() + " " + /closed/.test(h[0].getElementsByTagName("img")[0].src) + " " + (h[0] === heading), "loose true true");
    fake.add("pinned", { title: "print spooler", named: true, detail: "Restart-Service Spooler" }); fake.words = ""; fake.front = true; pressOn(el("q")); el("q").value = "spooler";
  });
  step(function () {
    check("words are marked in the name and under it", hits(rows()[0]), "spooler,Spooler"); check("nothing dragged the panel", reached, 0);
    window.onunload();
  });
}

// Used with the real helper: does one thing on the page and says what it shows.
if (MODE === "look") {
  // Made-up colors: each one is the old one with its light and dark swapped, so none of them can be mistaken for the old ones.
  var OLD = "1d252d 12181e 232d37 2a3540 33414e 4a3c17 6b511a 26313b 2c3742 323d48 27313a 45525e 586675 4a5865 f2b63c ffffff 1a1300 9aa8b4 cfd9e1 6f7d89 5c6974 86c5f4".split(" ");
  function swap(c) { return "#" + ("00000" + (0xffffff - parseInt(c, 16)).toString(16)).slice(-6); }
  function wear(font, size) {
    fake.look = { usual: false, font: font, fontSize: size, clip: "#000001", colors: {} };
    each(OLD, function (c) { fake.look.colors["#" + c] = swap(c); });
    each("tab-text tab-text-on tab-media tab-media-on tab-files tab-files-on tab-pinned tab-pinned-on clip-text clip-lock clip-tile pause resume clear funnel funnel-on open closed off grip badge badge-none search search-on pill pill-on".split(" "), function (n) { fake.pictures[n] = PNG + "#" + n; });
    fake.looks++;
  }
  function own(n) { for (var c = n.firstChild; c; c = c.nextSibling) if (c.nodeType === 3 && /\S/.test(c.nodeValue)) return true; return false; }
  // Words that are cut off, or lie over other words. The ones in "may" end in three dots when there's no room.
  function trouble(root, may) {
    var all = pick(root.getElementsByTagName("*"), function (n) { return n.offsetWidth > 0 && own(n) && n.tagName !== "SPAN"; }), r = [], edge = root.getBoundingClientRect();
    each(all, function (n) {
      var a = n.getBoundingClientRect(), name = (n.id || n.className) + " '" + words(n).substr(0, 14) + "'";
      if (n.scrollHeight > n.offsetHeight) r.push(name + " is cut off below");
      if (!may.test(n.id + " " + n.className) && (n.scrollWidth > n.offsetWidth || a.right > edge.right + 1)) r.push(name + " is cut off at the side");
      each(all, function (o) {
        if (o === n || o.contains(n) || n.contains(o)) return;
        var b = o.getBoundingClientRect();
        if (a.left < b.right - 1 && b.left < a.right - 1 && a.top < b.bottom - 3 && b.top < a.bottom - 3) r.push(name + " is on " + (o.id || o.className));
      });
    });
    return r.slice(0, 4).join("; ");
  }
  var MAY = /^(hint)? ?(t|s|name|box|hint)?$/, usualSheet, usualTop;
  function fits(name) {
    step(function () {
      var bar = el("search").getBoundingClientRect(), p = within(el("labels"), "in")[0], k = within(el("list"), "keep")[0];
      check(name + ": the panel", trouble(el("frame"), MAY), "");
      check(name + ": the search box holds its words", el("q").clientHeight >= el("hint").scrollHeight && el("hint").offsetTop + el("hint").offsetHeight <= el("search").offsetHeight && el("tabs").getBoundingClientRect().top >= bar.bottom, true);
      check(name + ": pictures are asked for in the size they're shown", last("pictures"), "pictures " + el("search").offsetHeight + " " + p.offsetHeight);
      check(name + ": a pill in one piece", p.offsetHeight, within(el("labels"), "cap")[0].offsetHeight);
      check(name + ": the list ends above the bottom strip", el("list").offsetTop + el("list").offsetHeight, height() - 16);
      var t = within(el("list"), "t");
      check(name + ": clips keep their own font and size", pick(t, function (n) { return n.currentStyle.fontSize !== "13px" || n.offsetHeight !== 18; }).length + " " + t[t.length - 1].currentStyle.fontFamily.replace(/["']/g, ""), "0 Consolas");
      click(tab("pinned"));
    });
    step(function () { check(name + ": groups", trouble(el("frame"), MAY), ""); click(el("funnel")); });
    step(function () { check(name + ": filters", trouble(el("filters"), MAY), ""); el("filters").scrollTop = 9999; click(pick(el("filters").getElementsByTagName("*"), function (n) { return n.getAttribute("data-do") === "days"; })[0]); });
    step(function () { check(name + ": the calendar", trouble(el("filters"), MAY), ""); click(el("funnel")); click(tab("text")); });
  }
  function height() { return parseInt(document.body.style.height, 10); }
  function size(w, h) { fake.size = { width: w, height: h, done: true, background: "look/made-up.png" }; fake.room--; }
  step(function () {
    fake.labels = [{ kind: "date", text: "Last 7 days" }, { kind: "type", text: "Spreadsheets" }];
    fake.add("text", { title: "in its own font gjpq", font: "Consolas" }); fake.add("text", { title: "plain gjpq", detail: "Some details gjpq", ready: true }); fake.add("text", { title: "\u2022\u2022\u2022", secret: true, secondsLeft: 48 }); fake.add("text", { title: "lost", gone: true });
    fake.add("pinned", { title: "kept" }); fake.lists.pinned.unshift({ heading: "Work gjpq", clips: 128, folded: false });
    fake.choices.offered = fake.choices.offered; fake.choices.types = ["PDFs"]; fake.choices.first = "2026-12-08"; fake.choices.last = "2026-12-24"; fake.choices.date = "Dec 8 - 24";
  });
  step(function () {
    usualSheet = document.styleSheets[0].cssText; usualTop = el("list").offsetTop;
    check("look: the starting one needs nothing drawn", count("pictures"), 0); check("look: asked for once", count("appearance"), 1);
    fake.size.background = "look/made-up.png"; wear("Segoe UI", 10);
  });
  step(function () {
    var sheet = document.styleSheets[0].cssText.toLowerCase(), left = pick(OLD, function (c) { return sheet.indexOf("#" + c) >= 0; });
    check("look: no old color is left", left.join(" "), "");
    check("look: text, box and open tab", [document.body.currentStyle.color, el("q").currentStyle.backgroundColor, tab("text").currentStyle.backgroundColor].join(" ").toLowerCase(), swap("ffffff") + " " + swap("12181e") + " " + swap("2a3540"));
    check("look: clip text has its own color", within(el("list"), "t")[2].currentStyle.color, "#000001");
    var old = pick(document.images, function (i) { return /images\//.test(i.src); });
    check("look: every picture follows", old.length ? old[0].src : "", "");
    check("look: also behind the search box", /#search/.test(el("sleft").currentStyle.backgroundImage), true);
    check("look: and the background", el("bg").getAttribute("src"), "look/made-up.png");
    check("look: the same font moves nothing", el("list").offsetTop, usualTop);
    fake.paused = true; fake.version++;
  });
  step(function () { check("look: pictures that change later do too", /#resume$/.test(el("pause").src), true); fake.paused = false; fake.version++; });
  each([["Segoe UI", 8], ["Segoe UI", 20], ["Georgia", 10], ["Georgia", 20], ["Gabriola", 12]], function (f) { step(function () { calls = []; wear(f[0], f[1]); }); fits(f.join(" ")); });
  step(function () { size(220, 420); wear("Segoe UI", 20); }); fits("Segoe UI 20, smallest panel");
  step(function () { size(700, 900); wear("Georgia", 14); }); fits("Georgia 14, wide panel");
  step(function () { size(280, 1000); fake.look = { usual: true, font: "Segoe UI", fontSize: 10, clip: "#ffffff", colors: {} }; fake.size.background = "images/panel.png"; fake.looks++; });
  step(function () {
    check("look: the starting one comes back whole", document.styleSheets[0].cssText === usualSheet, true);
    check("look: with its pictures", [el("pause").src, el("bg").src].join(" ").replace(/\S*images/g, "images") + " " + el("list").offsetTop, "images/pause.png images/panel.png " + usualTop);
    fake.look = { error: "Something went wrong" }; fake.looks++; calls = [];
  });
  step(function () { check("look: one that can't be read changes nothing, and isn't asked for again and again", count("appearance") + " " + (document.styleSheets[0].cssText === usualSheet), "1 true"); });
}
if (MODE === "fade") {
  var kept;
  function back() { return String(el("bg").src).replace(/^.*\/(images|look)\//, "$1/"); }
  for (var fi = 0; fi < 30; fi++) fake.add("text", {});
  step(function () { check("fade: solid at first", hidden() + " " + back() + " " + fake.shots.length, "0000 images/panel.png 0"); fake.fade = 50; });
  step(function () {
    check("fade: see-through shows the picture and hides the page", hidden() + " " + /^look\/see-\d+\.png$/.test(back()), "1111 true");
    check("fade: the content was drawn on black and on white, in full strength", fake.shots.slice(0, 2).join(", ").toLowerCase(), "frame #000000 plain, frame #ffffff plain");
    check("fade: and the page has its own background again", el("frame").style.backgroundColor, "");
    check("fade: the page's window takes the mouse, once there's nothing on it", fake.caught, "true 1111");
    var l = el("list"); check("fade: it says where the scroll bar is", fake.asked.replace(/^\w+ /, ""), [l.clientWidth, l.offsetTop, l.offsetWidth - l.clientWidth, l.offsetHeight].join(" "));
    check("fade: there is one", l.offsetWidth - l.clientWidth > 5, true);
    fake.same = true;
  });
  step(function () { }); step(function () { }); step(function () { }); step(function () { }); step(function () { });
  step(function () { kept = fake.shots.length; });
  step(function () { }); step(function () { });
  step(function () { check("fade: nothing is drawn again while nothing changes", fake.shots.length, kept); fake.same = false; kept = back(); fake.arrive("text", { title: "a new one" }); });
  step(function () { check("fade: a new clip makes a new picture", (back() !== kept) + " " + hidden(), "true 1111"); kept = back(); el("list").scrollTop = 200; });
  step(function () { check("fade: so does scrolling", back() !== kept, true); kept = back(); fake.fade = 0; fake.over = 1; });
  step(function () { check("fade: the mouse comes over it", hidden() + " " + back(), "0000 images/panel.png"); check("fade: and the page's window is put back before anything shows on it", fake.caught, "false 1111"); mouse(rows()[2], "mouseover"); });
  step(function () { check("fade: a clip lights up", within(el("list"), "hover").length, 1); fake.fade = 50; fake.over = 0; });
  step(function () { check("fade: the mouse leaves, and nothing stays lit", within(el("list"), "hover").length + " " + hidden() + " " + (back() !== kept), "0 1111 true"); click(el("funnel")); });
  step(function () { check("fade: solid with the filter box open", fake.busy + " " + hidden(), "true 0000"); click(el("funnel")); });
  step(function () { check("fade: and see-through once it closes", fake.busy + " " + hidden(), "false 1111"); fake.front = true; el("q").focus(); });
  step(function () { check("fade: solid while the search box is typed in", fake.busy + " " + hidden(), "true 0000"); fake.front = false; });
  step(function () { check("fade: and not after", hidden(), "1111"); fake.over = 1; mouse(rows()[2], "mouseover"); });
  step(function () { check("fade: with the box unticked, clips still light up", within(el("list"), "hover").length + " " + hidden(), "1 1111"); fake.over = 0;
    kept = back(); fake.size = { width: 280, height: 1000, done: true, background: "look/panel-new.png" }; fake.looks++; });
  step(function () { check("fade: a new background color makes a new picture", /^look\/see-/.test(back()) + " " + (back() !== kept), "true true"); fake.fade = 0; });
  step(function () { check("fade: and shows when it's solid again", hidden() + " " + back(), "0000 look/panel-new.png"); kept = fake.shots.length; fake.cantDraw = true; fake.fade = 50; });
  step(function () { check("fade: if it can't be drawn, it stays solid", hidden() + " " + back() + " " + el("frame").style.backgroundColor, "0000 look/panel-new.png "); check("fade: and doesn't keep trying", fake.shots.length - kept, 1); });
}

if (MODE === "size") {
  // Everything that should be inside its box, and what sticks out of it.
  function box(n) { return n.getBoundingClientRect(); }
  function sticksOut(root, all) {
    var a = box(root), r = [];
    each(all, function (n) { var b = box(n); if (n.offsetWidth && (b.left < a.left - 1 || b.right > a.right + 1)) r.push(n.id || n.className || n.tagName); });
    return r.join(",");
  }
  function every(root) { return root.getElementsByTagName("*"); }
  function apart(a, b) { return box(a).right <= box(b).left + 1; }
  window.strips = function () { var r = []; each(["right", "bottom", "corner"], function (id) { var b = el(id).getBoundingClientRect(), o = document.body.getBoundingClientRect(); r.push([id, b.left - o.left, b.top - o.top, b.right - b.left, b.bottom - b.top].join(" ")); }); return r.join("|"); };
  function faint() { var r = []; each(["right", "bottom"], function (id) { var s = el(id).currentStyle; r.push(s.backgroundColor === "transparent" && s.backgroundImage.indexOf("edge.png") > 0 ? "edge" : s.backgroundColor); }); return r.join(" ") + " " + el("corner").getAttribute("src").replace(/^.*(images)/, "$1"); }
  window.dragTo = function (w, h) { fake.size = { width: 280, height: 1000, done: false }; mouse(el("right"), "mousedown", 1); fake.size = { width: w, height: h, done: false }; };
  window.letGo = function () { fake.size.done = true; };
  function resize(w, h) { fake.size = { width: w, height: h, done: true, background: "look/panel-" + w + "x" + h + ".png" }; fake.room++; } // seen at the next look
  function at(w, h) {
    var name = w + " by " + h + ": ";
    step(function () { resize(w, h); });
    step(function () {
      check(name + "the panel", document.body.style.width + " " + document.body.style.height + " " + el("bg").style.width + " " + el("bg").style.height + " " + el("bg").getAttribute("src"), w + "px " + h + "px " + w + "px " + h + "px look/panel-" + w + "x" + h + ".png");
      check(name + "nothing sticks out", sticksOut(el("frame"), every(el("frame"))), "");
      var q = el("q"), s = el("search"), x = el("clear").style.display; el("clear").style.display = "block";
      check(name + "the search box in order", (box(el("clear")).right <= box(q).right + 1 && box(el("clear")).left > box(q).left) + " " + apart(el("clear"), el("funnel")) + " " + (box(el("funnel")).right < box(s).right) + " " + apart(s, el("pause")) + " " + (q.offsetWidth >= 100), "true true true true true"); el("clear").style.display = x;
      check(name + "its picture reaches the end", el("sleft").offsetWidth + el("sright").offsetWidth === s.offsetWidth && el("sright").offsetLeft === el("sleft").offsetWidth, true);
      var t = tabs(), wide = [], gaps = 0; each(t, function (n, i) { if (i && Math.abs(box(t[i - 1]).right - box(n).left) > 1) gaps++; wide.push(n.offsetWidth); });
      check(name + "four even tabs", gaps + " " + (Math.max.apply(null, wide) - Math.min.apply(null, wide) <= 1) + " " + (Math.abs(box(t[3]).right - box(el("frame")).right) <= 1), "0 true true");
      var pic = 0; each(t, function (n) { var b = within(n, "badge")[0]; if (box(b).right > box(n).right + 1 || b.offsetWidth < 28) pic++; });
      check(name + "counts fit on the tabs", pic, 0);
      check(name + "labels fit", pick(within(el("labels"), "pill"), function (p) { return box(p).right > box(el("frame")).right || box(within(p, "in")[0]).right > box(p).right || box(p).height > 30; }).length, 0);
      check(name + "each label still has its x", pick(every(el("labels")), function (n) { return n.tagName === "IMG" && n.offsetWidth === 16 && box(n).right <= box(el("frame")).right; }).length, 3);
      var list = box(el("list")), foot = box(el("bottom"));
      check(name + "the list ends above the strip", list.bottom <= foot.top + 1 && list.bottom - list.top > 60, true);
      var edges = box(el("right")).right + " " + box(el("bottom")).bottom + " " + (box(el("corner")).right <= w && box(el("corner")).bottom <= h && box(el("corner")).left > w - 20 && box(el("corner")).top > h - 20);
      check(name + "edges to drag are at the edges", edges, w + " " + h + " true");
      check(name + "the scroll bar can be reached", el("list").offsetWidth - el("list").clientWidth - (box(el("list")).right - box(el("right")).left) >= 10, true);
      var row = rows()[0]; check(name + "a row fills the list", row.offsetWidth, el("list").clientWidth);
      check(name + "long words end in dots inside it", box(within(row, "t")[0]).right <= box(row).right - 9, true);
      pressOn(el("funnel"));
    });
    step(function () {
      var f = el("filters"), end = choice("apply");
      check(name + "filters fit across", sticksOut(f, every(f)), "");
      check(name + "and down", box(f).bottom <= h - 14, true);
      end.scrollIntoView(false); check(name + "Apply can be reached", box(end).bottom <= box(f).bottom && box(end).top >= box(f).top, true);
      pressOn(choice("days"));
    });
    step(function () {
      var f = el("filters"), days = pick(every(el("days")), function (n) { return /^day:/.test(n.getAttribute("data-do") || ""); }), low = 0;
      each(days, function (n) { if (n.offsetWidth < 20 || n.scrollWidth > n.offsetWidth) low++; });
      check(name + "the calendar fits", sticksOut(f, every(f)) + " " + low + " " + (days.length > 20) + " " + (box(f).bottom <= h - 14), " 0 true true");
      choice("ok").scrollIntoView(false); check(name + "and OK can be reached", box(choice("ok")).bottom <= box(f).bottom, true);
      pressOn(el("funnel"));
    });
  }
  step(function () {
    fake.choices.date = "Dec 14 to Dec 18"; fake.choices.from = "A program with a rather long name that goes on"; fake.choices.first = "2026-12-14"; fake.choices.last = "2026-12-18"; fake.choices.types = ["Links"];
    fake.labels = [{ kind: "date", text: "Dec 14, 2025 to Dec 18, 2026" }, { kind: "type", text: "Formatted text, Spreadsheets and 3 more" }, { kind: "from", text: "A program with a rather long n\u2026" }];
    for (var i = 0; i < 40; i++) fake.add("text", { title: "Get-Service Spooler | Restart-Service -Force -PassThru | Select-Object Name, Status, StartType, DependentServices " + i });
    openFirst();
  });
  function openFirst() { click(tab("text")); }
  at(220, 1000); at(280, 1000); at(700, 1392); at(220, 300); at(700, 300);
  step(function () { resize(280, 1000); fake.labels = []; });
  step(function () { check("labels removed while the size changes don't stay", within(el("labels"), "pill").length + " " + shown("labels"), "0 false"); });
  step(function () {
    calls = []; fake.size = { width: 280, height: 1000, done: false }; mouse(el("right"), "mousedown", 1); check("the right edge", last("resize"), "resize right"); fake.size.width = 400;
  });
  step(function () {
    calls = []; mouse(rows()[0], "mouseover"); check("no preview meanwhile", count("hover"), 0); mouse(rows()[0], "mouseout");
    check("follows while it's dragged", document.body.style.width, "400px"); 
    check("what was pressed looks the same meanwhile", faint(), "edge edge images/grip.png");
    check("but keeps off the edges", (400 - box(el("right")).right) + " " + (1000 - box(el("bottom")).bottom >= 2) + " " + (400 - box(el("corner")).right >= 2), "2 true true");
    check("the background is stretched", el("bg").style.width + " " + el("bg").getAttribute("src"), "400px look/panel-280x1000.png");
    calls = []; return;
  });
  step(function () {
    check("many times a second", count("size") >= 8, true);
    fake.size = { width: 410, height: 1000, done: true, background: "look/panel-410x1000.png" };
  });
  step(function () {
    check("the new picture when it's let go", document.body.style.width + " " + el("bg").getAttribute("src"), "410px look/panel-410x1000.png"); calls = [];
  });
  step(function () {
    check("and it stops asking", count("size"), 0); check("the strips are at the edges again", faint() + " " + (410 - box(el("right")).right) + " " + (1000 - box(el("bottom")).bottom), "edge edge images/grip.png 0 0");
    var o = document.body.getBoundingClientRect(), hits = []; each([["right", 407, 300], ["bottom", 200, 994], ["corner", 396, 986]], function (p) { var n = document.elementFromPoint(o.left + p[1], o.top + p[2]); hits.push(n === el(p[0])); }); check("the strips get the mouse", hits.join(" "), "true true true");
    // Whether the sidebar leaves a press (201) or a second press (203) to the page. Read from sidebar.exe's own code: it looks
    // only at these tags and properties, so attachEvent and cancelBubble make no difference. If not, it moves the gadget.
    function kept(x, y, message) {
      var node = document.elementFromPoint(x, y);
      if (!node) return false;
      if (/^(TEXTAREA|INPUT|A|SELECT|IFRAME)$/.test(node.tagName)) return true;
      var part = node.componentFromPoint(x, y);
      if (part && part !== "outside") return true;
      for (; node && node.tagName !== "HTML"; node = node.parentElement) {
        if (node.tagName === "A") return true;
        if (message === 201 && (node.onmousedown !== null || node.onclick !== null)) return true;
        if (message === 203 && node.ondblclick !== null) return true;
      }
      return false;
    }
    function keptOn(message) {
      var r = [], b, ids = ["right", "bottom", "corner"];
      for (var n = 0; n < 3; n++) { b = box(el(ids[n])); r.push(kept((b.left + b.right) >> 1, (b.top + b.bottom) >> 1, message)); }
      return r.join(" ");
    }
    check("the sidebar leaves a press on the strips to the page", keptOn(201), "true true true");
    check("and a double-click", keptOn(203), "true true true");
    b = box(el("bar"));
    check("the panel can still be dragged by its bar", kept(b.left + 2, b.top + 2, 201), false);
    b = box(el("list"));
    check("and by the empty part of the list", kept(b.left + 60, b.bottom - 40, 201), false);
    mouse(el("bottom"), "mousedown", 1); check("the bottom edge", last("resize"), "resize bottom"); mouse(el("corner"), "mousedown", 1); check("the corner", last("resize"), "resize corner");
    var e = document.createEventObject(); e.button = 2; el("corner").fireEvent("onmousedown", e); check("only the left button", count("resize"), 2);
    var up = 0; document.body.attachEvent("onmousedown", function () { up++; }); mouse(el("corner"), "mousedown", 1); check("a press on the corner stops there", up, 0);
  });
  // Pictures keep their shape and use the room there is.
  step(function () { fake.add("media", { title: "Wide", look: "Image", thumb: true }); helper.Thumb = function () { return BIG; }; click(tab("media")); });
  function shape() { var i = within(el("list"), "thumb")[0]; return i.width + "x" + i.height; }
  step(function () { check("a picture in a wide panel", shape(), "192x96"); resize(220, 1000); });
  step(function () { check("in a narrow one", shape(), "160x80"); resize(700, 1000); });
  step(function () { check("and wide again", shape(), "192x96"); fake.lists.pinned = [{ heading: "PowerShell", clips: 2, folded: false }]; click(tab("pinned")); });
  step(function () { check("a group's name gets the room", within(el("list"), "name")[0].offsetWidth, 620); check("the gadget has a wrench", System.Gadget.settingsUI, "settings.html"); check("and the settings window can find the helper", window.clipboardPanel.helper === helper && window.clipboardPanel.parse("[7]")[0] === 7, true); });
}
function press(what) {
  var parts = what.split(" "), row = rows()[+parts[1]];
  if (parts[0] === "tab") click(tab(parts[1]));
  if (parts[0] === "copy") mouse(within(row, "t")[0], "mousedown", 1);
  if (parts[0] === "icon") mouse(within(row, "open")[0], "mousedown", 1);
  if (parts[0] === "delete") middle(row);
  if (parts[0] === "keep") click(within(row, "keep")[0]);
  if (parts[0] === "pause") click(el("pause"));
  if (parts[0] === "type") { mouse(el("q"), "mousedown", 1); el("q").value = parts[1]; }
  if (parts[0] === "key") key(+parts[1]);
  if (parts[0] === "menu") mouse(within(row, "t")[0], "contextmenu", 0, 50, 200);
}
function showing() { return titles() + (shown("paused") ? " (paused)" : "") + (shown("problem") ? words(el("problem")) : ""); }
function closePage() { window.onunload(); }

// Made-up clips for pictures of the page.
function showSize(w, h) { fake.size = { width: w, height: h, done: true, background: "images/panel.png" }; fake.room++; showFor("text"); }
function showFor(view) {
  if (view === "labels") { if (shown("filters")) pressOn(el("funnel")); showFor("search"); showLabels(); return; }
  function showLabels() { fake.labels = [{ kind: "date", text: "Dec 14 to Dec 18" }, { kind: "type", text: "Links, PDFs" }]; choose({ date: "Dec 14 to Dec 18", first: "2026-12-14", last: "2026-12-18", types: ["Links", "PDFs"] }); }
  if (view === "filters") { showFor("text"); choose({ offered: ["Plain text", "Formatted text", "Pictures", "Scripts", "Other files"] }); pressOn(el("funnel")); return; }
  if (view === "days") { showLabels(); pressOn(el("funnel")); pressOn(el("funnel")); pressOn(choice("days")); return; }
  if (view === "pinned") {
    showFor("text"); helper.ClearChoices(); el("q").value = ""; fake.words = ""; var P = fake.lists.pinned; fake.add("pinned", { title: "Printer guide", named: true, detail: "https://example.com/printers", look: "Link", icon: "https" }); P = fake.lists.pinned;
    P.unshift({ heading: "Links", clips: 1, folded: false }); P.unshift({ heading: "Email replies", clips: 4, folded: true });
    fake.add("pinned", { title: "Unlock an account", named: true, detail: "Unlock-ADAccount -Identity" }); fake.add("pinned", { title: "Restart print spooler", named: true, detail: "Restart-Service Spooler" });
    P = fake.lists.pinned; var x = P.splice(0, 2); P.splice(2, 0); fake.lists.pinned = [{ heading: "Email replies", clips: 4, folded: true }, P[1], P[2], { heading: "PowerShell", clips: 2, folded: false }, x[0], x[1]]; fake.version++; pressOn(tab("pinned")); return;
  }
  if (view === "search") { showFor("text"); fake.add("files", { title: "Printer guide.pdf", look: "File", icon: ".pdf" }); fake.add("pinned", { title: "print queue" }); fake.front = true; click(el("q")); el("q").value = "print"; return; }
  if (view === "paused") { fake.notice = "Too large to keep"; fake.paused = true; fake.add("pinned", { title: "Restart-Service Spooler" }); click(tab("pinned")); return; }
  window.onload();
  var L = fake.lists; L.text = []; L.media = []; L.files = []; L.pinned = []; fake.notice = "";
  fake.add("text", { title: "192.0.2.25", when: "Yesterday" }); fake.add("text", { title: "Thanks for letting me know. I will stop by this afternoon.", when: "1:52 PM" });
  fake.add("text", { title: "\u2022\u2022\u2022\u2022\u2022\u2022\u2022\u2022\u2022\u2022\u2022\u2022", secret: true, secondsLeft: 48 });
  fake.add("text", { title: "https://example.com/printers", look: "Link", icon: "https", when: "3:38 PM" }); fake.add("text", { title: "Get-Service Spooler | Restart-Service", ready: true });
  fake.add("media", { title: "Bell tone.mp3", look: "Audio", icon: ".mp3", detail: "Audio", when: "Yesterday" }); fake.add("media", { title: "Picture", look: "Image", icon: ".png", detail: "1000 x 500", thumb: true, ready: true });
  click(tab(view));
}
