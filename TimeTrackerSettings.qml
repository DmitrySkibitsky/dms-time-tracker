pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import qs.Modules.Plugins
import qs.Modules.Settings.Widgets
import "lib/tracker.mjs" as Tracker
import "ui"

// Settings → Plugins → Time Tracker, built from the same cards and rows as DMS's own settings
// pages. Provider fields are rendered from the provider's descriptor, so a new provider needs no
// changes here.
PluginSettings {
    id: root

    pluginId: "timeTracker"

    // All saved values; refreshed whenever the plugin data changes.
    property var saved: ({})
    readonly property var accountList: Tracker.accounts(saved)
    // Everything in "Accounts" and "Tracking" edits the active account.
    readonly property var account: Tracker.activeAccount(saved)
    readonly property string providerId: account.provider
    readonly property var provider: Tracker.findProvider(providerId)
    readonly property var service: {
        const vars = PluginService.globalVars[root.pluginId];
        return vars && vars.service ? vars.service : null;
    }
    readonly property var trackerState: service ? service.snapshot : null
    readonly property bool ready: !!service && service.ready
    readonly property string status: service ? service.status : "off"
    readonly property var defaultTasks: account.defaultProjectId && trackerState && trackerState.tasks[account.defaultProjectId] ? trackerState.tasks[account.defaultProjectId] : []

    function refreshData() {
        root.saved = SettingsData.getPluginSettingsForPlugin(root.pluginId) || {};
    }

    function save(key, value) {
        root.saveValue(key, value);
        refreshData();
    }

    // A plain plugin setting, as stored by the daemon and the widget.
    function setting(key, defaultValue) {
        const value = root.saved[key];
        return value === undefined || value === null ? defaultValue : value;
    }

    function patchAccount(patch) {
        save("accounts", Tracker.updateActiveAccount(root.saved, patch));
    }

    function addAccount() {
        const result = Tracker.addAccount(root.saved, root.providerId, Date.now());
        save("accounts", result.accounts);
        save("activeAccount", result.id);
    }

    function deleteActiveAccount() {
        const result = Tracker.deleteAccount(root.saved, root.account.id);
        save("accounts", result.accounts);
        save("activeAccount", result.activeId);
    }

    function statusText() {
        if (!root.service)
            return I18n.trFor("timeTracker", "Enable the plugin to connect.");
        // The snapshot can lag the status for a moment (e.g. while the plugin reloads).
        const snapshot = root.trackerState;
        const user = snapshot ? snapshot.user : null;
        switch (root.status) {
        case "ready":
            return user ? I18n.trFor("timeTracker", "Connected as %1").arg(user.name + (user.email ? " <" + user.email + ">" : "")) : I18n.trFor("timeTracker", "Connecting…");
        case "loading":
            return I18n.trFor("timeTracker", "Connecting…");
        case "error":
            return strings.error(snapshot ? snapshot.errorKind : "", snapshot ? snapshot.error : "");
        default:
            return I18n.trFor("timeTracker", "Fill in the required fields to connect.");
        }
    }

    // DMS puts a plugin's settings into one padded row of its own "Settings" card, so cards of
    // ours would sit inside a single white slot and run together. While this page is shown, that
    // slot is made transparent and unpadded and the card's title hidden, so the cards below sit on
    // the page like those of DMS's own pages. Restored when the page goes away.
    property var hostGroup: null
    property var hostCard: null
    property var hostDefaults: null

    // The nearest ancestor of `item` that DMS marks with `flag`; untyped, as DMS's types are not
    // visible to the plugin.
    function ancestorWith(item, flag) {
        for (let p = item; p; p = p.parent) {
            if (p[flag] === true)
                return p;
        }
        return null;
    }

    function adoptHost() {
        const group = root.ancestorWith(root.parent, "isSettingsGroup");
        if (!group || group === root.hostGroup)
            return;
        const card = root.ancestorWith(group.parent, "isSettingsCard");
        root.hostDefaults = {
            slotColor: group.slotColor,
            paddingH: group.customPaddingH,
            paddingV: group.customPaddingV,
            title: card ? card.title : ""
        };
        group.slotColor = "transparent";
        group.customPaddingH = 0;
        group.customPaddingV = 0;
        if (card)
            card.title = "";
        root.hostGroup = group;
        root.hostCard = card;
    }

    function releaseHost() {
        if (!root.hostGroup)
            return;
        root.hostGroup.slotColor = root.hostDefaults.slotColor;
        root.hostGroup.customPaddingH = root.hostDefaults.paddingH;
        root.hostGroup.customPaddingV = root.hostDefaults.paddingV;
        if (root.hostCard)
            root.hostCard.title = root.hostDefaults.title;
        root.hostGroup = null;
        root.hostCard = null;
    }

    onParentChanged: Qt.callLater(root.adoptHost)
    Component.onDestruction: releaseHost()

    Component.onCompleted: {
        refreshData();
        Qt.callLater(root.adoptHost);
    }

    Connections {
        target: root.pluginService
        function onPluginDataChanged(changedPluginId) {
            if (changedPluginId === root.pluginId)
                root.refreshData();
        }
    }

    // The default-task list needs the default project's tasks; the store caches them.
    function loadDefaultTasks() {
        if (ready && account.defaultProjectId)
            service.loadTasks(account.defaultProjectId);
    }

    onReadyChanged: loadDefaultTasks()
    onSavedChanged: loadDefaultTasks()

    Texts {
        id: strings
    }

    // ── Accounts ─────────────────────────────────────────────────────────────

    SettingsCard {
        width: parent.width
        title: I18n.trFor("timeTracker", "Accounts")

        SettingsDropdownRow {
            text: I18n.trFor("timeTracker", "Active account")
            description: I18n.trFor("timeTracker", "Also switchable from the popout header")
            options: root.accountList.map(a => a.name)
            optionValues: root.accountList.map(a => a.id)
            currentValue: root.account.id
            onValueChanged: value => {
                if (value && value !== root.account.id)
                    root.save("activeAccount", value);
            }

            DActionButton {
                anchors.verticalCenter: parent.verticalCenter
                iconName: "person_add"
                iconSize: Theme.iconSize
                tooltipText: I18n.trFor("timeTracker", "Add account")
                onClicked: root.addAccount()
            }

            SettingsDeleteButton {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.accountList.length > 1
                iconSize: Theme.iconSize
                tooltipText: confirming ? I18n.trFor("timeTracker", "Click again to delete this account") : I18n.trFor("timeTracker", "Delete account")
                onDeleteRequested: root.deleteActiveAccount()
            }
        }

        SettingsTextFieldRow {
            id: nameRow

            readonly property bool editing: activeItem !== null && _contains(activeItem)

            text: I18n.trFor("timeTracker", "Account name")
            placeholderText: I18n.trFor("timeTracker", "e.g. Work")
            // Follows the active account, but not while being typed into.
            Binding on value {
                value: root.account.name
                when: !nameRow.editing
            }
            onEditingFinished: text => {
                const name = text.trim();
                if (name && name !== root.account.name)
                    root.patchAccount({
                        name: name
                    });
            }
        }

        SettingsDropdownRow {
            text: I18n.trFor("timeTracker", "Service")
            description: I18n.trFor("timeTracker", "Time tracking service to connect to")
            options: Tracker.providers.map(p => p.name)
            optionValues: Tracker.providers.map(p => p.id)
            currentValue: root.providerId
            onValueChanged: value => {
                if (value && value !== root.providerId)
                    root.patchAccount({
                        provider: value
                    });
            }
        }

        Repeater {
            model: root.provider ? root.provider.settings : []

            delegate: SettingsTextFieldRow {
                id: fieldRow

                required property var modelData
                readonly property string storedValue: root.account.settings[fieldRow.modelData.key] || ""
                readonly property bool editing: activeItem !== null && _contains(activeItem)

                // Field labels come from the provider descriptor and are looked up in the plugin
                // catalog (see translations/).
                text: I18n.trFor("timeTracker", fieldRow.modelData.label) + (fieldRow.modelData.required ? " *" : "")
                description: fieldRow.modelData.description !== "" ? I18n.trFor("timeTracker", fieldRow.modelData.description) : ""
                placeholderText: fieldRow.modelData.placeholder
                echoMode: fieldRow.modelData.kind === "secret" ? TextInput.Password : TextInput.Normal
                showPasswordToggle: fieldRow.modelData.kind === "secret"
                Binding on value {
                    value: fieldRow.storedValue
                    when: !fieldRow.editing
                }
                onEditingFinished: text => {
                    const value = text.trim();
                    if (value === fieldRow.storedValue)
                        return;
                    const settings = {};
                    settings[fieldRow.modelData.key] = value;
                    root.patchAccount({
                        settings: settings
                    });
                }
            }
        }

        SettingsRow {
            iconName: !root.service ? "power_off" : root.ready ? "check_circle" : root.status === "error" ? "error" : root.status === "loading" ? "sync" : "key"
            iconColor: root.ready ? Theme.primary : root.status === "error" ? Theme.error : Theme.surfaceVariantText
            title: root.statusText()

            DButton {
                anchors.verticalCenter: parent.verticalCenter
                visible: !!root.service && root.status !== "unconfigured"
                text: I18n.trFor("timeTracker", "Reconnect")
                variant: "tonal"
                onClicked: root.service.reload()
            }
        }
    }

    // ── Tracking defaults ────────────────────────────────────────────────────

    SettingsCard {
        width: parent.width
        title: I18n.trFor("timeTracker", "Tracking")

        SettingsRow {
            visible: !root.ready
            iconName: "info"
            iconColor: Theme.surfaceVariantText
            subtitle: I18n.trFor("timeTracker", "Connect first to choose a workspace and a default project.")
        }

        SettingsDropdownRow {
            visible: root.ready && root.trackerState.capabilities.workspaces
            text: I18n.trFor("timeTracker", "Workspace")
            description: I18n.trFor("timeTracker", "Where entries are tracked")
            options: root.trackerState ? root.trackerState.workspaces.map(w => w.name) : []
            optionValues: root.trackerState ? root.trackerState.workspaces.map(w => w.id) : []
            currentValue: root.trackerState ? root.trackerState.workspaceId : ""
            onValueChanged: value => {
                if (value && value !== root.trackerState.workspaceId)
                    // Projects belong to a workspace; drop defaults from the old one.
                    root.patchAccount({
                        workspaceId: value,
                        defaultProjectId: "",
                        defaultTaskId: ""
                    });
            }
        }

        SettingsDropdownRow {
            readonly property var opts: Tracker.projectOptions(root.trackerState ? root.trackerState.projects : [], strings.noProject())

            visible: root.ready && root.trackerState.capabilities.projects
            text: I18n.trFor("timeTracker", "Default project")
            description: I18n.trFor("timeTracker", "Preselected for new timers and quick starts (right click on the bar, IPC)")
            enableFuzzySearch: true
            options: opts.labels
            optionValues: opts.values
            emptyText: strings.noProject()
            currentValue: root.account.defaultProjectId
            onValueChanged: value => {
                if (value === root.account.defaultProjectId)
                    return;
                root.patchAccount({
                    defaultProjectId: value,
                    defaultTaskId: ""
                });
                if (value && root.service)
                    root.service.loadTasks(value);
            }
        }

        SettingsDropdownRow {
            readonly property var opts: Tracker.taskOptions(root.defaultTasks, strings.noTask())

            visible: root.ready && root.trackerState.capabilities.tasks && root.defaultTasks.length > 0
            text: I18n.trFor("timeTracker", "Default task")
            enableFuzzySearch: true
            options: opts.labels
            optionValues: opts.values
            currentValue: root.account.defaultTaskId
            onValueChanged: value => {
                if (value !== root.account.defaultTaskId)
                    root.patchAccount({
                        defaultTaskId: value
                    });
            }
        }

        SettingsToggleRow {
            text: I18n.trFor("timeTracker", "Billable by default")
            description: I18n.trFor("timeTracker", "New timers and entries start as billable. Also remembered when you switch it on the timer.")
            checked: root.account.defaultBillable
            onToggled: checked => root.patchAccount({
                    defaultBillable: checked
                })
        }

        SettingsDropdownRow {
            text: I18n.trFor("timeTracker", "Keep projects and tags")
            description: I18n.trFor("timeTracker", "How long this account's projects, tags and tasks are reused, also across shell restarts. A longer time saves requests on plans with a low API limit, e.g. Clockify Free.")
            options: [I18n.trFor("timeTracker", "15 minutes"), I18n.trFor("timeTracker", "1 hour"), I18n.trFor("timeTracker", "1 day"), I18n.trFor("timeTracker", "1 week")]
            optionValues: ["15", "60", "1440", "10080"]
            currentValue: String(root.account.catalogueCacheMinutes)
            onValueChanged: value => {
                if (value && Number(value) !== root.account.catalogueCacheMinutes)
                    root.patchAccount({
                        catalogueCacheMinutes: Number(value)
                    });
            }
        }

        SettingsRow {
            subtitle: I18n.trFor("timeTracker", "Fetch this account's projects, tags and tasks again, e.g. after adding a project.")

            DButton {
                anchors.verticalCenter: parent.verticalCenter
                enabled: !!root.service && root.status !== "unconfigured"
                text: I18n.trFor("timeTracker", "Clear cache")
                variant: "tonal"
                onClicked: root.service.clearCache()
            }
        }

        SettingsDropdownRow {
            text: I18n.trFor("timeTracker", "Sync interval")
            description: I18n.trFor("timeTracker", "How often to pick up changes made in other apps")
            options: [I18n.trFor("timeTracker", "30 seconds"), I18n.trFor("timeTracker", "1 minute"), I18n.trFor("timeTracker", "2 minutes"), I18n.trFor("timeTracker", "5 minutes"), I18n.trFor("timeTracker", "Off")]
            optionValues: ["30", "60", "120", "300", "0"]
            currentValue: String(root.setting("pollInterval", "60"))
            onValueChanged: value => root.save("pollInterval", value)
        }

        SettingsButtonGroupRow {
            text: I18n.trFor("timeTracker", "History")
            description: I18n.trFor("timeTracker", "Days of entries shown in the popout")
            model: [I18n.trFor("timeTracker", "7 days"), I18n.trFor("timeTracker", "14 days"), I18n.trFor("timeTracker", "30 days")]
            values: ["7", "14", "30"]
            value: String(root.setting("historyDays", "14"))
            fallbackValue: "14"
            onValueSelected: value => root.save("historyDays", value)
        }

        SettingsButtonGroupRow {
            text: I18n.trFor("timeTracker", "Week starts on")
            model: [I18n.trFor("timeTracker", "Monday"), I18n.trFor("timeTracker", "Sunday")]
            values: ["1", "0"]
            value: String(root.setting("weekStart", "1"))
            fallbackValue: "1"
            onValueSelected: value => root.save("weekStart", value)
        }
    }

    // ── Bar ──────────────────────────────────────────────────────────────────

    SettingsCard {
        width: parent.width
        title: I18n.trFor("timeTracker", "Bar")

        SettingsToggleRow {
            text: I18n.trFor("timeTracker", "Show description")
            description: I18n.trFor("timeTracker", "Show what you're working on next to the running time")
            checked: root.setting("showDescription", true)
            onToggled: checked => root.save("showDescription", checked)
        }

        SettingsToggleRow {
            text: I18n.trFor("timeTracker", "Show project")
            checked: root.setting("showProject", false)
            onToggled: checked => root.save("showProject", checked)
        }

        SettingsToggleRow {
            text: I18n.trFor("timeTracker", "Show today's total")
            description: I18n.trFor("timeTracker", "In the bar while no timer runs and on the Control Center tile. Turn off to keep it out of screenshots and recordings.")
            checked: root.setting("showTodayWhenIdle", true)
            onToggled: checked => root.save("showTodayWhenIdle", checked)
        }

        SettingsDropdownRow {
            text: I18n.trFor("timeTracker", "Label width")
            description: I18n.trFor("timeTracker", "Longer descriptions and project names are cut off with an ellipsis")
            options: [I18n.trFor("timeTracker", "Very narrow"), I18n.trFor("timeTracker", "Narrow"), I18n.trFor("timeTracker", "Medium"), I18n.trFor("timeTracker", "Wide")]
            optionValues: ["60", "100", "160", "240"]
            currentValue: String(root.setting("barLabelWidth", "100"))
            onValueChanged: value => root.save("barLabelWidth", value)
        }
    }

    // ── Popout ───────────────────────────────────────────────────────────────

    SettingsCard {
        width: parent.width
        title: I18n.trFor("timeTracker", "Popout")

        SettingsToggleRow {
            text: I18n.trFor("timeTracker", "Show today's and this week's totals")
            description: I18n.trFor("timeTracker", "In the popout header")
            checked: root.setting("showTotalsInPopout", true)
            onToggled: checked => root.save("showTotalsInPopout", checked)
        }

        SettingsToggleRow {
            text: I18n.trFor("timeTracker", "Project field")
            description: I18n.trFor("timeTracker", "Hidden fields still use their defaults: the default project and the billable setting above.")
            checked: root.setting("timerShowProject", true)
            onToggled: checked => root.save("timerShowProject", checked)
        }

        SettingsToggleRow {
            text: I18n.trFor("timeTracker", "Tags field")
            checked: root.setting("timerShowTags", true)
            onToggled: checked => root.save("timerShowTags", checked)
        }

        SettingsToggleRow {
            text: I18n.trFor("timeTracker", "Billable button")
            checked: root.setting("timerShowBillable", true)
            onToggled: checked => root.save("timerShowBillable", checked)
        }
    }

    // ── Troubleshooting ──────────────────────────────────────────────────────

    SettingsCard {
        width: parent.width
        title: I18n.trFor("timeTracker", "Troubleshooting")

        SettingsToggleRow {
            text: I18n.trFor("timeTracker", "Log requests")
            description: I18n.trFor("timeTracker", "Writes every request to the service, its status and duration to the shell log. The API key is never logged.")
            checked: root.setting("logRequests", false)
            onToggled: checked => root.save("logRequests", checked)
        }

        SettingsRow {
            iconName: "terminal"
            iconColor: Theme.surfaceVariantText
            subtitle: I18n.trFor("timeTracker", "Right click the bar widget to start or stop the timer. Commands: dms ipc call timetracker toggle | start <description> | stop | continueLast | status")
        }
    }
}
