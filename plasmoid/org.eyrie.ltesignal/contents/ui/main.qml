import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PC3
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    property var sig: ({ up: false })
    readonly property bool hasSignal: sig.up === true && sig.rsrp !== undefined
    property bool busy: false

    readonly property string statusIcon: {
        if (busy) return "network-mobile-available";
        if (sig.up !== true) return "network-mobile-off";
        if (!hasSignal) return "network-mobile-available";
        var steps = [0, 20, 40, 60, 80, 100];
        var b = Math.max(0, Math.min(5, sig.bars || 0));
        return "network-mobile-" + steps[b] + "-lte";
    }

    P5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: function (source, data) {
            exec.disconnectSource(source);
            if (source.indexOf("lte-signal.json") !== -1) {
                try {
                    root.sig = JSON.parse(data.stdout);
                } catch (e) {
                    root.sig = { up: false };
                }
            } else {
                // a start/stop (radio on/off) command finished
                root.busy = false;
                root.poll();
            }
        }
        function run(cmd) { connectSource(cmd); }
    }

    function poll() {
        exec.run("cat /run/lte-signal.json 2>/dev/null || echo '{\"up\":false}'");
    }
    function setPower(on) {
        root.busy = true;
        exec.run("systemctl " + (on ? "start" : "stop") + " xmmrpc.service");
    }

    Timer {
        interval: 8000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.poll()
    }

    toolTipMainText: busy
        ? "Cellular: switching…"
        : (hasSignal ? ("LTE  ·  Band " + (sig.band || "?"))
                     : (sig.up === true ? "Cellular: attaching…" : "Cellular: off"))
    toolTipSubText: hasSignal
        ? (sig.operator ? sig.operator + "\n" : "")
          + "RSRP " + sig.rsrp + " dBm  ·  RSRQ " + sig.rsrq + " dB  ·  SNR " + sig.snr + " dB"
          + (sig.bw ? "\n" + sig.bw + " MHz" + (sig.ca ? " (CA)" : "") : "")
        : "Use the switch to turn cellular on/off"

    preferredRepresentation: compactRepresentation

    compactRepresentation: Item {
        Kirigami.Icon {
            anchors.fill: parent
            source: root.statusIcon
            active: mouse.containsMouse
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.expanded = !root.expanded
        }
    }

    fullRepresentation: ColumnLayout {
        Layout.minimumWidth: Kirigami.Units.gridUnit * 16
        Layout.minimumHeight: Kirigami.Units.gridUnit * 12
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            spacing: Kirigami.Units.largeSpacing
            Layout.fillWidth: true
            Kirigami.Icon {
                source: root.statusIcon
                Layout.preferredWidth: Kirigami.Units.iconSizes.large
                Layout.preferredHeight: Kirigami.Units.iconSizes.large
            }
            ColumnLayout {
                spacing: 0
                Layout.fillWidth: true
                PC3.Label {
                    text: root.busy ? "Switching…"
                        : (root.hasSignal ? ("LTE  ·  Band " + (root.sig.band || "?"))
                                          : (root.sig.up === true ? "Attaching…" : "Cellular off"))
                    font.weight: Font.Bold
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize + 1
                }
                PC3.Label {
                    text: root.sig.operator || ""
                    opacity: 0.7
                    visible: text.length > 0
                }
            }
            PC3.Switch {
                id: powerSwitch
                checked: root.sig.up === true
                enabled: !root.busy
                onToggled: root.setPower(checked)
                // A user toggle breaks the `checked` binding; re-assert it on each
                // status refresh so the switch keeps tracking the real state.
                Connections {
                    target: root
                    function onSigChanged() {
                        powerSwitch.checked = Qt.binding(function () { return root.sig.up === true; });
                    }
                }
            }
        }

        Kirigami.Separator { Layout.fillWidth: true; visible: root.hasSignal }

        GridLayout {
            columns: 2
            visible: root.hasSignal
            Layout.fillWidth: true
            rowSpacing: Kirigami.Units.smallSpacing
            columnSpacing: Kirigami.Units.largeSpacing

            PC3.Label { text: "RSRP"; opacity: 0.7 }
            PC3.Label { text: (root.sig.rsrp !== undefined ? root.sig.rsrp : "—") + " dBm" }
            PC3.Label { text: "RSRQ"; opacity: 0.7 }
            PC3.Label { text: (root.sig.rsrq !== undefined ? root.sig.rsrq : "—") + " dB" }
            PC3.Label { text: "SNR"; opacity: 0.7 }
            PC3.Label { text: (root.sig.snr !== undefined ? root.sig.snr : "—") + " dB" }
            PC3.Label { text: "Bandwidth"; opacity: 0.7 }
            PC3.Label { text: (root.sig.bw || "—") + " MHz" + (root.sig.ca ? "  ·  CA" : "") }
            PC3.Label { text: "Cell (PCI)"; opacity: 0.7 }
            PC3.Label { text: root.sig.pci !== undefined ? ("" + root.sig.pci) : "—" }
        }

        PC3.Label {
            visible: !root.hasSignal
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.7
            text: root.busy
                ? "Turning the radio on/off… (can take ~10s)"
                : (root.sig.up === true
                    ? "Modem is attaching to the network…"
                    : "Cellular radio is off. Flip the switch to turn it on.")
        }

        Item { Layout.fillHeight: true }
    }
}
