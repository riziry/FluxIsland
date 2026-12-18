#pragma once

#include <QImage>
#include <QMenu>
#include <QObject>
#include <QPointF>
#include <QHash>
#include <QPointer>
#include <QQmlEngine>
#include <QQuickImageProvider>
#include <QQuickWindow>
#include <QRectF>
#include <QScreen>
#include <QSet>
#include <QSystemTrayIcon>
#include <QTimer>
#include <QVariant>
#include <QVariantMap>
#include <cstddef>
#include <cstdint>

// Passed in by build.rs from Cargo.toml's `[package.metadata.app] name`
#ifndef FLUX_APP_NAME
#define FLUX_APP_NAME "Island"
#endif

typedef void (*FluxImageWriteFn)(void* ctx, uint32_t w, uint32_t h, const uint8_t* bgra_premul);

struct FluxRustCallbacks {
    void (*on_ready)(void* user_data);
    void (*on_tick)(void* user_data);
    void (*on_action)(
        void* user_data,
        const char* action,
        size_t action_len,
        const char* payload_json,
        size_t payload_len
    );
    void (*on_island_hwnd)(void* user_data, void* hwnd);
    void (*on_aux_hwnd)(void* user_data, const char* kind, size_t kind_len, void* hwnd);
    bool (*on_get_image)(
        void* user_data,
        const char* id,
        size_t id_len,
        void* img_ctx,
        FluxImageWriteFn writer
    );
    void* user_data;
};

enum FluxSliceId : int32_t {
    SLICE_THEME = 0,
    SLICE_SETTINGS = 1,
    SLICE_ISLAND = 2,
    SLICE_ACTIVE_EVENT = 3,
    SLICE_MEDIA = 4,
    SLICE_TIMER = 5,
    SLICE_TODOS = 6,
    SLICE_SHELF = 7,
    SLICE_STATS = 8,
    SLICE_AI = 9,
    SLICE_GAMES = 10,
    SLICE_LAUNCHER = 11,
    SLICE_WALLPAPERS = 12,
    SLICE_WINDOWS = 13,
    SLICE_LYRICS = 14,
    SLICE_CALENDAR = 15,
    SLICE_NOTIFICATIONS = 16,
    SLICE_EXTENSIONS = 17,
};

class FluxImageProvider : public QQuickImageProvider {
public:
    explicit FluxImageProvider(const FluxRustCallbacks* cb);
    QImage requestImage(const QString& id, QSize* size, const QSize& requestedSize) override;

private:
    FluxRustCallbacks m_cb;
};

class IslandBridge : public QObject {
    Q_OBJECT

    Q_PROPERTY(QVariantMap theme READ theme NOTIFY themeChanged)
    Q_PROPERTY(QVariantMap settings READ settings NOTIFY settingsChanged)
    Q_PROPERTY(QVariantMap island READ island NOTIFY islandChanged)
    Q_PROPERTY(QVariantMap activeEvent READ activeEvent NOTIFY activeEventChanged)
    Q_PROPERTY(QVariantMap media READ media NOTIFY mediaChanged)
    Q_PROPERTY(QVariantMap timer READ timer NOTIFY timerChanged)
    Q_PROPERTY(QVariantMap todos READ todos NOTIFY todosChanged)
    Q_PROPERTY(QVariantMap shelf READ shelf NOTIFY shelfChanged)
    Q_PROPERTY(QVariantMap stats READ stats NOTIFY statsChanged)
    Q_PROPERTY(QVariantMap ai READ ai NOTIFY aiChanged)
    Q_PROPERTY(QVariantMap games READ games NOTIFY gamesChanged)
    Q_PROPERTY(QVariantMap launcher READ launcher NOTIFY launcherChanged)
    Q_PROPERTY(QVariantMap wallpapers READ wallpapers NOTIFY wallpapersChanged)
    Q_PROPERTY(QVariantMap windows READ windows NOTIFY windowsChanged)
    Q_PROPERTY(QVariantMap lyrics READ lyrics NOTIFY lyricsChanged)
    Q_PROPERTY(QVariantMap calendar READ calendar NOTIFY calendarChanged)
    Q_PROPERTY(QVariantMap notifications READ notifications NOTIFY notificationsChanged)
    Q_PROPERTY(QVariantMap extensions READ extensions NOTIFY extensionsChanged)
    Q_PROPERTY(bool cursorInside READ cursorInside NOTIFY cursorInsideChanged)
    // which bubble beside the pill the cursor is on (0 clock, right · 1 timer, left), or -1
    Q_PROPERTY(int cursorBubble READ cursorBubble NOTIFY cursorBubbleChanged)
    // Live audio spectrum for the equalizer bars (posted from the visualizer thread)
    Q_PROPERTY(QVariantList vizLevels READ vizLevels NOTIFY vizChanged)
    Q_PROPERTY(bool vizLive READ vizLive NOTIFY vizChanged)
    // The app's name as people see it (`[package.metadata.app] name` in Cargo.toml, via build.rs):
    // window titles, Settings, the setup wizard. Constant, so it's there before the first slice.
    Q_PROPERTY(QString appName READ appName CONSTANT)
    // The screen the island sits on (the island slice's `monitor`: primary, mouse, active, a number
    // counted from the left, or part of a screen's name): {x, y, w, h, name, number} in Qt's own
    // coordinates (what a window's x / y take), or empty before there is a screen.
    Q_PROPERTY(QVariantMap islandScreen READ islandScreen NOTIFY islandScreenChanged)

public:
    explicit IslandBridge(const FluxRustCallbacks& cb, QObject* parent = nullptr);
    ~IslandBridge() override;

