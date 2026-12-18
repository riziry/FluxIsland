// IslandBridge core: the Rust image provider, the tick timers, QML → Rust dispatch, slices pushed
// from Rust (updateSlice), the visualizer levels, window drags and the clipboard.
#include "bridge_internal.h"

static void writeImageCallback(void* ctx, uint32_t w, uint32_t h, const uint8_t* bgra_premul) {
    if (!ctx || w == 0 || h == 0 || !bgra_premul) {
        return;
    }
    auto* out = static_cast<QImage*>(ctx);
    QImage img(static_cast<int>(w), static_cast<int>(h), QImage::Format_ARGB32_Premultiplied);
    const size_t rowBytes = static_cast<size_t>(w) * 4;
    for (uint32_t y = 0; y < h; ++y) {
        std::memcpy(img.scanLine(static_cast<int>(y)), bgra_premul + static_cast<size_t>(y) * rowBytes, rowBytes);
    }
    *out = std::move(img);
}

FluxImageProvider::FluxImageProvider(const FluxRustCallbacks* cb)
    : QQuickImageProvider(QQuickImageProvider::Image), m_cb(*cb) {}

QImage FluxImageProvider::requestImage(const QString& id, QSize* size, const QSize& requestedSize) {
    int qIdx = id.indexOf(QLatin1Char('?'));
    QString clean = qIdx >= 0 ? id.left(qIdx) : id;
    QByteArray utf8 = clean.toUtf8();

    QImage result;
    if (m_cb.on_get_image) {
        m_cb.on_get_image(
            m_cb.user_data,
            utf8.constData(),
            static_cast<size_t>(utf8.size()),
            &result,
            &writeImageCallback
        );
    }
    if (result.isNull()) {
        result = QImage(1, 1, QImage::Format_ARGB32_Premultiplied);
        result.fill(Qt::transparent);
    }
    if (size) {
        *size = result.size();
    }
    if (requestedSize.width() > 0 && requestedSize.height() > 0 && result.width() > 1) {
        return result.scaled(requestedSize, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    }
    return result;
}

IslandBridge::IslandBridge(const FluxRustCallbacks& cb, QObject* parent)
    : QObject(parent), m_cb(cb) {
    m_interactiveRect = QRectF(0, 0, 260, 48);

    connect(&m_tickTimer, &QTimer::timeout, this, &IslandBridge::onPeriodicTick);
    m_tickTimer.start(50);

    connect(&m_hitTimer, &QTimer::timeout, this, &IslandBridge::onHitTestTick);
    m_hitTimer.start(25);

    // an extension's log: one change signal per 250 ms at most (started by a new line only)
    m_extLogTimer.setSingleShot(true);
    m_extLogTimer.setInterval(250);
    connect(&m_extLogTimer, &QTimer::timeout, this, [this]() {
        const QSet<QString> dirty = std::exchange(m_extLogDirty, {});
        for (const QString& id : dirty) {
            emit extLogChanged(id);
        }
    });

    // The island's screen: screens coming and going, the primary one changing, a screen's
    // resolution or place changing (see island_window.cpp)
    if (auto* app = qobject_cast<QGuiApplication*>(QCoreApplication::instance())) {
        for (QScreen* s : QGuiApplication::screens()) {
            watchScreen(s);
        }
        connect(app, &QGuiApplication::screenAdded, this, [this](QScreen* s) {
            watchScreen(s);
            updateIslandScreen();
            emit screensChanged();
        });
        connect(app, &QGuiApplication::screenRemoved, this, [this](QScreen*) {
            // (the QPointers to it are already cleared)
            QTimer::singleShot(0, this, [this]() {
                updateIslandScreen();
                emit screensChanged();
            });
        });
        connect(app, &QGuiApplication::primaryScreenChanged, this, [this](QScreen*) {
            updateIslandScreen();
            emit screensChanged();
        });
    }
    updateIslandScreen();

    // React the moment another window takes the foreground (see onForegroundChanged)
    m_fgHook = SetWinEventHook(
        EVENT_SYSTEM_FOREGROUND,
        EVENT_SYSTEM_FOREGROUND,
        nullptr,
        fluxForegroundHook,
        0,
        0,
        WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS
    );
}

IslandBridge::~IslandBridge() {
    if (m_fgHook) {
        UnhookWinEvent(static_cast<HWINEVENTHOOK>(m_fgHook));
        m_fgHook = nullptr;
    }
    delete m_tray;
    delete m_menu;
}

void IslandBridge::notifyReady() {
    if (m_cb.on_ready) {
        m_cb.on_ready(m_cb.user_data);
    }
}

void IslandBridge::handleWake() {
    if (m_cb.on_tick) {
        m_cb.on_tick(m_cb.user_data);
    }
}

void IslandBridge::shutdown() {
    m_tickTimer.stop();
    m_hitTimer.stop();
    if (m_fgHook) {
        UnhookWinEvent(static_cast<HWINEVENTHOOK>(m_fgHook));
        m_fgHook = nullptr;
    }
    if (m_tray) {
        m_tray->hide();
    }
    QCoreApplication::exit(0);
}

void IslandBridge::onPeriodicTick() {
    if (m_cb.on_tick) {
        m_cb.on_tick(m_cb.user_data);
    }
}

void IslandBridge::setFastTick(bool fast) {
    int want = fast ? 16 : 50;
    if (m_tickTimer.interval() != want) {
        m_tickTimer.setInterval(want);
    }
}

void IslandBridge::setTickMs(int ms) {
    const int want = ms < 8 ? 8 : (ms > 1000 ? 1000 : ms);
    if (m_tickTimer.interval() != want) {
        m_tickTimer.setInterval(want);
    }
}

void IslandBridge::dispatch(const QString& action, const QVariant& payload) {
    if (!m_cb.on_action) {
        return;
    }
    QByteArray actUtf8 = action.toUtf8();
    QVariant val = payload;
    if (val.userType() == qMetaTypeId<QJSValue>()) {
        val = val.value<QJSValue>().toVariant();
    }
    QByteArray jsonBytes;
    if (!val.isValid() || val.isNull()) {
        jsonBytes = QByteArrayLiteral("{}");
    } else if (val.typeId() == QMetaType::QVariantMap || val.typeId() == QMetaType::QVariantList) {
        jsonBytes = QJsonDocument::fromVariant(val).toJson(QJsonDocument::Compact);
    } else {
        QJsonObject wrap;
        wrap.insert(QStringLiteral("value"), QJsonValue::fromVariant(val));
        jsonBytes = QJsonDocument(wrap).toJson(QJsonDocument::Compact);
    }
    m_cb.on_action(
        m_cb.user_data,
        actUtf8.constData(),
        static_cast<size_t>(actUtf8.size()),
        jsonBytes.constData(),
        static_cast<size_t>(jsonBytes.size())
    );
}

bool IslandBridge::eventFilter(QObject* watched, QEvent* event) {
    if (watched == m_islandWin && event) {
        if (event->type() == QEvent::MouseButtonPress) {
            const bool expanded = m_island.value(QStringLiteral("expanded")).toBool();
            const QString overlay = m_island.value(QStringLiteral("overlay")).toString();
            if (expanded || !overlay.isEmpty()) {
                if (!m_island.value(QStringLiteral("pinned")).toBool()) {
                    dispatch(QStringLiteral("island:pin"));
                }
                if (!m_focusAllowed) {
                    setKeyboardFocusAllowed(true, true);
                }
            }
        }
    }
    return QObject::eventFilter(watched, event);
}

void IslandBridge::setViz(const QVariantList& levels, bool live) {
    m_vizLevels = levels;
    m_vizLive = live;
    emit vizChanged();
}

void IslandBridge::startWindowDrag(QQuickWindow* win) {
    if (win) {
        win->startSystemMove();
    }
}

void IslandBridge::copyText(const QString& text) {
    dispatch(QStringLiteral("clipboard:suppressSelf"));
    if (auto* cb = QGuiApplication::clipboard()) {
        cb->setText(text);
    }
}

void IslandBridge::setExtState(const QString& id, const QByteArray& jsonUtf8) {
    const QJsonDocument doc = QJsonDocument::fromJson(jsonUtf8);
    m_extStates.insert(id, doc.isObject() ? doc.object().toVariantMap() : QVariantMap());
    emit extStateChanged(id);
}

void IslandBridge::routeExtLog(const QString& fileUrl, int line, const QString& level, const QString& msg) {
    // the loaded extensions' folders: Backend.extensions.ext[id].dir (file URLs)
    const QVariantMap exts = m_extensions.value(QStringLiteral("ext")).toMap();
    if (exts.isEmpty()) {
        return;
    }
    for (auto it = exts.constBegin(); it != exts.constEnd(); ++it) {
        const QString dir = it.value().toMap().value(QStringLiteral("dir")).toString();
        if (dir.isEmpty()) {
            continue;
        }
        const QString prefix = dir.endsWith(QLatin1Char('/')) ? dir : dir + QLatin1Char('/');
        const bool fromIt = fileUrl.startsWith(prefix, Qt::CaseInsensitive);
        if (!fromIt && !msg.contains(prefix, Qt::CaseInsensitive)) {
            continue;
        }
        const bool named = msg.contains(prefix, Qt::CaseInsensitive);
        // the engine's own report ("file:///…/Page.qml:12:5: TypeError …") is an error in its code;
        // console.warn is a warning
        const QString lvl = (named && level == QLatin1String("warning")) ? QStringLiteral("error") : level;
        // "Page.qml:12: …" (the file relative to its folder; the engine's report names it already)
        QString where;
        if (fromIt && !named) {
            where = fileUrl.mid(prefix.size());
            if (line > 0) {
                where += QLatin1Char(':') + QString::number(line);
            }
            where += QStringLiteral(": ");
        }
        QString text = where + msg;
        text.replace(prefix, QString(), Qt::CaseInsensitive);
        // reloads load "Page.qml?rev=3"
        static const QRegularExpression rev(QStringLiteral("\\?rev=\\d+"));
        text.remove(rev);
        extLogAdd(it.key(), lvl, text);
        return;
    }
}

void IslandBridge::extLogAdd(const QString& id, const QString& level, const QString& text) {
    if (id.isEmpty()) {
        return;
    }
    QVariantList& log = m_extLogs[id];
    QVariantMap row;
    row.insert(QStringLiteral("t"), QTime::currentTime().toString(QStringLiteral("HH:mm:ss")));
    row.insert(QStringLiteral("level"), level);
    row.insert(QStringLiteral("text"), text.left(2000));
    log.append(row);
    while (log.size() > 200) {
        log.removeFirst();
    }
    if (level == QLatin1String("error")) {
        m_extLogErrors[id] += 1;
        // debug mode: Rust puts up a toast (rate-limited there). Queued: a line Rust adds
        // (flux_qt_ext_log) arrives while Rust is busy, and mustn't call back into it.
        if (m_extensions.value(QStringLiteral("debug")).toBool()) {
            QVariantMap payload;
            payload.insert(QStringLiteral("id"), id);
            payload.insert(QStringLiteral("text"), text.left(300));
            QMetaObject::invokeMethod(this, [this, payload]() {
                dispatch(QStringLiteral("extensions:error"), payload);
            }, Qt::QueuedConnection);
        }
    }
    m_extLogDirty.insert(id);
    if (!m_extLogTimer.isActive()) {
        m_extLogTimer.start();
    }
}

void IslandBridge::extLogClear(const QString& id) {
    m_extLogs.remove(id);
    m_extLogErrors.remove(id);
    emit extLogChanged(id);
}

QString IslandBridge::extLogText(const QString& id) const {
    QString out;
    for (const QVariant& v : m_extLogs.value(id)) {
        const QVariantMap row = v.toMap();
        out += row.value(QStringLiteral("t")).toString() + QLatin1Char(' ')
            + row.value(QStringLiteral("level")).toString() + QLatin1Char(' ')
            + row.value(QStringLiteral("text")).toString() + QLatin1Char('\n');
    }
    return out;
}

void IslandBridge::reloadQml() {
    // trim, never clear: clearing drops the type data of objects still alive (the whole island)
    if (m_engine) {
        m_engine->trimComponentCache();
    }
}

void IslandBridge::updateSlice(int32_t sliceId, const QByteArray& jsonUtf8) {
    QJsonParseError err;
    QJsonDocument doc = QJsonDocument::fromJson(jsonUtf8, &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject()) {
        return;
    }
    QVariantMap map = doc.object().toVariantMap();
    switch (sliceId) {
        case SLICE_THEME:
            m_theme = std::move(map);
            emit themeChanged();
            break;
        case SLICE_SETTINGS:
            m_settings = std::move(map);
            emit settingsChanged();
            break;
        case SLICE_ISLAND: {
            m_island = std::move(map);
            const QString mode = m_island.value(QStringLiteral("monitor")).toString();
            if (mode != m_monitorMode) {
                m_monitorMode = mode;
                m_followScreen = nullptr;
                m_pendingScreen = nullptr;
                updateIslandScreen();
            }
            emit islandChanged();
            break;
        }
        case SLICE_ACTIVE_EVENT:
            m_activeEvent = std::move(map);
            emit activeEventChanged();
            break;
        case SLICE_MEDIA:
            m_media = std::move(map);
            emit mediaChanged();
            break;
        case SLICE_TIMER:
            m_timer = std::move(map);
            emit timerChanged();
            break;
        case SLICE_TODOS:
            m_todos = std::move(map);
            emit todosChanged();
            break;
        case SLICE_SHELF:
            m_shelf = std::move(map);
            emit shelfChanged();
            break;
        case SLICE_STATS:
            m_stats = std::move(map);
            emit statsChanged();
            break;
        case SLICE_AI:
            m_ai = std::move(map);
            emit aiChanged();
            break;
        case SLICE_GAMES:
            m_games = std::move(map);
            emit gamesChanged();
            break;
        case SLICE_LAUNCHER:
            m_launcher = std::move(map);
            emit launcherChanged();
            break;
        case SLICE_WALLPAPERS:
            m_wallpapers = std::move(map);
            emit wallpapersChanged();
            break;
        case SLICE_WINDOWS:
            m_windows = std::move(map);
            emit windowsChanged();
            break;
        case SLICE_LYRICS:
            m_lyrics = std::move(map);
            emit lyricsChanged();
            break;
        case SLICE_CALENDAR:
            m_calendar = std::move(map);
            emit calendarChanged();
            break;
        case SLICE_EXTENSIONS:
            m_extensions = std::move(map);
            emit extensionsChanged();
            break;
        case SLICE_NOTIFICATIONS:
            m_notifications = std::move(map);
            emit notificationsChanged();
            break;
        default:
            break;
    }
}
