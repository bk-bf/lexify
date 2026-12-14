import QtQuick
import Quickshell
import Quickshell.Io
import qs.Services

QtObject {
    id: root

    property var pluginService: null
    property string pluginId: "lexify"
    property string trigger: ">def"
    property string binarySetting: ""

    readonly property var langCodes: ["fr", "ru", "de", "es", "it", "pt", "ja", "zh", "ko", "ar", "nl", "pl", "sv", "tr", "uk", "hi", "en"]
    readonly property string binary: binarySetting ? binarySetting.replace(/^~/, Quickshell.env("HOME")) : (Quickshell.env("HOME") + "/go/bin/lexify")

    property var cache: ({})
    property string wantedKey: ""
    property var wantedArgs: []
    property string runningKey: ""

    signal itemsChanged

    Component.onCompleted: {
        if (!pluginService)
            return;
        trigger = pluginService.loadPluginData(pluginId, "trigger", ">def");
        binarySetting = pluginService.loadPluginData(pluginId, "binary", "");
    }

    property Connections settingsWatch: Connections {
        target: root.pluginService
        function onPluginDataChanged(changedId) {
            if (changedId !== root.pluginId)
                return;
            root.trigger = root.pluginService.loadPluginData(root.pluginId, "trigger", ">def");
            root.binarySetting = root.pluginService.loadPluginData(root.pluginId, "binary", "");
        }
    }

    property Timer debounce: Timer {
        interval: 250
        onTriggered: root.startLookup()
    }

    property Process proc: Process {
        stdout: StdioCollector {
            id: out
        }
        stderr: StdioCollector {
            id: err
        }
        onExited: exitCode => {
            var key = root.runningKey;
            root.runningKey = "";
            if (key && exitCode === 0) {
                try {
                    root.cache[key] = JSON.parse(out.text);
                } catch (e) {
                    root.cache[key] = {
                        "error": "lexify returned unreadable output"
                    };
                }
            } else if (key && key === root.wantedKey) {
                root.cache[key] = {
                    "error": (err.text || ("lexify exited with " + exitCode)).trim().split("\n")[0]
                };
            }
            if (root.wantedKey && root.cache[root.wantedKey] === undefined)
                root.startLookup();
            else if (root.pluginService)
                root.pluginService.requestLauncherUpdate(root.pluginId);
        }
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

    function parseQuery(query) {
        var parts = (query || "").replace(/\s+/g, " ").trim().split(" ").filter(function (p) {
            return p.length > 0;
        });
        var langs = [];
        while (parts.length > 1 && langCodes.indexOf(parts[parts.length - 1].toLowerCase()) !== -1)
            langs.unshift(parts.pop().toLowerCase());
        return {
            word: parts.join(" "),
            langs: langs
        };
    }

    function info(name, comment, icon) {
        return {
            name: name,
            icon: "material:" + icon,
            comment: comment,
            action: "none:",
            categories: ["Lexify"],
            _preScored: 1000
        };
    }

    function row(index, name, comment, copyText) {
        return {
            id: "lexify_" + index,
            name: name,
            icon: "material:menu_book",
            comment: comment,
            action: "copy:" + copyText,
            categories: ["Lexify"],
            _preScored: 1000 - index
        };
    }

    function getItems(query) {
        var q = parseQuery(query);
        if (!q.word)
            return [info("Type a word", trigger + " word [lang]", "menu_book")];

        var key = q.word + "|" + q.langs.join(",");
        if (cache[key] !== undefined)
            return buildItems(q, cache[key]);

        if (wantedKey !== key) {
            wantedKey = key;
            wantedArgs = [q.word].concat(q.langs);
            debounce.restart();
        }
        return [info("Looking up " + q.word + "…", q.langs.length ? "→ " + q.langs.join(", ") : "", "hourglass_empty")];
    }

    function buildItems(q, data) {
        if (data.error)
            return [info(data.error, binary, "error_outline")];

        var items = [];
        var title = data.word + (data.resolved ? " → " + data.resolved : "");
        var translated = (data.translations || []).filter(function (t) {
            return t.word;
        });
        if (translated.length)
            title += " → " + translated.map(function (t) {
                return t.word;
            }).join(" · ");
        var syns = (data.synonyms || []).slice(0, 8).join(" · ");
        var headCopy = translated.length ? translated[0].word : (data.resolved || data.word);
        var headComment = [data.phonetic, syns].filter(function (s) {
            return s;
        }).join("  ");
        items.push(row(0, title, headComment, headCopy));

        var target = translated.length && translated[0].meanings && translated[0].meanings.length ? translated[0].meanings : data.meanings;
        (target || []).forEach(function (m) {
            (m.defs || []).forEach(function (d) {
                items.push(row(items.length, d.text, m.pos + (d.example ? " · " + d.example : ""), d.text));
            });
        });

        if (data.etymology)
            items.push(row(items.length, data.etymology, "etymology", data.etymology));

        if (items.length === 1 && (!data.meanings || data.meanings.length === 0) && !translated.length)
            return [info("No definition for " + data.word, "", "search_off")];
        return items;
    }

    function executeItem(item) {
        if (!item || !item.action)
            return;
        var colon = item.action.indexOf(":");
        if (colon === -1 || item.action.substring(0, colon) !== "copy")
            return;
        var text = item.action.substring(colon + 1);
        if (!text)
            return;
        Quickshell.execDetached(["wl-copy", "--", text]);
        if (typeof ToastService !== "undefined")
            ToastService.showInfo("Lexify", "Copied to clipboard");
    }

    function getPasteText(item) {
        if (!item || !item.action || item.action.indexOf("copy:") !== 0)
            return null;
        return item.action.substring(5);
    }
}
