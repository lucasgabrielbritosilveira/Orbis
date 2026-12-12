#include "backend_manager.h"

#include <pipewire/pipewire.h>

#include <QDebug>
#include <QMetaObject>
#include <QProcess>
#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstring>

struct BackendManagerPrivate {
  struct pw_thread_loop* loop = nullptr;
  struct pw_context* context = nullptr;
  struct pw_core* core = nullptr;
  struct pw_registry* registry = nullptr;
  struct spa_hook registry_listener;

  BackendManager* owner = nullptr;

  std::atomic<uint32_t> input_node_id{PW_ID_ANY};
  std::atomic<uint32_t> output_node_id{PW_ID_ANY};
};

static void registry_event_global(void* data, uint32_t id, uint32_t permissions,
                                  const char* type, uint32_t version,
                                  const struct spa_dict* props) {
  (void)permissions;
  (void)version;
  auto* d = static_cast<BackendManagerPrivate*>(data);
  if (!props || !type) return;
  if (strcmp(type, PW_TYPE_INTERFACE_Node) != 0) return;

  const char* name = spa_dict_lookup(props, PW_KEY_NODE_NAME);
  if (!name) return;

  bool found = false;
  if (strcmp(name, "effect_input.orbis_equalizer") == 0) {
    d->input_node_id = id;
    found = true;
  } else if (strcmp(name, "effect_output.orbis_equalizer") == 0) {
    d->output_node_id = id;
    found = true;
  }

  if (found) {
    qDebug() << "[Orbis - PipeWire] Node detected:" << name << "ID:" << id;
    BackendManager* owner = d->owner;
    QMetaObject::invokeMethod(
        owner, [owner]() { owner->syncGains(); }, Qt::QueuedConnection);
  }
}

static void registry_event_global_remove(void* data, uint32_t id) {
  auto* d = static_cast<BackendManagerPrivate*>(data);
  if (d->input_node_id == id) d->input_node_id = PW_ID_ANY;
  if (d->output_node_id == id) d->output_node_id = PW_ID_ANY;
}

static const struct pw_registry_events registry_events = {
    .version = PW_VERSION_REGISTRY,
    .global = registry_event_global,
    .global_remove = registry_event_global_remove};

BackendManager::BackendManager(QObject* parent)
    : QObject(parent), d(std::make_unique<BackendManagerPrivate>()) {
  d->owner = this;
  m_bands.resize(10, 0.0f);

  m_presets["Flat"] = {0.0f, 0.0f, 0.0f, 0.0f, 0.0f,
                       0.0f, 0.0f, 0.0f, 0.0f, 0.0f};
  m_presets["Rock"] = {4.0f, 3.0f, -1.0f, -2.0f, 1.0f,
                       3.0f, 5.0f, 6.0f,  6.0f,  5.0f};
  m_presets["Pop"] = {-1.0f, 2.0f,  4.0f, 3.0f, 0.0f,
                      -2.0f, -1.0f, 2.0f, 3.0f, 3.0f};
  m_presets["Bass"] = {7.0f, 6.0f, 4.0f, 1.0f, 0.0f,
                       0.0f, 0.0f, 0.0f, 0.0f, 0.0f};
  m_presets["Vocal"] = {-3.0f, -2.0f, 0.0f, 2.0f, 4.0f,
                        4.0f,  3.0f,  1.0f, 0.0f, -1.0f};
  m_presets["Podcast"] = {-6.0f, -4.0f, -1.0f, 2.0f,  4.0f,
                          4.0f,  2.0f,  0.0f,  -2.0f, -3.0f};
  m_presets["Electronic"] = {5.0f, 4.0f, 1.0f, 0.0f, -2.0f,
                             2.0f, 1.0f, 1.0f, 4.0f, 5.0f};
  m_presets["Jazz"] = {3.0f,  2.0f, 1.0f, 2.0f, -2.0f,
                       -2.0f, 0.0f, 1.0f, 2.0f, 3.0f};
  m_presets["Classical"] = {0.0f, 0.0f,  0.0f,  0.0f,  0.0f,
                            0.0f, -2.0f, -3.0f, -3.0f, -4.0f};
  m_presets["Loudness"] = {6.0f,  4.0f, 1.0f, 0.0f, -1.0f,
                           -1.0f, 0.0f, 2.0f, 4.0f, 5.0f};

  pw_init(nullptr, nullptr);
  d->loop = pw_thread_loop_new("orbis-eq-loop", nullptr);
  if (d->loop) {
    d->context = pw_context_new(pw_thread_loop_get_loop(d->loop), nullptr, 0);
    if (d->context) {
      d->core = pw_context_connect(d->context, nullptr, 0);
      if (d->core) {
        d->registry = pw_core_get_registry(d->core, PW_VERSION_REGISTRY, 0);
        spa_zero(d->registry_listener);
        pw_registry_add_listener(d->registry, &d->registry_listener,
                                 &registry_events, d.get());
      }
      pw_thread_loop_start(d->loop);
      qDebug() << "[Orbis] Connected to PipeWire successfully!";
    }
  }

  applyPreset(QString::fromStdString("Rock"));
}

