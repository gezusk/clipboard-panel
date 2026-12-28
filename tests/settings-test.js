// A stand-in sidebar, panel and helper for the settings window, then the checks. Loaded before settings.js.
var calls = [], out = [], done = false, steps = [];
function each(a, f) { for (var i = 0; i < a.length; i++) f(a[i], i); }
function text(o) { if (o === null) return "null"; var p = [], k; if (typeof o === "string") return '"' + o.replace(/[\\"]/g, "\\$&") + '"'; if (typeof o !== "object") return String(o); for (k in o) p.push(text(k) + ":" + text(o[k])); return "{" + p.join(",") + "}"; }
function read(s) { return eval("(" + s + ")"); }
function usual() { return { background: "#1D252D", highlight: "#F2B63C", font: "Segoe UI", fontSize: 10, textColor: "", wallpaper: "", fit: "fill", dim: 60, clear: 0, solidOnHover: true }; }
var STYLE = ',"style":{"background":"#1D252D","highlight":"#F2B63C","font":"Segoe UI","fontSize":10,"textColor":"","wallpaper":"","fit":"fill","dim":60,"clear":0,"solidOnHover":true}';
var fake = { saved: { clearDays: 30, mostClips: 500, imageMb: 200, shortcutOn: true, shortcut: "Ctrl + `", message: "", style: usual(), usual: usual() }, mouse: "0 0 0", hard: false, many: 0, have: 40, check: { keys: "Ctrl + Shift + K", message: "" } };
if (MODE === "never") { fake.saved.clearDays = 0; fake.saved.shortcutOn = false; fake.saved.message = "Your settings couldn't be read, so old clips aren't being cleared. Press OK to use the ones shown here."; }
var PNG = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg=="; fake.own = false; fake.picked = { number: 3, taken: false, message: "" };
if (MODE === "wallpaper") fake.saved.style.wallpaper = "waves";
var helper = MODE === "real" ? window.external : {
  ReadSettings: function () { return text(fake.saved); },
  TrySettings: function (s) { calls.push("try " + s); var w = read(s); return text({ clears: Math.max(0, fake.have - w.mostClips) }); },
  SaveSettings: function (s) { calls.push("save " + s); return "{}"; },
  TryLook: function (s) { calls.push("look " + s); fake.look = read(s).style; return '{"text":"#ffffff","hard":' + fake.hard + "}"; },
  Fonts: function () {
    calls.push("fonts");
    var f = ["Arial", "Calibri", "Comic Sans MS", "Consolas", "Courier New", "Gabriola", "Georgia", "Impact", "Segoe Print", "Segoe UI", "Tahoma", "Times New Roman", "Verdana", "Webdings", "Wingdings"], r = [];
    for (var i = 0; i < fake.many; i++) r.push('["Made up ' + (1000 + i) + '",false]');
    each(f, function (n) { r.push('["' + n + '",' + /dings/.test(n) + "]"); });
    return '{"fonts":[' + r.join(",") + "]}";
  },
  Mouse: function () { return fake.mouse; },
  Wallpapers: function () { calls.push("wallpapers"); var w = { dusk: PNG, waves: PNG, wood: PNG }; if (fake.own) w.own = PNG; return text(w); },
  PickWallpaper: function () { calls.push("browse"); return "{}"; },
  PickedWallpaper: function () { return text(fake.picked); },
  CancelSettings: function () { calls.push("cancel"); return "{}"; },
  HoldShortcut: function (on) { calls.push("hold " + on); return "{}"; },
  CheckShortcut: function (key, ctrl, alt, shift) { calls.push("check " + key + " " + ctrl + " " + alt + " " + shift); return text(fake.check); }
};
window.System = { Gadget: { document: { parentWindow: MODE === "broken" ? {} : { clipboardPanel: { helper: helper, parse: read } } } } };

function el(id) { return document.getElementById(id); }
function check(name, actual, expected) { out.push((actual === expected ? "PASS  " : "FAIL  ") + "settings: " + name + (actual === expected ? "" : "  (expected '" + expected + "', got '" + actual + "')")); }
function starting(s) { var r = []; each(calls, function (c) { if (c.indexOf(s) === 0) r.push(c); }); return r; }
function count(s) { return starting(s).length; }
function last(s) { return starting(s).pop(); }
function shown(id) { return el(id).offsetHeight > 0 && el(id).style.display !== "none"; }
function words(id) { return shown(id) ? el(id).innerText : ""; }
function key(code, ctrl, alt, shift) { var e = document.createEventObject(); e.keyCode = code; e.ctrlKey = !!ctrl; e.altKey = !!alt; e.shiftKey = !!shift; return el("keys").fireEvent("onkeydown", e); }
function close(ok) { var e = { closeAction: ok ? 1 : 2, Action: { commit: 1, cancel: 2 }, cancel: false }; System.Gadget.onSettingsClosing(e); return e.cancel; }
function testReport() { return done ? out.join("\r\n") : ""; }
function testProgress() { return out[out.length - 1] || "nothing"; }
window.onerror = function (m, f, line) { out.push("FAIL  settings: script error: " + m + " at line " + line); done = true; return true; };
function step(f) { steps.push(f); }
function run() { if (!steps.length) { done = true; return; } var f = steps.shift(); f(); setTimeout(run, 650); } // longer than the wait before the yellow line
if (MODE !== "real") setTimeout(run, 700);

function high() { return parseInt(document.body.currentStyle.height, 10); }
function outside() { // what the sidebar would cut off
  var r = [], bottom = Math.min(high(), 400);
  each(document.body.getElementsByTagName("*"), function (n) { if (el("fonts").contains(n) && n !== el("fonts")) return; var b = n.getBoundingClientRect(); if (n.offsetWidth && (b.right > 300 || b.bottom > bottom)) r.push(n.id || n.className || n.tagName); });
  return r.join(",");
}
var below;
function set(id, v) { el(id).focus(); el(id).value = v; }
function away() { el("on").focus(); }
if (MODE === "broken") step(function () {
  check("without a panel, says so", words("problem"), "Settings can't be opened. Close the panel and add it again.");
  check("and shows nothing else", shown("all"), false);
  check("and closing it is fine", (window.onunload(), "ok"), "ok");
});
if (MODE === "never") {
  step(function () {
    check("Never is shown", el("never").checked + " " + el("after").checked + " " + el("days").disabled + " " + el("days").value, "true false true 30");
    check("the shortcut is off", el("on").checked + " " + el("keys").disabled, "false true");
    check("the message", words("note"), fake.saved.message);
    check("everything still fits", outside(), ""); check("no taller than the sidebar allows", high() <= 400, true);
    key(75, true); check("no new shortcut while it's off", count("check"), 0);
    el("after").checked = true; el("on").checked = true;
  });
  step(function () { check("days again", el("days").disabled + " " + el("keys").disabled, "false false"); el("never").checked = true; set("clips", "20"); });
  step(function () { check("both messages", shown("note") + " " + words("warn"), "true Saving this will clear 20 older clips now."); check("fit together", outside(), ""); set("clips", "500"); });
  step(function () { check("grayed out", el("days").disabled + " " + el("days").className, "true box number off"); check("OK keeps the window closed", close(true), false); check("saves Never", last("save"), 'save {"clearDays":0,"mostClips":500,"imageMb":200,"shortcutOn":true,"shortcut":"Ctrl + `"' + STYLE + "}"); });
}
if (MODE === "normal") {
  step(function () {
    check("page mode", document.documentMode, 5);
    check("shows what's saved", [el("after").checked, el("never").checked, el("days").value, el("clips").value, el("images").value, el("on").checked, el("keys").value].join(" "), "true false 30 500 200 true Ctrl + `");
    check("no warnings", words("note") + words("warn"), ""); check("asks nothing yet", count("try"), 0);
    check("everything fits in the sidebar's 300 by 400", outside(), "");
    set("days", "7");
  });
  step(function () { check("a change asks once", count("try") + " " + last("try"), '1 try {"clearDays":7,"mostClips":500,"imageMb":200}'); check("nothing to clear, no line", words("warn") + words("pins"), "Pinned clips are never cleared."); below = el("on").getBoundingClientRect().top; set("clips", "28"); });
  step(function () { check("says how many", words("warn"), "Saving this will clear 12 older clips now."); check("in place of the note about pins", shown("pins"), false); check("nothing below it moves", el("on").getBoundingClientRect().top, below); check("still nothing saved", count("save"), 0); set("clips", "39"); });
  step(function () { check("just one", words("warn"), "Saving this will clear 1 older clip now."); fake.have = 2039; set("clips", "38"); });
  step(function () { check("the longest line", words("warn"), "Saving this will clear 2001 older clips now."); check("fits too", outside(), ""); fake.have = 40; set("clips", "abc"); });
  step(function () { check("letters don't stay", el("clips").value, ""); check("an empty box counts as the number it had before", last("try"), 'try {"clearDays":7,"mostClips":500,"imageMb":200}'); away(); });
  step(function () { check("and gets it back", el("clips").value, "500"); set("clips", "3"); });
  step(function () { check("too small while typing", el("clips").value + " " + words("warn"), "3 Saving this will clear 30 older clips now."); away(); });
  step(function () { check("goes to the nearest limit", el("clips").value, "10"); set("images", "9999"); });
  step(function () { away(); });
  step(function () { check("so does too large", el("images").value, "2000"); set("clips", "500"); });
  step(function () { check("the line goes away", words("warn") + words("pins"), "Pinned clips are never cleared."); el("keys").focus(); });
  step(function () {
    check("the shortcut is let go", last("hold"), "hold true"); check("says what to do", el("said").innerText, "Press the new shortcut.");
    key(17, true); key(16, true, false, true); check("Ctrl alone isn't a shortcut", count("check"), 0);
    check("the key goes no further", key(75, true, false, true), false); check("the helper names it", last("check"), "check 75 true false true");
    check("a new one", el("keys").value, "Ctrl + Shift + K");
    var was = el("keys").value; el("keys").value = "Ctrl + Alt + Shift + Page Down"; check("a long one can be read", el("keys").scrollWidth <= el("keys").clientWidth, true); el("keys").value = was;
    fake.check = { keys: "Ctrl + C", message: "Ctrl + C is needed in other programs" }; key(67, true);
    check("one that can't be used", el("keys").value + "|" + el("said").innerText, "Ctrl + Shift + K|Ctrl + C is needed in other programs.");
    fake.check = { keys: "Ctrl + Alt + Shift + Page Down", message: "Ctrl + Alt + Shift + Page Down is already used by another program" }; key(34, true, true, true); check("a long refusal fits", outside(), "");
    key(9); check("Tab moves on", count("check"), 3); away();
  });
  step(function () { check("held again", last("hold"), "hold false"); check("the hint is back", el("said").innerText, "Click the box to change it.");
    set("clips", "20"); check("OK before the line could show: the window stays open", close(true) + " " + count("save"), "true 0"); check("and shows it", words("warn"), "Saving this will clear 20 older clips now.");
    check("OK again", close(true), false); check("saves what's shown", last("save"), 'save {"clearDays":7,"mostClips":20,"imageMb":2000,"shortcutOn":true,"shortcut":"Ctrl + Shift + K"' + STYLE + "}");
    window.onunload(); check("once, and no Cancel after it", count("save") + " " + count("cancel"), "1 0"); });
}
if (MODE === "cancel") {
  step(function () { set("clips", "10"); });
  step(function () { calls = []; check("Cancel closes", close(false), false); window.onunload(); check("and does only that", calls.join("|"), "cancel"); });
}
if (MODE === "gone") step(function () { set("clips", "10"); calls = []; window.onunload(); check("closed some other way counts as Cancel", calls.join("|"), "cancel"); });
function press(n, x, y) { var e = document.createEventObject(); e.button = 1; e.clientX = x || 0; e.clientY = y || 0; n.fireEvent("onmousedown", e); }
function at(id, dx, dy) { var b = el(id).getBoundingClientRect(), c = document.body.getBoundingClientRect(); press(el(id), b.left - c.left + dx, b.top - c.top + dy); }
function page(name) { press(el("to-" + name)); }
function pages() { var r = []; each(["clips", "colors", "font", "background"], function (p) { if (shown(p + "-page")) r.push(p); }); return r.join(","); }
function onList() { var r = []; each(pick("div", "picked"), function (n) { if (el("names").contains(n)) r.push(n); }); return r; }
function color(n) { return n.currentStyle.backgroundColor.toUpperCase(); }
function tile(n) { return pick("div", "tile")[n]; }
function pick(tag, name) { var r = []; each(document.body.getElementsByTagName(tag), function (n) { if ((" " + n.className + " ").indexOf(" " + name + " ") >= 0) r.push(n); }); return r; }
// The sidebar moves a window with the mouse unless what's pressed, or something around it, has the property.
function kept(n) { for (; n && n.tagName !== "BODY"; n = n.parentNode) if (n.onmousedown || n.tagName === "INPUT") return true; return false; }
if (MODE === "colors") {
  step(function () {
    check("opens on Clips", pages(), "clips"); check("four tabs", words("tabs").replace(/\s+/g, " ").replace(/ $/, ""), "ClipsColorsFontBackground");
    page("colors");
  });
  step(function () {
    check("Colors", pages(), "colors"); check("fits", outside(), "");
    check("what's set", [el("code-background").innerText, el("code-highlight").innerText, el("auto").checked, el("which").innerText, el("code").value].join(" "), "#1D252D #F2B63C true Background color #1D252D");
    check("shown on the swatches", [color(el("now-background")), color(el("now-highlight")), color(el("now-textColor"))].join(" "), "#1D252D #F2B63C #FFFFFF");
    check("nothing on the panel has changed", fake.look ? text(fake.look) : "", text(usual()));
    each(["square", "hue", "tiles", "tabs", "row-highlight"], function (id) { check("the sidebar leaves a press to the page: " + id, kept(el(id)), true); });
    press(el("row-highlight"));
    check("a press on a row picks what's changed", el("which").innerText + " " + el("code").value, "Highlight color #F2B63C");
    var ring = el("ring"), h = el("hueAt"); check("the marks are where that color is", [Math.abs(ring.offsetLeft + 6 - 0.752 * 225) < 2, Math.abs(ring.offsetTop + 6 - 0.051 * 117) < 2, Math.abs(h.offsetTop + 2 - 40.2 / 360 * 117) < 2].join(" "), "true true true");
    calls = []; at("square", 225, 0);
  });
  step(function () {
    check("a press on the square", el("code").value + " " + color(el("now-highlight")) + " " + el("code-highlight").innerText, "#FFAB00 #FFAB00 #FFAB00");
    check("shows on the panel, once", count("look") + " " + fake.look.highlight, "1 #FFAB00");
    check("and only that changes", fake.look.background + fake.look.textColor + fake.look.font, "#1D252DSegoe UI");
    fake.mouse = "1000 500 1"; at("square", 100, 50); calls = []; window.t0 = new Date().getTime();
    window.dragging = setInterval(function () { fake.mouse = (1000 + (new Date().getTime() - t0) / 10) + " 500 1"; }, 10);
  });
  step(function () {
    var n = count("look"), s = (new Date().getTime() - t0) / 1000; check("dragging follows the mouse, at most 10 times a second (" + n + ")", n >= 3 && n <= s * 10 + 2, true);
    clearInterval(dragging); fake.mouse = "3000 -500 1";
  });
  step(function () { check("past the edge it stays at the corner", el("code").value, "#FFAB00"); fake.mouse = "885 617 0"; });
  step(function () { check("letting go ends it there", el("code").value + " " + fake.look.highlight, "#000000 #000000"); fake.mouse = "1000 500 0"; });
  step(function () { check("and it stays", el("code").value, "#000000"); at("square", 225, 0); });
  step(function () { check("black keeps its hue", el("code").value, "#FFAB00"); at("hue", 5, 39); });
  step(function () { check("the hue bar", el("code").value, "#00FF00"); check("the square takes on the hue", color(el("square")), "#00FF00"); at("square", 0, 0); });
  step(function () { check("white", el("code").value, "#FFFFFF"); at("hue", 5, 78); });
  step(function () { check("the hue can be changed on white", el("code").value + " " + color(el("square")), "#FFFFFF #0000FF"); press(tile(5)); });
  step(function () {
    check("a ready-made color", el("code").value + " " + fake.look.highlight + " " + color(tile(5)), "#4A90E2 #4A90E2 #4A90E2"); check("eight of them", pick("div", "tile").length, 8);
    set("code", "f2b63c");
  });
  step(function () { check("a code without #", fake.look.highlight + " " + el("code").value, "#F2B63C f2b63c"); el("auto").focus(); });
  step(function () { check("is tidied up", el("code").value, "#F2B63C"); set("code", "#0a7d6a"); });
  step(function () { check("small letters", fake.look.highlight, "#0A7D6A"); set("code", "#0a7d6"); });
  step(function () { check("half a code changes nothing", fake.look.highlight, "#0A7D6A"); set("code", "#GG0000"); });
  step(function () { check("nor does a wrong one", fake.look.highlight, "#0A7D6A"); el("auto").focus(); });
  step(function () { check("and the box goes back", el("code").value, "#0A7D6A"); el("auto").checked = false; });
  step(function () {
    check("Automatic off: the text starts as it was, and is what's changed", el("which").innerText + " " + fake.look.textColor + " " + el("code").value, "Text color #FFFFFF #FFFFFF");
    fake.hard = true; set("code", "#333333");
  });
  step(function () { check("hard to read", words("hard"), "This may be hard to read on this background."); check("fits on its line", outside() + (el("hard").scrollWidth > el("hard").offsetWidth), "false"); check("still allowed", fake.look.textColor, "#333333"); fake.hard = false; set("code", "#EEEEEE"); });
  step(function () { check("and the heading is back", words("hard") + words("which"), "Text color"); el("auto").checked = true; });
  step(function () { check("Automatic again", "[" + fake.look.textColor + "] " + color(el("now-textColor")), "[] #FFFFFF"); press(tile(1)); });
  step(function () { check("picking a color turns Automatic off", el("auto").checked + " " + (fake.look.textColor === el("code").value), "false true"); press(el("row-background")); press(tile(6)); });
  step(function () { check("the background", fake.look.background === el("code-background").innerText && fake.look.background !== "#1D252D", true); page("clips"); set("clips", "39"); });
  step(function () { check("Clips still works", words("warn"), "Saving this will clear 1 older clip now."); page("colors"); press(el("reset-colors")); });
  step(function () { check("Reset appearance", text(fake.look), text(usual())); check("in the window too", [el("code-background").innerText, el("code-highlight").innerText, el("auto").checked].join(" "), "#1D252D #F2B63C true"); check("not saved yet", count("save"), 0); check("clip settings stay", el("clips").value, "39"); press(el("row-highlight")); press(tile(5)); check("OK", close(true), false); check("saves it, even before the panel showed it", /"clips"|"mostClips":39.*"highlight":"#4A90E2"/.test(last("save")), true); });
}
if (MODE === "font") {
  step(function () { check("the fonts aren't read until they're needed", count("fonts"), 0); page("font"); });
  step(function () {
    var r = pick("div", "one"), on = onList()[0], g = r[0];
    check("Font", pages(), "font"); check("fits", outside(), "");
    check("open at the current one", on ? on.innerText + " " + (on.offsetTop >= el("fonts").scrollTop && on.offsetTop + on.offsetHeight <= el("fonts").scrollTop + el("fonts").clientHeight) : "none", "Segoe UI true");
    each(r, function (n) { if (n.innerText === "Georgia") g = n; }); check("each in its own font", g.currentStyle.fontFamily.replace(/["']/g, ""), "Georgia");
    check("the size", el("size").value, "10"); check("nothing changed", count("look"), 1);
    check("typing goes to the list", document.activeElement === el("jump"), true); check("the sidebar leaves a press to the page", kept(g), true);
    el("jump").value = "g";
  });
  step(function () { check("typing g", fake.look.font, "Gabriola"); el("jump").value = "geo"; });
  step(function () { check("typing geo", fake.look.font + " " + onList()[0].innerText, "Georgia Georgia"); });
  step(function () { });
  step(function () { check("a pause starts a new name", el("jump").value, ""); el("jump").value = "zzz"; });
  step(function () { check("no such font", fake.look.font, "Georgia"); arrow(40); });
  step(function () { check("the arrow keys", fake.look.font, "Impact"); arrow(35); });
  step(function () {
    var n = onList()[0]; check("the last one, a symbol font", fake.look.font, "Wingdings"); check("its name can be read, with a sample", n.innerText.replace(/\s+/g, " ") + " " + n.currentStyle.fontFamily.replace(/["']/g, "") + " " + n.getElementsByTagName("span")[0].currentStyle.fontFamily.replace(/["']/g, ""), "WingdingsAbc Segoe UI Wingdings");
    each(pick("div", "one"), function (x) { if (x.innerText === "Verdana") press(x); });
  });
  step(function () { check("a press picks one", fake.look.font + " " + onList().length + " " + (document.activeElement === el("jump")), "Verdana 1 true"); set("size", "1"); });
  step(function () { check("half a size waits", fake.look.fontSize, 10); set("size", "16"); });
  step(function () { check("the size on the panel", fake.look.fontSize, 16); set("size", "99"); });
  step(function () { check("too large waits too", fake.look.fontSize, 16); el("jump").focus(); });
  step(function () { check("and goes to the largest", el("size").value + " " + fake.look.fontSize, "20 20"); press(el("reset-font")); });
  step(function () { check("Reset appearance", text(fake.look), text(usual())); check("in the window too", el("size").value + " " + onList()[0].innerText, "10 Segoe UI"); close(true); });
  step(function () { check("saves it", /"font":"Segoe UI","fontSize":10/.test(last("save")), true); });
}
// How far along a slider is: its value in words, where the knob is, and how much of the line is blue.
function slider(id) { var s = el(id); return el(id + "-said").innerText + " " + Math.round((el(id + "-knob").offsetLeft + 4) / (s.offsetWidth - 1) * 100) + " " + Math.round(el(id + "-done").offsetWidth / (s.offsetWidth - 1) * 100); }
function ringed() { var r = []; each(pick("div", "chosen"), function (n) { r.push(n.id); }); return r.join(","); }
if (MODE === "wallpaper") {
  step(function () { check("the small pictures aren't made until they're needed", count("wallpapers"), 0); page("background"); });
  step(function () {
    check("Background", pages(), "background"); check("fits", outside(), "");
    check("what's set", [ringed(), el("fit").value, slider("dim"), slider("through"), el("over").checked].join(" "), "wall-waves fill 60% 60 60 0% 2 0 true");
    check("the pictures", count("wallpapers") + " " + (el("wall-dusk").getElementsByTagName("img")[0].src === PNG), "1 true"); check("None has the background color", color(el("wall-none")), "#1D252D");
    check("no own picture yet", el("wall-own").getElementsByTagName("img").length + " " + words("wall-own"), "0 +");
    each(["wall-dusk", "dim", "dim-knob", "through", "browse", "reset-background"], function (id) { check("the sidebar leaves a press to the page: " + id, kept(el(id)), true); });
    press(el("wall-dusk"));
  });
  step(function () { check("a press picks one", ringed() + " " + fake.look.wallpaper, "wall-dusk dusk"); el("fit").value = "tile"; at("dim", 0, 5); });
  step(function () { check("Fit, and Dim at its left end", fake.look.fit + " " + fake.look.dim + " " + slider("dim"), "tile 0 0% 2 0"); at("dim", el("dim").offsetWidth - 1, 5); });
  step(function () { check("and at its right end", fake.look.dim + " " + slider("dim"), "100 100% 98 100"); fake.mouse = "1000 500 1"; at("through", 0, 5); });
  step(function () { fake.mouse = 1000 + Math.round((el("through").offsetWidth - 1) * 0.56) + " 900 1"; });
  step(function () { check("Transparency can be dragged", fake.look.clear + " " + slider("through"), "50 50% 56 56"); fake.mouse = "5000 500 1"; });
  step(function () { check("never all the way to invisible", fake.look.clear + " " + slider("through"), "90 90% 99 100"); fake.mouse = "5000 500 0"; });
  step(function () { fake.mouse = "1000 500 0"; });
  step(function () { check("letting go ends it", fake.look.clear, 90); el("over").checked = false; });
  step(function () { check("the tick box", fake.look.solidOnHover, false); press(el("wall-own")); });
  step(function () { check("the plus opens Windows' picker", count("browse") + " " + fake.look.wallpaper, "1 dusk"); fake.picked = { number: 4, taken: false, message: "This picture can't be used" }; });
  step(function () { check("a bad picture", words("wall-note") + "|" + words("wall-head") + "|" + ringed(), "This picture can't be used.||wall-dusk"); check("fits", outside(), ""); press(el("browse")); });
  step(function () { check("trying again", count("browse"), 2); fake.own = true; fake.picked = { number: 5, taken: true, message: "" }; });
  step(function () {
    check("a good one is used at once", [fake.look.wallpaper, ringed(), words("wall-note"), words("wall-head")].join("|"), "own|wall-own||Wallpaper"); check("and shown", el("wall-own").getElementsByTagName("img").length, 1);
    press(el("wall-wood"));
  });
  step(function () { check("another one", fake.look.wallpaper, "wood"); press(el("wall-own")); });
  step(function () { check("the own picture can be picked again without the picker", fake.look.wallpaper + " " + count("browse"), "own 2"); press(el("browse")); fake.picked = { number: 6, taken: false, message: "" }; });
  step(function () { check("the picker closed without a picture", fake.look.wallpaper + " " + words("wall-note"), "own "); calls = []; press(el("browse")); fake.picked = { number: 7, taken: true, message: "" }; });
  step(function () { check("a second picture is asked about too", count("look"), 1); press(el("wall-none")); });
  step(function () { check("None", "[" + fake.look.wallpaper + "] " + ringed(), "[] wall-none"); check("Fit and Dim have nothing to do", el("fit").disabled + " " + el("dim").className, "true slide idle"); at("dim", 0, 5); });
  step(function () { check("so a press there does nothing", fake.look.dim, 100); fake.hard = true; press(el("wall-dusk")); });
  step(function () { check("hard to read", words("wall-note"), "Text may be hard to read. Try more Dim."); check("fits on its line", outside() + (el("wall-note").scrollWidth > el("wall-note").offsetWidth), "false"); fake.hard = false; press(el("reset-background")); });
  step(function () { check("Reset appearance", text(fake.look), text(usual())); check("in the window too", [ringed(), slider("dim"), slider("through"), el("over").checked, el("fit").value].join(" "), "wall-none 60% 60 60 0% 2 0 true fill"); press(el("wall-wood")); at("through", 100, 5); el("fit").value = "fit"; close(true); });
  step(function () { check("OK saves it, up to the last moment", /"wallpaper":"wood","fit":"fit","dim":60,"clear":\d+,"solidOnHover":true/.test(last("save")), true); });
}
if (MODE === "many") {
  step(function () { fake.many = 985; var t = new Date().getTime(); page("font"); t = new Date().getTime() - t; check("1,000 fonts open in " + t + " ms", t < 300, true); });
  step(function () {
    check("only the names in view are made", pick("div", "one").length < 30, true); check("still at the current one", onList()[0].innerText, "Segoe UI"); el("fonts").scrollTop = 0; });
  step(function () { check("others on scrolling", pick("div", "one")[0].innerText + " " + (pick("div", "one").length < 60), "Made up 1000 true"); });
}
function arrow(code) { var e = document.createEventObject(); e.keyCode = code; el("jump").fireEvent("onkeydown", e); }
