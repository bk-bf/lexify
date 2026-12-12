import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons

Item {
  id: root

  property var pluginApi: null
  property var launcher: null
  property string name: "Lexify"

  readonly property bool hasPreview: true
  readonly property string previewComponentPath: Qt.resolvedUrl("DefinitionPreview.qml")

  readonly property var langCodes: ["fr", "ru", "de", "es", "it", "pt", "ja", "zh", "ko", "ar", "nl", "pl", "sv", "tr", "uk", "hi", "en"]
  readonly property string binary: (pluginApi?.pluginSettings?.binary || "") || (Quickshell.env("HOME") + "/go/bin/lexify")

  property var cache: ({})
  property string wantedKey: ""
  property var wantedArgs: []
  property string runningKey: ""
  property string failure: ""

  function handleCommand(searchText) {
    return searchText.startsWith(">def");
  }

  function commands() {
    return [{
      "name": ">def",
      "description": "Look up a word",
      "icon": "book",
      "isTablerIcon": true,
      "onActivate": function () { launcher.setSearchText(">def "); }
    }];
  }

  function parseQuery(searchText) {
    var parts = searchText.replace(/\s+/g, " ").trim().split(" ").slice(1);
    var langs = [];
    while (parts.length > 1 && langCodes.indexOf(parts[parts.length - 1].toLowerCase()) !== -1)
      langs.unshift(parts.pop().toLowerCase());
    return { word: parts.join(" "), langs: langs };
  }

  function getResults(searchText) {
    var q = parseQuery(searchText);
    if (!q.word)
      return [{ "name": "Type a word", "description": ">def word [lang]", "icon": "book", "isTablerIcon": true }];

    var key = q.word + "|" + q.langs.join(",");
    if (cache[key] !== undefined)
      return buildResults(q, cache[key]);

    wantedKey = key;
    wantedArgs = [q.word].concat(q.langs);
    debounce.restart();
    return [{ "name": "Looking up " + q.word + "…", "description": q.langs.length ? "→ " + q.langs.join(", ") : "", "icon": "book", "isTablerIcon": true }];
  }

  function row(name, description, preview, copyText) {
    return {
      "name": name,
      "description": description,
      "preview": preview,
      "icon": "book",
      "isTablerIcon": true,
      "onActivate": function () {
        Quickshell.execDetached(["wl-copy", "--", copyText]);
        launcher.close();
      }
    };
  }

  function senseRows(meanings, results) {
    for (var i = 0; i < meanings.length; i++) {
      var m = meanings[i];
      for (var j = 0; j < m.defs.length; j++) {
        var d = m.defs[j];
        var preview = m.pos + "\n\n" + d.text;
        if (d.example)
          preview += "\n\n“" + d.example + "”";
        if (m.synonyms && m.synonyms.length)
          preview += "\n\n" + m.synonyms.join(" · ");
        results.push(row(d.text, m.pos + (d.example ? " · " + d.example : ""), preview, d.text));
      }
    }
  }

  function buildResults(q, data) {
    if (data.error)
      return [{ "name": data.error, "description": binary, "icon": "alert-triangle", "isTablerIcon": true }];

    var results = [];
    var title = data.word + (data.resolved ? " → " + data.resolved : "");
    var translated = (data.translations || []).filter(function (t) { return t.word; });
    if (translated.length)
      title += " → " + translated.map(function (t) { return t.word; }).join(" · ");
    var syns = (data.synonyms || []).slice(0, 8).join(" · ");
    var headPreview = title + (data.phonetic ? "\n" + data.phonetic : "") + (syns ? "\n\n" + syns : "") + (data.etymology ? "\n\n" + data.etymology : "");
    var headCopy = translated.length ? translated[0].word : (data.resolved || data.word);
    results.push(row(title, [data.phonetic, syns].filter(function (s) { return s; }).join("  "), headPreview, headCopy));

    var target = translated.length && translated[0].meanings && translated[0].meanings.length ? translated[0].meanings : data.meanings;
    senseRows(target || [], results);

    if (results.length === 1 && (!data.meanings || data.meanings.length === 0) && !translated.length)
      return [{ "name": "No definition for " + data.word, "description": "", "icon": "book-off", "isTablerIcon": true }];
    return results;
  }

  function refresh() {
    if (launcher)
      launcher.updateResults();
  }

  Timer {
    id: debounce
    interval: 250
    onTriggered: root.startLookup()
  }

  function startLookup() {
    if (!wantedKey || cache[wantedKey] !== undefined)
      return;
    if (proc.running) {
      proc.running = false;
      return;
    }
    runningKey = wantedKey;
    proc.command = [binary].concat(wantedArgs).concat(["--json"]);
    proc.running = true;
  }

  Process {
    id: proc
    stdout: StdioCollector {
      id: out
    }
    stderr: StdioCollector {
      id: err
    }
    onExited: function (exitCode) {
      var key = root.runningKey;
      root.runningKey = "";
      if (key && exitCode === 0) {
        try {
          root.cache[key] = JSON.parse(out.text);
        } catch (e) {
          root.cache[key] = { "error": "lexify returned unreadable output" };
        }
      } else if (key && exitCode !== 0 && key === root.wantedKey) {
        root.cache[key] = { "error": (err.text || "lexify exited with " + exitCode).trim().split("\n")[0] };
      }
      if (root.wantedKey && root.cache[root.wantedKey] === undefined)
        root.startLookup();
      else
        root.refresh();
    }
  }
}
