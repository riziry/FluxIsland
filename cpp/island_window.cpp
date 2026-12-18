// How the island window behaves on Windows: registering it (and the auxiliary windows), click-
// through outside the island and its bubbles (hit testing), keyboard focus, staying topmost, the
// click-through overlay windows, and the cursor / screen info QML asks for.
#include "bridge_internal.h"

static bool isCoveredFromAbove(HWND self, const RECT& r);

void IslandBridge::registerIslandWindow(QQuickWindow* win) {
    if (m_islandWin && m_islandWin != win) {
        m_islandWin->removeEventFilter(this);
    }
    m_islandWin = win;
    if (!win) {
        return;
    }
    win->installEventFilter(this);
    win->setColor(Qt::transparent);
    HWND hwnd = reinterpret_cast<HWND>(win->winId());
    if (hwnd) {
        LONG_PTR ex = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
        ex |= WS_EX_TOOLWINDOW | WS_EX_LAYERED | WS_EX_NOACTIVATE;
        ex &= ~WS_EX_APPWINDOW;
        SetWindowLongPtrW(hwnd, GWL_EXSTYLE, ex);
        SetLayeredWindowAttributes(hwnd, 0, 255, LWA_ALPHA);
        m_isClickThrough = false;
        m_focusAllowed = false;

        int cornerNone = 1; // DWMWCP_DONOTROUND so DWM never clips or borders the transparent canvas
        DwmSetWindowAttribute(hwnd, 33, &cornerNone, sizeof(cornerNone));
        BOOL dark = TRUE;
        DwmSetWindowAttribute(hwnd, 20, &dark, sizeof(dark));

        MARGINS margins = {-1, -1, -1, -1};
        DwmExtendFrameIntoClientArea(hwnd, &margins);

        SetWindowPos(
            hwnd,
            HWND_TOPMOST,
            0,
            0,
            0,
            0,
            SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_FRAMECHANGED
        );

        if (m_cb.on_island_hwnd) {
            m_cb.on_island_hwnd(m_cb.user_data, reinterpret_cast<void*>(hwnd));
        }
    }
}

void IslandBridge::registerAuxWindow(const QString& kind, QQuickWindow* win) {
    HWND hwnd = win ? reinterpret_cast<HWND>(win->winId()) : nullptr;
    if (hwnd) {
        BOOL dark = TRUE;
        DwmSetWindowAttribute(hwnd, 20, &dark, sizeof(dark));
        if (kind == QStringLiteral("ai") || kind == QStringLiteral("todo")) {
            // The floating AI chat and To-do draw their own rounded cards (and hand them over from
            // a morph that flies in): the system's rounding and 1 px border around the window showed
            // as a second edge at the corners, and as an empty outline waiting where the card was
            // about to land.
            int cornerNone = 1; // DWMWCP_DONOTROUND
            DwmSetWindowAttribute(hwnd, 33, &cornerNone, sizeof(cornerNone));
            COLORREF noBorder = 0xFFFFFFFE; // DWMWA_COLOR_NONE
            DwmSetWindowAttribute(hwnd, 34, &noBorder, sizeof(noBorder)); // DWMWA_BORDER_COLOR
        } else {
            int cornerRound = 2; // DWMWCP_ROUND
            DwmSetWindowAttribute(hwnd, 33, &cornerRound, sizeof(cornerRound));
        }
    }
    if (m_cb.on_aux_hwnd) {
        QByteArray k = kind.toUtf8();
        m_cb.on_aux_hwnd(m_cb.user_data, k.constData(), static_cast<size_t>(k.size()), reinterpret_cast<void*>(hwnd));
    }
}

