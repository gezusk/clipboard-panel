// The settings window. The sidebar opens it from the wrench and draws OK and Cancel. Everything is checked, saved and
// carried out by the helper that's already running in the panel. Colors and the font show on the panel right away, and
// Cancel puts them back. Nothing else changes until OK.
//
// Same old page mode as main.js, so the same limits. The boxes are looked at several times a second instead of waiting
// for their events, because the sidebar doesn't pass on every one.
(function () {
  var LOOK_MS = 100, PAUSE_MS = 350, DRAG_MS = 30, NAME_MS = 1000;
  var BOXES = { days: { least: 1, most: 365 }, clips: { least: 10, most: 2000 }, images: { least: 10, most: 2000 }, size: { least: 8, most: 20 } };

  var helper = null, parse = null, timer = null, closed = false;
  var tried = "", changed = "", changedAt = 0; // the clip settings the yellow line is about, and the ones on screen
  var clears = 0;
  var holding = false; // the shortcut box has the cursor
  var page = "clips";
  // The look
  var KINDS = { background: "Background color", highlight: "Highlight color", textColor: "Text color" };
  var READY = { // ready-made colors
    background: ["#1D252D", "#000000", "#2B2B2B", "#1B2A41", "#3B1F4A", "#23402F", "#F6F1E6", "#F3F3F3"],
    highlight: ["#F2B63C", "#E8743B", "#D9534F", "#C75B9B", "#8E76DB", "#4A90E2", "#2BA58D", "#6BB04A"],
    textColor: ["#FFFFFF", "#D9E2EA", "#FFF3D6", "#BFE3FF", "#C9F2D0", "#000000", "#1B2A41", "#4A2B12"]
  };
  var style = null, usual = null;   // as they are in this window, and the starting ones
  var told = "";                    // the look the panel was last given
  var automatic = "#FFFFFF";        // what Automatic text is on this background
  var which = "background";         // the color that's being changed
  var mix = { h: 0, s: 0, v: 0 };   // that color as hue (0 to 360), strength and brightness (0 to 1)
  var tiles = [];
  var dragging = null;
  // The font list. Only the names in view are on the page.
  var ROW = 26;
  var fonts = null, made = {}, typedName = "", typedAt = 0;

  // Wallpaper and transparency
  var WALLS = ["none", "dusk", "waves", "wood", "own"], STEP = 5;
  // The sliders by id: what each one sets, and how far it goes. "clear" itself would find the Clear clips buttons, which have that name.
  var SLIDERS = { dim: { sets: "dim", most: 100 }, through: { sets: "clear", most: 90 } };
  var walls = null;                 // the small pictures, by name. "own" is there once the user has picked one.
  var pickedNumber = null, wallNote = "", hard = false;

  function el(id) { return document.getElementById(id); }
  function say(id, text) {
    if (el(id).innerText !== text) el(id).innerText = text;
    el(id).style.display = text ? "block" : "none";
  }

  // What a number box would be saved as. An empty one keeps its last number.
  function number(id) {
    var b = BOXES[id], n = parseInt(el(id).value, 10);
    return isNaN(n) ? b.last : Math.max(b.least, Math.min(b.most, n));
  }
  function settle(id) {
    BOXES[id].last = number(id);
    if (el(id).value !== String(BOXES[id].last)) el(id).value = BOXES[id].last;
  }
  function gray(id, off) {
    el(id).disabled = off;
    var name = (id === "keys" ? "box" : "box number") + (off ? " off" : "");
    if (el(id).className !== name) el(id).className = name;
  }

  function limits() { return '"clearDays":' + (el("never").checked ? 0 : number("days")) + ',"mostClips":' + number("clips") + ',"imageMb":' + number("images"); }
  function everything() {
    return "{" + limits() + ',"shortcutOn":' + (el("on").checked ? "true" : "false") + ',"shortcut":"' + el("keys").value.replace(/[\\"]/g, "\\$&") + '","style":' + styleText() + "}";
  }

  // Asks how many clips these limits would clear, and says so. Gives true when that's different from what was shown.
  function warn() {
    var now = limits(), before = clears;
    if (now === tried) return false;
    tried = now;
    clears = parse(helper.TrySettings("{" + now + "}")).clears || 0;
    say("warn", clears ? "Saving this will clear " + clears + (clears === 1 ? " older clip" : " older clips") + " now." : "");
    el("pins").style.display = clears ? "none" : "block";
    return clears > 0 && clears !== before;
  }

  function look() {
    try {
      for (var id in BOXES) {
        var v = el(id).value, digits = v.replace(/\D/g, "");
        if (digits !== v) el(id).value = digits;
        if (document.activeElement !== el(id)) settle(id);
      }
      takeLook();
      tell();
      if (page === "font") { jump(); drawFonts(); }
      if (page === "background") lookForPicture();
      gray("days", el("never").checked);
      gray("keys", !el("on").checked);
      hold(page === "clips" && el("on").checked && document.activeElement === el("keys"));
      var now = limits(), time = new Date().getTime();
      if (now !== changed) { changed = now; changedAt = time; }
      if (time - changedAt >= PAUSE_MS) warn();
    } catch (e) { }
  }

  // ---- The shortcut
  function hold(on) {
    if (on === holding) return;
    holding = on;
    helper.HoldShortcut(on);
    hint("");
  }
  function hint(wrong) {
    el("said").innerText = wrong || (holding ? "Press the new shortcut." : "Click the box to change it.");
    el("said").className = wrong ? "small wrong" : "small";
  }
  function onKeys(e) {
    var key = e.keyCode;
    if (key === 9 || key === 27) return; // Tab moves on, and Esc is the window's own
    e.returnValue = false;
    e.cancelBubble = true;
    try { e.keyCode = 0; } catch (x) { } // or F5 and others would still do what they do in a page
    if (key === 16 || key === 17 || key === 18 || !el("on").checked) return;
    hold(true);
    var r = parse(helper.CheckShortcut(key, !!e.ctrlKey, !!e.altKey, !!e.shiftKey));
    if (r.error) return;
    if (!r.message) el("keys").value = r.keys;
    hint(r.message ? r.message + "." : "");
  }

  // ---- Tabs
  function open(name) {
    page = name;
    for (var i = 0, all = ["clips", "colors", "font", "background"]; i < all.length; i++) {
      el(all[i] + "-page").style.display = all[i] === name ? "block" : "none";
      el("to-" + all[i]).className = all[i] === name ? "on" : "";
    }
    if (name === "font") openFonts();
    if (name === "background") openWalls();
  }

  // ---- Colors
  function quote(s) { return '"' + String(s).replace(/[\\"]/g, "\\$&") + '"'; }
  function styleText() {
    var parts = [];
    for (var k in style) parts.push(quote(k) + ":" + (typeof style[k] === "string" ? quote(style[k]) : style[k]));
    return "{" + parts.join(",") + "}";
  }
  function copy(from) { var to = {}; for (var k in from) to[k] = from[k]; return to; }
  function colorOf(kind) { return kind === "textColor" ? style.textColor || automatic : style[kind]; }

  // Takes what was typed or ticked. The sidebar doesn't pass on every event, so the boxes are looked at instead.
  function takeLook() {
    var auto = el("auto").checked, code = el("code");
    if (auto && style.textColor) { style.textColor = ""; showColors(); }
    if (!auto && !style.textColor) { style.textColor = automatic; change("textColor"); }
    if (document.activeElement !== code) { if (code.value !== colorOf(which)) code.value = colorOf(which); }
    else {
      var m = /^#?([0-9a-f]{6})$/i.exec(code.value);
      if (m && "#" + m[1].toUpperCase() !== colorOf(which)) {
        style[which] = "#" + m[1].toUpperCase();
        mix = mixOf(style[which], mix);
        showColors(true);
      }
    }
    // While a size is being typed, one outside the limits waits.
    var n = parseInt(el("size").value, 10);
    if (n >= BOXES.size.least && n <= BOXES.size.most) style.fontSize = n;
    style.fit = el("fit").value;
    style.solidOnHover = el("over").checked;
  }

  // Shows the look on the panel, and learns what Automatic is and whether the text is hard to read.
  // It's called 10 times a second, so dragging never asks for more than that, and the last color always gets there.
  function tell() {
    var now = styleText();
    if (now === told) return;
    told = now;
    var r = parse(helper.TryLook('{"style":' + now + "}"));
    if (r.error) return;
    automatic = r.text.toUpperCase();
    el("hard").style.display = r.hard ? "block" : "none";
    el("which").style.display = r.hard ? "none" : "block";
    hard = r.hard;
    showWalls();
    showColors(document.activeElement === el("code"));
  }

  function change(kind) {
    which = kind;
    mix = mixOf(colorOf(kind), mix);
    showColors();
  }
  function take(color) {
    style[which] = color;
    showColors();
  }
  function showColors(typing) {
    for (var kind in KINDS) {
      el("now-" + kind).style.backgroundColor = colorOf(kind);
      if (kind !== "textColor") el("code-" + kind).innerText = colorOf(kind);
      el("row-" + kind).className = kind === which ? "row picked" : "row";
    }
    el("auto").checked = !style.textColor;
    el("which").innerText = KINDS[which];
    if (!typing) el("code").value = colorOf(which);
    el("square").style.backgroundColor = colorFrom({ h: mix.h, s: 1, v: 1 });
    el("ring").style.left = Math.round(mix.s * 225) - 6 + "px";
    el("ring").style.top = Math.round((1 - mix.v) * 117) - 6 + "px";
    el("hueAt").style.top = Math.round(mix.h / 360 * 117) - 2 + "px";
    for (var i = 0; i < tiles.length; i++) tiles[i].style.backgroundColor = READY[which][i];
  }

  function colorFrom(c) {
    function part(n) {
      var k = (n + c.h / 60) % 6, x = c.v * (1 - c.s * Math.max(0, Math.min(1, k, 4 - k)));
      return ("0" + Math.round(x * 255).toString(16)).slice(-2);
    }
    return ("#" + part(5) + part(3) + part(1)).toUpperCase();
  }
  // Gray has no hue and black has no strength, so those stay as they were, and the marks don't jump.
  function mixOf(color, was) {
    var r = parseInt(color.substr(1, 2), 16) / 255, g = parseInt(color.substr(3, 2), 16) / 255, b = parseInt(color.substr(5, 2), 16) / 255;
    var v = Math.max(r, g, b), d = v - Math.min(r, g, b), h = was.h;
    if (d) h = 60 * (v === r ? (g - b) / d + (g < b ? 6 : 0) : v === g ? (b - r) / d + 2 : (r - g) / d + 4);
    return { h: h, s: v ? d / v : was.s, v: v };
  }

  // Follows the mouse from a press until the button is let go. The helper says where the mouse is, because the page doesn't
  // hear of it outside the window, and may never hear the release.
  function follow(node, e, move) {
    var body = document.body.getBoundingClientRect(), box = node.getBoundingClientRect();
    var x = e.clientX - (box.left - body.left), y = e.clientY - (box.top - body.top), from = helper.Mouse().split(" ");
    function step() {
      try {
        var now = helper.Mouse().split(" ");
        move(limit(x + +now[0] - from[0], node.offsetWidth - 1), limit(y + +now[1] - from[1], node.offsetHeight - 1));
        if (now[2] !== "1") letGo();
      } catch (ex) { letGo(); }
    }
    letGo();
    dragging = setInterval(step, DRAG_MS);
    move(limit(x, node.offsetWidth - 1), limit(y, node.offsetHeight - 1));
  }
  function letGo() { if (dragging) clearInterval(dragging); dragging = null; }
  function limit(n, most) { return Math.max(0, Math.min(most, n)); }

  // The sidebar moves a window with the mouse unless what's pressed, or something around it, has an onmousedown property.
  function onPress(id, action) {
    el(id).onmousedown = function () {
      var e = window.event;
      if (e.button !== 1) return;
      e.returnValue = false;
      e.cancelBubble = true;
      if (document.activeElement && document.activeElement.tagName === "INPUT") document.body.setActive(); // the box that was being typed in is done
      try { action(e); } catch (x) { }
    };
  }
  function near(node, attribute) {
    for (; node && node.getAttribute; node = node.parentNode) if (node.getAttribute(attribute)) return node.getAttribute(attribute);
    return null;
  }
  function reset() {
    style = copy(usual);
    el("size").value = BOXES.size.last = style.fontSize;
    change(which);
    if (fonts) showFont(at(style.font));
    wallNote = "";
    showBoxes();
    showWalls();
  }

  function wire() {
    for (var i = 0; i < 8; i++) {
      var t = document.createElement("div");
      t.className = "tile";
      t.style.left = i * 34 + "px";
      t.setAttribute("data-tile", String(i));
      el("tiles").appendChild(t);
      tiles.push(t);
    }
    onPress("tabs", function (e) { var id = e.srcElement.id; if (id.indexOf("to-") === 0) open(id.substr(3)); });
    onPress("rows", function (e) {
      var kind = near(e.srcElement, "data-color");
      if (kind) change(kind);
    });
    el("automatic").onmousedown = function () { window.event.cancelBubble = true; }; // the tick box does its own work
    onPress("square", function (e) {
      follow(el("square"), e, function (x, y) { mix = { h: mix.h, s: x / 225, v: 1 - y / 117 }; take(colorFrom(mix)); });
    });
    onPress("hue", function (e) {
      follow(el("hue"), e, function (x, y) { mix = { h: y / 117 * 360, s: mix.s, v: mix.v }; take(colorFrom(mix)); });
    });
    onPress("tiles", function (e) {
      var n = near(e.srcElement, "data-tile");
      if (n !== null) { mix = mixOf(READY[which][n], mix); take(READY[which][n]); }
    });
    onPress("reset-colors", reset);
    onPress("reset-font", reset);
    onPress("reset-background", reset);
    onPress("walls", function (e) {
      var name = near(e.srcElement, "data-wall"), browse = e.srcElement.id === "browse";
      if (!name && !browse) return;
      wallNote = "";
      if (browse || (name === "own" && !walls.own)) helper.PickWallpaper();
      else style.wallpaper = name === "none" ? "" : name;
      showWalls();
    });
    slide("dim");
    slide("through");
    onPress("fonts", function (e) {
      var n = near(e.srcElement, "data-font");
      if (n !== null) pickFont(+n);
      typing();
    });
    el("jump").attachEvent("onkeydown", onListKey);
    document.attachEvent("ondragstart", function (e) { e.returnValue = false; });
  }

  // ---- Wallpaper and transparency
  function openWalls() {
    if (!walls) takeWalls();
    if (pickedNumber === null) pickedNumber = parse(helper.PickedWallpaper()).number;
    showWalls();
  }
  function takeWalls() {
    walls = parse(helper.Wallpapers());
    for (var i = 0; i < WALLS.length; i++) {
      var node = el("wall-" + WALLS[i]), address = walls[WALLS[i]];
      if (!address) continue;
      node.innerText = "";
      var img = document.createElement("img");
      img.width = 84;
      img.height = 46;
      img.src = address;
      node.appendChild(img);
    }
  }
  // Windows' own picker is open for as long as the user likes. The helper says when it has closed, and with what.
  function lookForPicture() {
    var p = parse(helper.PickedWallpaper());
    if (p.number === pickedNumber) return;
    pickedNumber = p.number;
    wallNote = p.message ? p.message + "." : "";
    if (p.taken) {
      takeWalls();
      style.wallpaper = "own";
      told = ""; // it can be another picture with the same name
    }
    showWalls();
  }
  function showWalls() {
    if (page !== "background") return;
    var on = style.wallpaper || "none", note = wallNote || (hard ? "Text may be hard to read." + (style.wallpaper ? " Try more Dim." : "") : "");
    for (var i = 0; i < WALLS.length; i++) el("wall-" + WALLS[i]).className = WALLS[i] === on ? "wall chosen" : "wall";
    el("wall-none").style.backgroundColor = style.background;
    el("fit").disabled = !style.wallpaper;
    el("dim").className = style.wallpaper ? "slide" : "slide idle";
    say("wall-note", note);
    el("wall-head").style.display = note ? "none" : "block";
    showSlider("dim");
    showSlider("through");
  }
  function showBoxes() {
    el("fit").value = style.fit;
    el("over").checked = style.solidOnHover;
  }
  function slide(id) {
    onPress(id, function (e) {
      if (el(id).className !== "slide") return;
      follow(el(id), e, function (x) {
        style[SLIDERS[id].sets] = Math.round(x / (el(id).offsetWidth - 1) * SLIDERS[id].most / STEP) * STEP;
        showSlider(id);
      });
    });
  }
  function showSlider(id) {
    var now = style[SLIDERS[id].sets], at = Math.round(now / SLIDERS[id].most * (el(id).offsetWidth - 1));
    el(id + "-done").style.width = at + "px";
    el(id + "-knob").style.left = limit(at - 4, el(id).offsetWidth - 8) + "px";
    el(id + "-said").innerText = now + "%";
  }

  // ---- The font list
  function openFonts() {
    if (!fonts) {
      fonts = parse(helper.Fonts()).fonts || [];
      el("names").style.height = fonts.length * ROW + "px";
    }
    showFont(at(style.font));
    typing();
  }
  function at(name) { // the font's place in the list
    var usualAt = 0;
    for (var i = 0; i < fonts.length; i++) {
      if (fonts[i][0].toLowerCase() === name.toLowerCase()) return i;
      if (fonts[i][0] === usual.font) usualAt = i; // what the panel uses when a font isn't there any more
    }
    return usualAt;
  }
  function typing() { setTimeout(function () { try { if (page === "font") el("jump").focus(); } catch (e) { } }, 0); }
  function pickFont(n) {
    if (!fonts[n]) return;
    style.font = fonts[n][0];
    showFont(n);
  }
  // Scrolls only as far as it has to.
  function showFont(n) {
    var list = el("fonts"), top = n * ROW, high = list.clientHeight;
    if (top < list.scrollTop || top + ROW > list.scrollTop + high) list.scrollTop = Math.max(0, top - Math.round((high - ROW) / 2));
    drawFonts();
  }
  function drawFonts() {
    var list = el("fonts"), first = Math.floor(list.scrollTop / ROW), last = Math.min(fonts.length - 1, first + Math.ceil(list.clientHeight / ROW)), on = at(style.font), i;
    for (i in made) if (i < first || i > last) { el("names").removeChild(made[i]); delete made[i]; }
    for (i = first; i <= last; i++) {
      if (!made[i]) made[i] = nameRow(i);
      made[i].className = i === on ? "one picked" : "one";
    }
  }
  function nameRow(i) {
    var n = document.createElement("div"), symbols = fonts[i][1], face = '"' + fonts[i][0].replace(/"/g, "") + '"';
    n.style.top = i * ROW + "px";
    n.setAttribute("data-font", String(i));
    n.innerText = fonts[i][0];
    if (symbols) { // its own name couldn't be read in it
      var sample = document.createElement("span");
      sample.innerText = "Abc";
      sample.style.fontFamily = face;
      n.appendChild(sample);
    } else n.style.fontFamily = face;
    el("names").appendChild(n);
    return n;
  }
  // Goes to the first name that starts with what was typed. After a pause, typing starts a new name.
  function jump() {
    var v = el("jump").value.replace(/^\s+/, "").toLowerCase(), time = new Date().getTime();
    if (v !== typedName) {
      typedName = v;
      typedAt = time;
      for (var i = 0; v && i < fonts.length; i++) if (fonts[i][0].toLowerCase().indexOf(v) === 0) { pickFont(i); return; }
    } else if (v && time - typedAt >= NAME_MS) el("jump").value = typedName = "";
  }
  function onListKey(e) {
    var by = { 38: -1, 40: 1, 33: -7, 34: 7, 36: -fonts.length, 35: fonts.length }[e.keyCode];
    if (!by) return;
    e.returnValue = false;
    e.cancelBubble = true;
    pickFont(limit(at(style.font) + by, fonts.length - 1));
  }

  // ---- Closing
  function onClosing(e) {
    if (e.closeAction !== e.Action.commit) { cancel(); return; }
    // OK was pressed before the yellow line could show, so the window stays open for it to be read.
    if (warn()) { e.cancel = true; return; }
    closed = true;
    stop();
    settle("size");
    takeLook();
    helper.SaveSettings(everything());
  }
  function cancel() {
    if (closed) return;
    closed = true;
    stop();
    try { helper.CancelSettings(); } catch (e) { }
  }
  function stop() { letGo(); if (timer) clearInterval(timer); timer = null; }

  window.onload = function () {
    try {
      var panel = System.Gadget.document.parentWindow.clipboardPanel;
      helper = panel.helper;
      parse = panel.parse;
      var now = parse(helper.ReadSettings());
      if (now.error) throw new Error(now.error);
      el(now.clearDays ? "after" : "never").checked = true;
      el("days").value = now.clearDays || 30;
      el("clips").value = now.mostClips;
      el("images").value = now.imageMb;
      el("on").checked = now.shortcutOn;
      el("keys").value = now.shortcut;
      for (var id in BOXES) { BOXES[id].last = +el(id).value; }
      say("note", now.message);
      if (now.message) el("clips-page").className = "page short";
      style = now.style;
      usual = now.usual;
      el("size").value = BOXES.size.last = style.fontSize;
      showBoxes();
      wire();
      change("background");
      tell();
      changed = limits();
      if (!now.message) tried = changed; // what's saved already counts, so there's nothing to warn about
      hint("");
      el("keys").attachEvent("onkeydown", onKeys);
      System.Gadget.onSettingsClosing = onClosing;
      timer = setInterval(look, LOOK_MS);
    } catch (e) {
      closed = true;
      el("all").style.display = "none";
      say("problem", "Settings can't be opened. Close the panel and add it again.");
    }
  };
  window.onunload = cancel;
})();