    QVariantMap theme() const { return m_theme; }
    QVariantMap settings() const { return m_settings; }
    QVariantMap island() const { return m_island; }
    QVariantMap activeEvent() const { return m_activeEvent; }
    QVariantMap media() const { return m_media; }
    QVariantMap timer() const { return m_timer; }
    QVariantMap todos() const { return m_todos; }
    QVariantMap shelf() const { return m_shelf; }
    QVariantMap stats() const { return m_stats; }
    QVariantMap ai() const { return m_ai; }
    QVariantMap games() const { return m_games; }
    QVariantMap launcher() const { return m_launcher; }
    QVariantMap wallpapers() const { return m_wallpapers; }
    QVariantMap windows() const { return m_windows; }
    QVariantMap lyrics() const { return m_lyrics; }
    QVariantMap calendar() const { return m_calendar; }
    QVariantMap notifications() const { return m_notifications; }
    QVariantMap extensions() const { return m_extensions; }
    bool cursorInside() const { return m_cursorInside; }
    int cursorBubble() const { return m_cursorBubble; }
    QVariantList vizLevels() const { return m_vizLevels; }
    bool vizLive() const { return m_vizLive; }
    static QString appName() { return QStringLiteral(FLUX_APP_NAME); }
    QVariantMap islandScreen() const { return m_islandScreen; }
    void setViz(const QVariantList& levels, bool live);
    // Put the island back on top of the topmost band (taskbar etc.)
    void assertTopmost();
    void onForegroundChanged();

    bool eventFilter(QObject* watched, QEvent* event) override;