void IslandBridge::prepareOverlayWindow(QQuickWindow* win) {
    if (!win) {
        return;
    }
    win->setColor(Qt::transparent);
    HWND hwnd = reinterpret_cast<HWND>(win->winId());
    if (!hwnd) {
        return;
    }
    // Exactly the island's transparency recipe (proven here), plus permanent click-through:
    // the surface only ever draws a card in flight and must never take a click or focus.
    LONG_PTR ex = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
    ex |= WS_EX_TOOLWINDOW | WS_EX_LAYERED | WS_EX_NOACTIVATE | WS_EX_TRANSPARENT;
    ex &= ~WS_EX_APPWINDOW;
    SetWindowLongPtrW(hwnd, GWL_EXSTYLE, ex);
    SetLayeredWindowAttributes(hwnd, 0, 255, LWA_ALPHA);

    int cornerNone = 1; // DWMWCP_DONOTROUND: never clip the card against the surface's corners
    DwmSetWindowAttribute(hwnd, 33, &cornerNone, sizeof(cornerNone));
    MARGINS margins = {-1, -1, -1, -1};
    DwmExtendFrameIntoClientArea(hwnd, &margins);
    SetWindowPos(
        hwnd,
        HWND_TOPMOST,
        0,
        0,
        0,
        0,
        SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_FRAMECHANGED
    );

    // Registered as an aux window so the fullscreen / overlap check never mistakes it for an app.
    if (m_cb.on_aux_hwnd) {
        static const QByteArray kind("motion");
        m_cb.on_aux_hwnd(m_cb.user_data, kind.constData(), static_cast<size_t>(kind.size()), reinterpret_cast<void*>(hwnd));
    }
}