BackendManager::~BackendManager() {
  if (d->loop) {
    pw_thread_loop_lock(d->loop);
    if (d->registry) {
      spa_hook_remove(&d->registry_listener);
      pw_proxy_destroy(reinterpret_cast<struct pw_proxy*>(d->registry));
    }
    if (d->core) pw_core_disconnect(d->core);
    pw_thread_loop_unlock(d->loop);
    pw_thread_loop_stop(d->loop);
    if (d->context) pw_context_destroy(d->context);
    pw_thread_loop_destroy(d->loop);
  }
  pw_deinit();
}

bool BackendManager::active() const { return m_active; }

void BackendManager::setActive(bool active) {
  if (m_active != active) {
    m_active = active;
    syncGains();
    Q_EMIT activeChanged();
  }
}

bool BackendManager::autoHeadroom() const { return m_autoHeadroom; }

void BackendManager::setAutoHeadroom(bool enabled) {
  if (m_autoHeadroom != enabled) {
    m_autoHeadroom = enabled;
    sendHeadroom();
    Q_EMIT autoHeadroomChanged();
  }
}

QString BackendManager::currentPreset() const {
  return QString::fromStdString(m_currentPreset);
}

void BackendManager::setCurrentPreset(const QString& presetName) {
  std::string name = presetName.toStdString();
  if (m_currentPreset != name) {
    m_currentPreset = name;
    Q_EMIT currentPresetChanged();
  }
}

void BackendManager::setBandGain(int index, float gain) {
  if (index >= 0 && index < static_cast<int>(m_bands.size())) {
    if (m_bands[index] != gain) {
      m_bands[index] = gain;
      if (m_currentPreset != "Custom") {
        setCurrentPreset(QString::fromStdString("Custom"));
      }
      Q_EMIT bandGainChanged(index, gain);

      if (m_active && !m_batch) {
        sendGain(index, gain);
        sendHeadroom();
      }
    }
  }
}

void BackendManager::sendParam(const QString& param, float value) {
  const QString spec = QStringLiteral("{ params = [ \"%1\" %2 ] }")
                           .arg(param)
                           .arg(QString::number(value, 'f', 4));
  const uint32_t ids[] = {d->input_node_id.load(), d->output_node_id.load()};
  for (uint32_t id : ids) {
    if (id == PW_ID_ANY) continue;
    QProcess::startDetached(QStringLiteral("pw-cli"),
                            {QStringLiteral("set-param"), QString::number(id),
                             QStringLiteral("Props"), spec});
  }
}

void BackendManager::sendGain(int index, float gain) {
  sendParam(QStringLiteral("eq_band_%1:Gain").arg(index), gain);
}

void BackendManager::sendHeadroom() {
  float mult = 1.0f;
  if (m_active && m_autoHeadroom) {
    float maxBoost = 0.0f;
    for (float g : m_bands) maxBoost = std::max(maxBoost, g);
    mult = std::pow(10.0f, -maxBoost / 20.0f);
  }
  sendParam(QStringLiteral("preamp:Mult"), mult);
}

void BackendManager::syncGains() {
  for (int i = 0; i < static_cast<int>(m_bands.size()); ++i) {
    sendGain(i, m_active ? m_bands[i] : 0.0f);
  }
  sendHeadroom();
}

float BackendManager::getBandGain(int index) const {
  if (index >= 0 && index < static_cast<int>(m_bands.size())) {
    return m_bands[index];
  }
  return 0.0f;
}

QStringList BackendManager::availablePresets() const {
  static const char* order[] = {"Flat",      "Rock",    "Pop",        "Bass",
                                "Vocal",     "Podcast", "Electronic", "Jazz",
                                "Classical", "Loudness"};
  QStringList list;
  for (const char* name : order) {
    if (m_presets.count(name)) list.append(QString::fromLatin1(name));
  }
  return list;
}

void BackendManager::applyPreset(const QString& name) {
  std::string key = name.toStdString();
  auto it = m_presets.find(key);
  if (it != m_presets.end()) {
    const auto& values = it->second;
    m_batch = true;
    for (size_t i = 0; i < values.size(); ++i) {
      setBandGain(static_cast<int>(i), values[i]);
    }
    m_batch = false;
    setCurrentPreset(name);
    if (m_active) syncGains();
  }
}