    Q_INVOKABLE void dispatch(const QString& action, const QVariant& payload = QVariant());
    Q_INVOKABLE void registerIslandWindow(QQuickWindow* win);
    Q_INVOKABLE void registerAuxWindow(const QString& kind, QQuickWindow* win);
    // A see-through, click-through, never-activated topmost surface for motion that travels
    // between windows (the floating To-do hand-off). Same window recipe as the island.
    Q_INVOKABLE void prepareOverlayWindow(QQuickWindow* win);
    // Top of the topmost band without activating (QWindow::raise may activate).
    Q_INVOKABLE void raiseOverlayWindow(QQuickWindow* win);
    // The pointer in global logical px. Window drags read this instead of mouse-event coordinates,
    // which are relative to a window that is itself moving (a feedback loop that makes drags jitter).
    Q_INVOKABLE QPointF cursorPos() const;
    // The screen under a point: geometry, work area (taskbar excluded) and whether its left / right
    // edges are outer edges (no other monitor beyond them at that height).
    Q_INVOKABLE QVariantMap screenInfoAt(double x, double y) const;
    // Every connected screen, left to right, for Settings → Size & position: {key (what
    // `island:monitor` takes to mean it), name, number (1 = leftmost), w, h, primary, here (the
    // island is on it)}. screensChanged() when one comes or goes.
    Q_INVOKABLE QVariantList screenList() const;
    Q_INVOKABLE void setIslandInteractiveRect(double x, double y, double w, double h);
    // The bubbles beside the pill (0 clock, 1 timer): also solid to the mouse, each its own hover zone.
    // An empty rect (w or h 0) means no bubble.
    Q_INVOKABLE void setIslandBubbleRect(int index, double x, double y, double w, double h);
    Q_INVOKABLE void setKeyboardFocusAllowed(bool allow, bool activateNow = false);
    Q_INVOKABLE void startWindowDrag(QQuickWindow* win);
    Q_INVOKABLE void openContextMenu();
    Q_INVOKABLE void copyText(const QString& text);
    // An extension's files changed: forget the compiled QML nothing uses any more, so its page /
    // window / game is read from disk again when it's rebuilt (call after taking it down). Only
    // what's unused goes: the island's own live objects are untouched.
    Q_INVOKABLE void reloadQml();
    void setEngine(QQmlEngine* engine) { m_engine = engine; }
    // An extension's state from its helper program (`ext.state`): kept per extension, so one
    // helper's updates reach only that extension's QML (extStateChanged(id)).
    Q_INVOKABLE QVariantMap extState(const QString& id) const { return m_extStates.value(id); }
    void setExtState(const QString& id, const QByteArray& jsonUtf8);
    // A Qt message or QML error: if it comes from a loaded extension's folder (its file, or a
    // message naming one of its files), it goes to that extension's log.
    void routeExtLog(const QString& fileUrl, int line, const QString& level, const QString& msg);
    // Each extension's log (Settings → Extensions, docs/extensions/debugging.md): its QML errors and
    // console output, `ext.log`, its helper's output. Kept here, not in the extensions slice: the
    // extension's own QML binds to that slice, so an error re-raised by every slice update would
    // feed itself. Newest last, at most 200 lines: {t, level, text}.
    Q_INVOKABLE QVariantList extLog(const QString& id) const { return m_extLogs.value(id); }
    Q_INVOKABLE int extLogErrors(const QString& id) const { return m_extLogErrors.value(id); }
    Q_INVOKABLE void extLogAdd(const QString& id, const QString& level, const QString& text);
    Q_INVOKABLE void extLogClear(const QString& id);
    // The whole log as text (Copy in Settings)
    Q_INVOKABLE QString extLogText(const QString& id) const;

    void updateSlice(int32_t sliceId, const QByteArray& jsonUtf8);
    void syncTray(bool dndOn, bool caffeineOn);
    void setFastTick(bool fast);
    void setTickMs(int ms);
    void setupTray(const QIcon& icon);
    void notifyReady();

public slots:
    void handleWake();
    void shutdown();

private slots:
    void onPeriodicTick();
    void onHitTestTick();
    void onScreenGeometryChanged();

signals:
    void themeChanged();
    void settingsChanged();
    void islandChanged();
    void activeEventChanged();
    void mediaChanged();
    void timerChanged();
    void todosChanged();
    void shelfChanged();
    void statsChanged();
    void aiChanged();
    void gamesChanged();
    void launcherChanged();
    void wallpapersChanged();
    void windowsChanged();
    void lyricsChanged();
    void calendarChanged();
    void notificationsChanged();
    void extensionsChanged();
    void cursorInsideChanged();
    void cursorBubbleChanged();
    void vizChanged();
    void islandScreenChanged();
    void screensChanged();

    void partyTriggered(int seed);
    void miniPingTriggered(const QString& colorHex);
    void shakeTriggered();
    void focusInputRequested(const QString& target);
    void settingsSearchRequested(const QString& query);
    void extStateChanged(const QString& id);
    void extMessage(const QString& id, const QString& name, const QVariant& data);
    // Coalesced (a game printing every frame wakes the log view at most 4 times a second)
    void extLogChanged(const QString& id);

private:
    void updateClickThrough(bool passThrough);
    // Which screen the island belongs on now (island_window.cpp)
    QScreen* resolveIslandScreen() const;
    void updateIslandScreen();
    // `mouse` / `active`: move to the screen the pointer / the focused window has been on for a moment
    void followScreenTick();
    void watchScreen(QScreen* s);