void IslandBridge::raiseOverlayWindow(QQuickWindow* win) {
    if (!win) {
        return;
    }
    HWND hwnd = reinterpret_cast<HWND>(win->winId());
    if (hwnd) {
        SetWindowPos(hwnd, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
    }
}

QPointF IslandBridge::cursorPos() const {
    return QPointF(QCursor::pos());
}

QVariantMap IslandBridge::screenInfoAt(double x, double y) const {
    const QPoint pt(qRound(x), qRound(y));
    QScreen* s = QGuiApplication::screenAt(pt);
    if (!s) {
        s = QGuiApplication::primaryScreen();
    }
    QVariantMap m;
    if (!s) {
        return m;
    }
    const QRect g = s->geometry();
    const QRect a = s->availableGeometry();
    const int probeY = qBound(g.top(), pt.y(), g.bottom());
    auto otherScreenAt = [s](int px, int py) {
        QScreen* n = QGuiApplication::screenAt(QPoint(px, py));
        return n != nullptr && n != s;
    };
    m.insert(QStringLiteral("x"), g.x());
    m.insert(QStringLiteral("y"), g.y());
    m.insert(QStringLiteral("w"), g.width());
    m.insert(QStringLiteral("h"), g.height());
    m.insert(QStringLiteral("ax"), a.x());
    m.insert(QStringLiteral("ay"), a.y());
    m.insert(QStringLiteral("aw"), a.width());
    m.insert(QStringLiteral("ah"), a.height());
    m.insert(QStringLiteral("leftOpen"), !otherScreenAt(g.left() - 2, probeY));
    m.insert(QStringLiteral("rightOpen"), !otherScreenAt(g.right() + 2, probeY));
    return m;
}

// ---- which screen the island is on ---------------------------------------------------------------
//
// The island slice's `monitor` says where the island goes: `primary` (the default), `mouse` (the
// screen the pointer has been on for a moment), `active` (the screen of the window you're working
// in), a number (1 = the leftmost screen), or a screen's name (Settings stores the one picked; part
// of a name works too). A screen that isn't connected falls back to the primary one, and the island
// goes back when it returns. An open island never moves.

// Screens left to right (then top to bottom): how people count them.
static QList<QScreen*> screensLeftToRight() {
    QList<QScreen*> l = QGuiApplication::screens();
    std::stable_sort(l.begin(), l.end(), [](QScreen* a, QScreen* b) {
        const QPoint pa = a->geometry().topLeft();
        const QPoint pb = b->geometry().topLeft();
        return pa.x() != pb.x() ? pa.x() < pb.x() : pa.y() < pb.y();
    });
    return l;
}

// What `monitor` takes to mean this screen: its name, with "#2" … when several screens share it.
static QString screenKey(QScreen* s, const QList<QScreen*>& ordered) {
    const QString name = s->name().trimmed();
    int same = 0;
    int nth = 0;
    for (QScreen* o : ordered) {
        if (o->name().trimmed().compare(name, Qt::CaseInsensitive) == 0) {
            ++same;
            if (o == s) {
                nth = same;
            }
        }
    }
    return same > 1 ? name + QStringLiteral("#") + QString::number(nth) : name;
}

static QScreen* screenForMonitor(HMONITOR mon) {
    if (!mon) {
        return nullptr;
    }
    for (QScreen* s : QGuiApplication::screens()) {
        auto* ni = s->nativeInterface<QNativeInterface::QWindowsScreen>();
        if (ni && ni->handle() == mon) {
            return s;
        }
    }
    return nullptr;
}

// The screen of the window you're working in. None for our own windows (Settings doesn't drag the
// island along), the desktop (it spans every screen) and minimized windows.
static QScreen* screenOfForeground() {
    HWND fg = GetForegroundWindow();
    if (!fg || IsIconic(fg)) {
        return nullptr;
    }
    DWORD pid = 0;
    GetWindowThreadProcessId(fg, &pid);
    if (pid == GetCurrentProcessId()) {
        return nullptr;
    }
    wchar_t cls[32] = {};
    GetClassNameW(fg, cls, 32);
    if (wcscmp(cls, L"Progman") == 0 || wcscmp(cls, L"WorkerW") == 0) {
        return nullptr;
    }
    return screenForMonitor(MonitorFromWindow(fg, MONITOR_DEFAULTTONULL));
}

static bool isFollowMode(const QString& low, bool* mouse) {
    const bool m = low == QStringLiteral("mouse") || low == QStringLiteral("pointer") || low == QStringLiteral("cursor");
    const bool a = low == QStringLiteral("active") || low == QStringLiteral("focus") || low == QStringLiteral("window");
    if (mouse) {
        *mouse = m;
    }
    return m || a;
}

QScreen* IslandBridge::resolveIslandScreen() const {
    QScreen* primary = QGuiApplication::primaryScreen();
    const QString mode = m_monitorMode.trimmed();
    const QString low = mode.toLower();
    if (low.isEmpty() || low == QStringLiteral("primary") || low == QStringLiteral("main")) {
        return primary;
    }
    bool mouse = false;
    if (isFollowMode(low, &mouse)) {
        if (m_followScreen) {
            return m_followScreen.data();
        }
        QScreen* now = mouse ? QGuiApplication::screenAt(QCursor::pos()) : screenOfForeground();
        return now ? now : primary;
    }
    const QList<QScreen*> ordered = screensLeftToRight();
    bool isNum = false;
    const int n = low.toInt(&isNum);
    if (isNum) {
        return (n >= 1 && n <= ordered.size()) ? ordered[n - 1] : primary;
    }
    for (QScreen* s : ordered) {
        if (screenKey(s, ordered).compare(mode, Qt::CaseInsensitive) == 0) {
            return s;
        }
    }
    // a duplicate's "#2" that is gone now, or part of a name ("dell", "laptop panel")
    const QString bare = mode.section(QLatin1Char('#'), 0, 0).trimmed();
    for (QScreen* s : ordered) {
        if (!bare.isEmpty()
            && (s->name().contains(bare, Qt::CaseInsensitive) || s->model().contains(bare, Qt::CaseInsensitive)
                || s->manufacturer().contains(bare, Qt::CaseInsensitive))) {
            return s;
        }
    }
    return primary;
}

void IslandBridge::updateIslandScreen() {
    QScreen* s = resolveIslandScreen();
    m_screenNow = s;
    QVariantMap m;
    if (s) {
        const QList<QScreen*> ordered = screensLeftToRight();
        const QRect g = s->geometry();
        m.insert(QStringLiteral("x"), g.x());
        m.insert(QStringLiteral("y"), g.y());
        m.insert(QStringLiteral("w"), g.width());
        m.insert(QStringLiteral("h"), g.height());
        m.insert(QStringLiteral("name"), s->name());
        m.insert(QStringLiteral("key"), screenKey(s, ordered));
        m.insert(QStringLiteral("number"), ordered.indexOf(s) + 1);
    }
    if (m != m_islandScreen) {
        m_islandScreen = m;
        emit islandScreenChanged();
    }
}

void IslandBridge::watchScreen(QScreen* s) {
    if (!s) {
        return;
    }
    // a resolution or arrangement change moves the island with its screen (a member slot: Qt only
    // allows UniqueConnection with one, and asserts fatally on a lambda)
    connect(s, &QScreen::geometryChanged, this, &IslandBridge::onScreenGeometryChanged, Qt::UniqueConnection);
}

void IslandBridge::onScreenGeometryChanged() {
    updateIslandScreen();
}

QVariantList IslandBridge::screenList() const {
    QVariantList out;
    const QList<QScreen*> ordered = screensLeftToRight();
    QScreen* primary = QGuiApplication::primaryScreen();
    const QString here = m_islandScreen.value(QStringLiteral("key")).toString();
    int number = 0;
    for (QScreen* s : ordered) {
        ++number;
        const QString key = screenKey(s, ordered);
        QVariantMap m;
        m.insert(QStringLiteral("key"), key);
        m.insert(QStringLiteral("name"), s->name().trimmed());
        m.insert(QStringLiteral("number"), number);
        m.insert(QStringLiteral("w"), qRound(s->geometry().width() * s->devicePixelRatio()));
        m.insert(QStringLiteral("h"), qRound(s->geometry().height() * s->devicePixelRatio()));
        m.insert(QStringLiteral("primary"), s == primary);
        m.insert(QStringLiteral("here"), key == here);
        out.append(m);
    }
    return out;
}

void IslandBridge::followScreenTick() {
    bool mouse = false;
    if (!isFollowMode(m_monitorMode.trimmed().toLower(), &mouse)) {
        return;
    }
    QScreen* want = mouse ? QGuiApplication::screenAt(QCursor::pos()) : screenOfForeground();
    // (a gap between screens, our own window, the desktop: stay)
    if (!want || want == m_screenNow) {
        if (want) {
            m_followScreen = want;
        }
        m_pendingScreen = nullptr;
        return;
    }
    // never while the island is open, or while a button is held (a drag on its way somewhere)
    const bool open = m_island.value(QStringLiteral("expanded")).toBool()
        || !m_island.value(QStringLiteral("overlay")).toString().isEmpty();
    const bool held = ((GetAsyncKeyState(VK_LBUTTON) & 0x8000) != 0) || ((GetAsyncKeyState(VK_RBUTTON) & 0x8000) != 0);
    if (open || held) {
        m_pendingScreen = nullptr;
        return;
    }
    const unsigned long long now = GetTickCount64();
    if (m_pendingScreen != want) {
        m_pendingScreen = want;
        m_pendingSinceMs = now;
        return;
    }
    // a moment on the other screen first: passing through on the way somewhere doesn't count
    if (now - m_pendingSinceMs < (mouse ? 350ULL : 200ULL)) {
        return;
    }
    m_followScreen = want;
    m_pendingScreen = nullptr;
    updateIslandScreen();
}

void IslandBridge::setIslandInteractiveRect(double x, double y, double w, double h) {
    QRectF next(x, y, w, h);
    const bool expanded = m_island.value(QStringLiteral("expanded")).toBool();
    if (expanded && m_cursorInside && (next.height() + 2.0 < m_interactiveRect.height() || next.width() + 2.0 < m_interactiveRect.width())) {
        m_graceRect = m_hasGraceRect ? m_graceRect.united(m_interactiveRect).united(next) : m_interactiveRect.united(next);
        m_hasGraceRect = true;
    } else if (!expanded) {
        m_hasGraceRect = false;
    }
    m_interactiveRect = next;
    onHitTestTick();
}

void IslandBridge::setIslandBubbleRect(int index, double x, double y, double w, double h) {
    if (index < 0 || index > 1) {
        return;
    }
    const QRectF next = (w > 0.5 && h > 0.5) ? QRectF(x, y, w, h) : QRectF();
    if (next == m_bubbleRects[index]) {
        return;
    }
    m_bubbleRects[index] = next;
    onHitTestTick();
}

void IslandBridge::setKeyboardFocusAllowed(bool allow, bool activateNow) {
    if (!m_islandWin) {
        return;
    }
    HWND hwnd = reinterpret_cast<HWND>(m_islandWin->winId());
    if (!hwnd) {
        return;
    }
    if (m_focusAllowed != allow) {
        m_focusAllowed = allow;
        LONG_PTR ex = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
        if (allow) {
            ex &= ~WS_EX_NOACTIVATE;
        } else {
            ex |= WS_EX_NOACTIVATE;
        }
        SetWindowLongPtrW(hwnd, GWL_EXSTYLE, ex);
    }
    if (allow && activateNow) {
        updateClickThrough(false);
        AllowSetForegroundWindow(GetCurrentProcessId());
        SetForegroundWindow(hwnd);
        m_islandWin->requestActivate();
    }
}

void IslandBridge::updateClickThrough(bool passThrough) {
    if (!m_islandWin) {
        return;
    }
    HWND hwnd = reinterpret_cast<HWND>(m_islandWin->winId());
    if (!hwnd) {
        return;
    }
    const LONG_PTR cur = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
    LONG_PTR ex = cur | WS_EX_LAYERED;
    if (passThrough) {
        ex |= WS_EX_TRANSPARENT;
    } else {
        ex &= ~WS_EX_TRANSPARENT;
    }
    m_isClickThrough = passThrough;
    if (ex == cur) {
        return;
    }
    const bool relayer = (cur & WS_EX_LAYERED) == 0;
    SetWindowLongPtrW(hwnd, GWL_EXSTYLE, ex);
    if (relayer) {
        SetLayeredWindowAttributes(hwnd, 0, 255, LWA_ALPHA);
    }
}

void IslandBridge::onHitTestTick() {
    // (cheap: a cursor or foreground read and a look through the screens, only in those modes)
    followScreenTick();
    if (!m_islandWin || !m_islandWin->isVisible()) {
        if (m_cursorInside) {
            m_cursorInside = false;
            emit cursorInsideChanged();
        }
        if (m_cursorBubble != -1) {
            m_cursorBubble = -1;
            emit cursorBubbleChanged();
        }
        return;
    }
    if (m_menu && m_menu->isVisible()) {
        updateClickThrough(false);
        return;
    }
    HWND hwnd = reinterpret_cast<HWND>(m_islandWin->winId());
    if (!hwnd) {
        return;
    }
    POINT pt;
    RECT wr;
    if (!GetCursorPos(&pt) || !GetWindowRect(hwnd, &wr)) {
        return;
    }
    double dpr = m_islandWin->effectiveDevicePixelRatio();
    if (dpr <= 0.0) {
        dpr = 1.0;
    }

    auto pointInLogical = [&](const QRectF& r, double padX, double padTop, double padBot) -> bool {
        const double rx = wr.left + (r.x() - padX) * dpr;
        const double ry = wr.top + (r.y() - padTop) * dpr;
        const double rw = (r.width() + padX * 2.0) * dpr;
        const double rh = (r.height() + padTop + padBot) * dpr;
        return pt.x >= rx && pt.x <= rx + rw && pt.y >= ry && pt.y <= ry + rh;
    };

    // The bubbles beside the pill (clock, timer) are hover zones of their own: hovering one stretches
    // it, it never opens the island. Where the island's hover padding reaches over one, the bubble wins.
    int hitBubble = -1;
    for (int i = 0; i < 2; ++i) {
        if (!m_bubbleRects[i].isEmpty() && pointInLogical(m_bubbleRects[i], 3.0, 3.0, 3.0)) {
            hitBubble = i;
            break;
        }
    }
    const bool insideBubble = hitBubble >= 0;
    bool inside = !insideBubble && pointInLogical(m_interactiveRect, 6.0, 10.0, 8.0);
    // Poll fast only while the cursor is on or near the island; far away a slower poll is plenty
    // (the near band switches back to 25 ms long before the pointer can reach the island).
    const bool nearIsland = pointInLogical(m_interactiveRect, 140.0, 40.0, 160.0);
    if (m_hasGraceRect) {
        if (pointInLogical(m_graceRect, 8.0, 10.0, 10.0)) {
            inside = true;
        } else {
            m_hasGraceRect = false;
        }
    }

    if (inside != m_cursorInside) {
        m_cursorInside = inside;
        emit cursorInsideChanged();
    }
    if (hitBubble != m_cursorBubble) {
        m_cursorBubble = hitBubble;
        emit cursorBubbleChanged();
    }

    const bool mouseHeld = ((GetAsyncKeyState(VK_LBUTTON) & 0x8000) != 0)
        || ((GetAsyncKeyState(VK_RBUTTON) & 0x8000) != 0)
        || ((GetAsyncKeyState(VK_MBUTTON) & 0x8000) != 0);
    const bool keepSolid = inside || insideBubble || (mouseHeld && !m_isClickThrough);
    updateClickThrough(!keepSolid);

    // (the far poll also bounds how long anything can sit on top of the island unnoticed)
    const int wantInterval = (inside || insideBubble || nearIsland || mouseHeld || m_hasGraceRect) ? 25 : 50;
    if (m_hitTimer.interval() != wantInterval) {
        m_hitTimer.setInterval(wantInterval);
    }

    // Stay above the taskbar & co. A visible window above us that overlaps the island means
    // z-order churn put something on top (typically the taskbar raising itself when focus returns
    // to it after a click on the island): re-assert at once. Walking the z-order is a few cheap
    // lookups; calling SetWindowPos itself on every poll is what used to cost CPU, so that only
    // happens when needed, plus a slow once-a-second safety net.
    RECT islandRect;
    islandRect.left = wr.left + static_cast<LONG>(m_interactiveRect.x() * dpr);
    islandRect.top = wr.top + static_cast<LONG>(m_interactiveRect.y() * dpr);
    islandRect.right = islandRect.left + static_cast<LONG>(m_interactiveRect.width() * dpr);
    islandRect.bottom = islandRect.top + static_cast<LONG>(m_interactiveRect.height() * dpr);
    if (isCoveredFromAbove(hwnd, islandRect) || GetTickCount64() - m_lastTopmostMs >= 1000) {
        assertTopmost();
    }
}

// True when a visible window of another process sits above `self` in the z-order and overlaps `r`.
// Click-through overlays (WS_EX_TRANSPARENT) and cloaked windows don't block anything, so they
// don't count (and fighting them for the top spot would only cause flicker).
static bool isCoveredFromAbove(HWND self, const RECT& r) {
    const DWORD ownPid = GetCurrentProcessId();
    int guard = 0;
    for (HWND h = GetWindow(self, GW_HWNDPREV); h && guard < 256; h = GetWindow(h, GW_HWNDPREV), ++guard) {
        if (!IsWindowVisible(h)) {
            continue;
        }
        DWORD pid = 0;
        GetWindowThreadProcessId(h, &pid);
        if (pid == ownPid) {
            continue;
        }
        if ((GetWindowLongPtrW(h, GWL_EXSTYLE) & WS_EX_TRANSPARENT) != 0) {
            continue;
        }
        RECT wr2;
        RECT overlap;
        if (!GetWindowRect(h, &wr2) || !IntersectRect(&overlap, &wr2, &r)) {
            continue;
        }
        BOOL cloaked = FALSE;
        if (SUCCEEDED(DwmGetWindowAttribute(h, 14 /* DWMWA_CLOAKED */, &cloaked, sizeof(cloaked))) && cloaked) {
            continue;
        }
        return true;
    }
    return false;
}

void IslandBridge::assertTopmost() {
    if (!m_islandWin) {
        return;
    }
    HWND hwnd = reinterpret_cast<HWND>(m_islandWin->winId());
    if (!hwnd) {
        return;
    }
    m_lastTopmostMs = GetTickCount64();
    SetWindowPos(hwnd, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
}

// Foreground moved to another app (e.g. back to the taskbar after a click on the island): the
// shell may raise that window above us, so climb back right away, and once more a moment later
// for windows that raise themselves a beat after activation.
void IslandBridge::onForegroundChanged() {
    assertTopmost();
    QPointer<IslandBridge> self(this);
    QTimer::singleShot(90, this, [self]() {
        if (self) {
            self->assertTopmost();
        }
    });
}

void CALLBACK fluxForegroundHook(HWINEVENTHOOK, DWORD, HWND, LONG, LONG, DWORD, DWORD) {
    if (g_bridge) {
        g_bridge->onForegroundChanged();
    }
}
