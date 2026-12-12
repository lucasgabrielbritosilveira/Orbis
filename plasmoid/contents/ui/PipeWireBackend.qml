import QtQuick
import org.kde.plasma.plasma5support as Plasma5Support

Item {
    id: backend

    required property var config

    property bool active: true
    property bool autoHeadroom: true
    property string currentPreset: "Rock"
    property bool connected: inputNodeId >= 0 || outputNodeId >= 0

    property int inputNodeId: -1
    property int outputNodeId: -1
    property var bands: [4.0, 3.0, -1.0, -2.0, 1.0, 3.0, 5.0, 6.0, 6.0, 5.0]
    property bool discovering: false
    property int cmdSeq: 0
    property double lastRetryMs: 0

    readonly property var presetOrder: [
        "Flat", "Rock", "Pop", "Bass", "Vocal",
        "Podcast", "Electronic", "Jazz", "Classical", "Loudness"
    ]

    readonly property var presets: ({
        "Flat":       [ 0.0,  0.0,  0.0,  0.0,  0.0,  0.0,  0.0,  0.0,  0.0,  0.0],
        "Rock":       [ 4.0,  3.0, -1.0, -2.0,  1.0,  3.0,  5.0,  6.0,  6.0,  5.0],
        "Pop":        [-1.0,  2.0,  4.0,  3.0,  0.0, -2.0, -1.0,  2.0,  3.0,  3.0],
        "Bass":       [ 7.0,  6.0,  4.0,  1.0,  0.0,  0.0,  0.0,  0.0,  0.0,  0.0],
        "Vocal":      [-3.0, -2.0,  0.0,  2.0,  4.0,  4.0,  3.0,  1.0,  0.0, -1.0],
        "Podcast":    [-6.0, -4.0, -1.0,  2.0,  4.0,  4.0,  2.0,  0.0, -2.0, -3.0],
        "Electronic": [ 5.0,  4.0,  1.0,  0.0, -2.0,  2.0,  1.0,  1.0,  4.0,  5.0],
        "Jazz":       [ 3.0,  2.0,  1.0,  2.0, -2.0, -2.0,  0.0,  1.0,  2.0,  3.0],
        "Classical":  [ 0.0,  0.0,  0.0,  0.0,  0.0,  0.0, -2.0, -3.0, -3.0, -4.0],
        "Loudness":   [ 6.0,  4.0,  1.0,  0.0, -1.0, -1.0,  0.0,  2.0,  4.0,  5.0]
    })

    signal bandGainChanged(int index, real gain)

    Plasma5Support.DataSource {
        id: executable
        engine: "executable"
        connectedSources: []

        onNewData: (sourceName, data) => {
            var exitCode = data["exit code"]
            var stdout = data["stdout"] || ""
            var stderr = data["stderr"] || ""
            disconnectSource(sourceName)

            if (sourceName.indexOf("pw-cli ls Node") === 0) {
                backend.discovering = false
                backend.parseNodes(stdout)
                return
            }

            if (stderr.indexOf("unknown resource") !== -1 || exitCode !== 0) {
                var now = Date.now()
                if (now - backend.lastRetryMs > 2000) {
                    backend.lastRetryMs = now
                    backend.discoverNodes()
                }
            }
        }
    }

    Timer {
        interval: 5000
        repeat: true
        running: !backend.connected
        onTriggered: backend.discoverNodes()
    }

    Component.onCompleted: {
        loadConfig()
        discoverNodes()
    }

    function loadConfig() {
        if (!config) return

        if (config.active !== undefined)
            active = Boolean(config.active)
        if (config.autoHeadroom !== undefined)
            autoHeadroom = Boolean(config.autoHeadroom)
        if (config.currentPreset)
            currentPreset = String(config.currentPreset)

        if (config.bands) {
            var parsed = String(config.bands).split(",").map(function(v) {
                var n = parseFloat(v)
                return isNaN(n) ? 0.0 : n
            })
            if (parsed.length === 10) {
                bands = parsed
            }
        }

        for (var i = 0; i < bands.length; i++) {
            bandGainChanged(i, bands[i])
        }
    }

    function saveConfig() {
        if (!config) return
        config.active = active
        config.autoHeadroom = autoHeadroom
        config.currentPreset = currentPreset
        config.bands = bands.join(",")
    }

    function availablePresets() {
        return presetOrder
    }

    function getBandGain(index) {
        if (index >= 0 && index < bands.length)
            return bands[index]
        return 0.0
    }

    function setActive(value) {
        if (active !== value) {
            active = value
            saveConfig()
            syncGains()
        }
    }

    function setAutoHeadroom(enabled) {
        if (autoHeadroom !== enabled) {
            autoHeadroom = enabled
            saveConfig()
            sendParams([["preamp:Mult", computeHeadroom()]])
        }
    }

    function setBandGain(index, gain) {
        if (index < 0 || index >= bands.length) return
        if (bands[index] === gain) return

        var updated = bands.slice()
        updated[index] = gain
        bands = updated

        if (currentPreset !== "Custom") {
            currentPreset = "Custom"
        }

        saveConfig()
        bandGainChanged(index, gain)

        if (active) {
            sendParams([
                ["eq_band_" + index + ":Gain", gain],
                ["preamp:Mult", computeHeadroom()]
            ])
        }
    }

    function applyPreset(name) {
        var values = presets[name]
        if (!values) return

        bands = values.slice()
        currentPreset = name
        saveConfig()

        for (var i = 0; i < bands.length; i++) {
            bandGainChanged(i, bands[i])
        }

        if (active) {
            syncGains()
        }
    }

    function computeHeadroom() {
        if (!active || !autoHeadroom)
            return 1.0
        var maxBoost = 0.0
        for (var i = 0; i < bands.length; i++) {
            if (bands[i] > maxBoost)
                maxBoost = bands[i]
        }
        return Math.pow(10.0, -maxBoost / 20.0)
    }

    function syncGains() {
        var pairs = []
        for (var i = 0; i < bands.length; i++) {
            pairs.push(["eq_band_" + i + ":Gain", active ? bands[i] : 0.0])
        }
        pairs.push(["preamp:Mult", computeHeadroom()])
        sendParams(pairs)
    }

    function sendParams(pairs) {
        if (inputNodeId < 0 && outputNodeId < 0) {
            discoverNodes()
            return
        }

        var tokens = []
        for (var i = 0; i < pairs.length; i++) {
            tokens.push('"' + pairs[i][0] + '" ' + Number(pairs[i][1]).toFixed(4))
        }
        var spec = "{ params = [ " + tokens.join(" ") + " ] }"

        var cmds = []
        if (inputNodeId >= 0) {
            cmds.push("pw-cli set-param " + inputNodeId + " Props '" + spec + "'")
        }
        if (outputNodeId >= 0) {
            cmds.push("pw-cli set-param " + outputNodeId + " Props '" + spec + "'")
        }

        cmdSeq += 1
        executable.connectSource(cmds.join("; ") + " # " + cmdSeq)
    }

    function discoverNodes() {
        if (discovering) return
        discovering = true
        cmdSeq += 1
        executable.connectSource("pw-cli ls Node # " + cmdSeq)
    }

    function parseNodes(stdout) {
        var currentId = -1
        var newIn = -1
        var newOut = -1
        var lines = stdout.split("\n")

        for (var i = 0; i < lines.length; i++) {
            var line = lines[i]
            var idMatch = /^\s*id\s+(\d+)\s*,/.exec(line)
            if (idMatch) {
                currentId = parseInt(idMatch[1], 10)
                continue
            }
            if (currentId >= 0) {
                if (line.indexOf('node.name = "effect_input.orbis_equalizer"') !== -1) {
                    newIn = currentId
                } else if (line.indexOf('node.name = "effect_output.orbis_equalizer"') !== -1) {
                    newOut = currentId
                }
            }
        }

        var changed = (newIn !== inputNodeId) || (newOut !== outputNodeId)
        inputNodeId = newIn
        outputNodeId = newOut

        if (changed && (inputNodeId >= 0 || outputNodeId >= 0)) {
            syncGains()
        }
    }
}