    FluxRustCallbacks m_cb;
    QVariantMap m_theme;
    QVariantMap m_settings;
    QVariantMap m_island;
    QVariantMap m_activeEvent;
    QVariantMap m_media;
    QVariantMap m_timer;
    QVariantMap m_todos;
    QVariantMap m_shelf;
    QVariantMap m_stats;
    QVariantMap m_ai;
    QVariantMap m_games;
    QVariantMap m_launcher;
    QVariantMap m_wallpapers;
    QVariantMap m_windows;
    QVariantMap m_lyrics;
    QVariantMap m_calendar;
    QVariantMap m_notifications;
    QVariantMap m_extensions;
    QHash<QString, QVariantMap> m_extStates;
    QHash<QString, QVariantList> m_extLogs;
    QHash<QString, int> m_extLogErrors;
    QSet<QString> m_extLogDirty;
    QTimer m_extLogTimer;
    QQmlEngine* m_engine = nullptr;
    QVariantList m_vizLevels;
    bool m_vizLive = false;
    unsigned long long m_lastTopmostMs = 0;
    void* m_fgHook = nullptr; // HWINEVENTHOOK for EVENT_SYSTEM_FOREGROUND

    QPointer<QQuickWindow> m_islandWin;
    // the island's screen (see islandScreen): the slice's `monitor`, and for `mouse` / `active` the
    // screen followed and the one waited on before moving
    QString m_monitorMode;
    QVariantMap m_islandScreen;
    QPointer<QScreen> m_screenNow;
    QPointer<QScreen> m_followScreen;
    QPointer<QScreen> m_pendingScreen;
    unsigned long long m_pendingSinceMs = 0;
    QRectF m_interactiveRect;
    QRectF m_graceRect;
    bool m_hasGraceRect = false;
    bool m_cursorInside = false;
    QRectF m_bubbleRects[2];
    int m_cursorBubble = -1;
    bool m_isClickThrough = false;
    bool m_focusAllowed = false;

    QTimer m_tickTimer;
    QTimer m_hitTimer;

    QSystemTrayIcon* m_tray = nullptr;
    QMenu* m_menu = nullptr;
    QAction* m_dndAction = nullptr;
    QAction* m_caffeineAction = nullptr;
};

extern "C" {
// The build this bridge came from (build.rs: FLUX_BRIDGE_ID): the exe checks it before anything else.
__declspec(dllexport) const char* flux_qt_build_id();
__declspec(dllexport) int flux_qt_run(const FluxRustCallbacks* cb, int32_t renderer_mode);
__declspec(dllexport) void flux_qt_set_slice(int32_t slice_id, const char* json_utf8, size_t json_len);
__declspec(dllexport) void flux_qt_emit_party(int32_t seed);
__declspec(dllexport) void flux_qt_emit_mini_ping(const char* color_utf8, size_t len);
__declspec(dllexport) void flux_qt_emit_shake();
__declspec(dllexport) void flux_qt_emit_focus(const char* target_utf8, size_t len);
__declspec(dllexport) void flux_qt_emit_settings_search(const char* query_utf8, size_t len);
// An extension's helper program: its state (`ext.state`), and a message to its QML.
__declspec(dllexport) void flux_qt_ext_state(const char* id_utf8, size_t id_len, const char* json_utf8, size_t json_len);
__declspec(dllexport) void flux_qt_ext_message(const char* id_utf8, size_t id_len, const char* name_utf8, size_t name_len,
                                               const char* json_utf8, size_t json_len);
// A line for an extension's log (its helper's output, starts and stops). Main thread.
__declspec(dllexport) void flux_qt_ext_log(const char* id_utf8, size_t id_len, const char* level_utf8, size_t level_len,
                                           const char* text_utf8, size_t text_len);
// Saves every visible app window to <dir>/<prefix>-<window>.png (alpha kept, cropped to what is drawn).
__declspec(dllexport) void flux_qt_snap(const char* dir_utf8, size_t dir_len, const char* prefix_utf8, size_t prefix_len);
// Records the island window for `seconds`: <dir>/frame-00001.png … (alpha kept, whole window) and
// <dir>/frames.txt, one "<file> <ms since the start>" line per frame.
__declspec(dllexport) void flux_qt_record(const char* dir_utf8, size_t dir_len, double seconds);
__declspec(dllexport) void flux_qt_sync_tray(bool dnd_on, bool caffeine_on);
__declspec(dllexport) void flux_qt_set_fast_tick(bool fast_16ms);
__declspec(dllexport) void flux_qt_set_tick_ms(int32_t ms);
__declspec(dllexport) void flux_qt_wake();
__declspec(dllexport) void flux_qt_quit();
// Thread-safe: queues the levels to the GUI thread.
__declspec(dllexport) void flux_qt_post_viz(const float* levels, size_t n, bool live);
}
