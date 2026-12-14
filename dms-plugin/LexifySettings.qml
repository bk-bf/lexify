import QtQuick
import qs.Common
import qs.Widgets
import qs.Modules.Plugins

PluginSettings {
    id: root
    pluginId: "lexify"

    StringSetting {
        settingKey: "trigger"
        label: "Trigger"
        placeholder: ">def"
        defaultValue: ">def"
    }

    StringSetting {
        settingKey: "binary"
        label: "lexify binary"
        placeholder: "~/go/bin/lexify"
        defaultValue: ""
    }
}
