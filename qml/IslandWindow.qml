import QtQuick
import QtQuick.Window
import QtQuick.Effects
import "components"
import "pages"
import "overlays"
import "island"

Window {
    id: islandWin
    readonly property var isl: Backend.island || ({})
    readonly property real uiScale: isl.scale !== undefined ? isl.scale : 1.0
    readonly property bool isExpanded: isl.expanded || false
    readonly property string overlayMode: isl.overlay || ""
    readonly property string closedMode: isl.closedMode || "idle"
    readonly property string currentPage: isl.currentPage || "home"
    readonly property var pagesList: isl.pages || []
    readonly property bool cursorInIsland: Backend.cursorInside || false

    readonly property real animScale: Motion.scale
    // The island's own motion is the `island` moment (Settings → What moves, the config file's
    // `animations`): bouncy or smooth springs, or a glide along a curve when one is set for it.
    readonly property bool springy: Motion.enabled("island") && Motion.style("island") !== "smooth"

    // The screen it sits on (island:monitor; the bridge picks it and follows the pointer or the
    // focused window in those modes), in Qt's own coordinates. Until the bridge says, its own screen.
    // `placed` is where the window is now: a move to another screen waits until the island is out
    // of sight (placeScreen), so the window never jumps with the island showing.
    readonly property var scr: Backend.islandScreen || ({})
    property var placed: ({})
    // (until the window is complete it follows the bridge, so it's built on the right screen)
    property bool placedSet: false
    readonly property var shownScr: placedSet ? placed : scr
    readonly property bool hasScr: shownScr.w !== undefined && shownScr.w > 0
    readonly property real scrX: hasScr ? shownScr.x : (Screen.virtualX || 0)
    readonly property real scrY: hasScr ? shownScr.y : (Screen.virtualY || 0)
    readonly property real scrW: hasScr ? shownScr.w : Screen.width
    readonly property real scrH: hasScr ? shownScr.h : Screen.height

    // ---- moving to another screen (the `screen` moment) --------------------------------------
    // The island rises into the top edge, the window moves while it's out of sight, and it drops
    // onto the new screen (style "fade": it only fades out and in). Sliding the window across the
    // gap would repaint the whole way and jump where two screens' scaling differ.
    // 0 here … 1 gone; the arrival's overshoot dips below 0 for a moment.
    property real travel: 0
    readonly property bool travelFade: Motion.style("screen") === "fade"
    function placeScreen() {
        var next = Backend.islandScreen || ({})
        var same = (next.key || "") === (placed.key || "")
        // a first placement, the same screen resized, or nothing to animate: there at once
        if (!placedSet || !(placed.w > 0) || same || !(next.w > 0) || !visible || !Motion.enabled("screen")) {
            placedSet = true
            travelOut.stop()
            travelIn.stop()
            arriveTimer.stop()
            travel = 0
            placed = next
            return
        }
        // (already on its way out: it lands on whichever screen is wanted when it's gone)
        if (travelOut.running) return
        travelIn.stop()
        arriveTimer.stop()
        travelOut.from = travel
        travelOut.restart()
    }
    Connections {
        target: Backend
        function onIslandScreenChanged() { islandWin.placeScreen() }
    }
    NumberAnimation {
        id: travelOut
        target: islandWin
        property: "travel"
        to: 1
        duration: Motion.dur("screen", 220)
        easing.type: Motion.exit
        onFinished: {
            islandWin.placed = Backend.islandScreen || ({})
            // a frame or two for the window to land (and take the new screen's scale)
            arriveTimer.restart()
        }
    }
    Timer {
        id: arriveTimer
        interval: 48
        onTriggered: {
            travelIn.from = 1
            travelIn.restart()
        }
    }
    NumberAnimation {
        id: travelIn
        target: islandWin
        property: "travel"
        to: 0
        duration: Motion.dur("screen", 520)
        easing: Motion.curve("screen", islandWin.travelFade ? Easing.OutCubic : Easing.OutBack)
    }

    width: 860
    height: 680
    x: Math.round(scrX + (scrW - width) * 0.5 + (isl.offsetX || 0))
    y: scrY
    // (Qt converts the position with the new screen's scale, so a move between screens of different
    // scaling lands where it should; the window's own screen follows)
    onScreenChanged: Backend.dispatch("island:screen", scr.key || "")
    visible: isl.visible !== false
    color: "transparent"
    objectName: "islandWindow"
    title: Backend.appName
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool

    // ========================================================================
    // Target Metrics & VSync 2nd-Order Harmonic Springs
    // ========================================================================
    readonly property real targetW: isl.targetW || 128
    readonly property real targetH: isl.targetH || 34
    readonly property real targetR: isl.cornerR !== undefined ? isl.cornerR : 17
    readonly property real targetEar: isl.earS || 0
    readonly property real targetGap: isl.topGap !== undefined ? isl.topGap : 6

    readonly property bool canLift: !isExpanded && overlayMode === "" && closedMode !== "mini"
    // the pill lifts under the pointer and dips as it's pressed (the `hover` moment)
    readonly property bool hoverLift: canLift && Motion.enabled("hover")
    readonly property real targetScale: (closedTapArea.pressed && hoverLift)
        ? 0.972
        : ((cursorInIsland && hoverLift) ? 1.032 : 1.0)

    property real bodyW: targetW
    property real bodyH: targetH
    property real cornerR: targetR
    property real earS: targetEar
    property real topGap: targetGap
    property real interactScale: 1.0
    // 0 floating pill … 1 notch on the screen edge. Animated, so switching style (or dropping to
    // the mini tab) morphs the silhouette: corners square off as it rises, then shoulders grow.
    readonly property bool attachedTarget: isl.attached || false
    property real att: attachedTarget ? 1.0 : 0.0
    Behavior on att {
        enabled: Motion.enabled("morph")
        NumberAnimation { duration: Motion.dur("morph", 520); easing: Motion.curve("morph", Easing.InOutCubic) }
    }

    property real wVel: 0
    property real hVel: 0
    property real rVel: 0
    property real earVel: 0
    property real gapVel: 0
    property real scaleVel: 0
    // The nudge when a note arrives (the `bump` moment): a spring of its own on top of the hover
    // lift, so it can have its own pace and strength.
    property real bumpS: 0
    property real bumpVel: 0
    readonly property real bodyScale: Math.max(0.85, Math.min(1.15, interactScale + bumpS))

    // Glides: with a curve set for `island` or `pages`, that part moves along the curve for a
    // fixed time instead of on its spring. From / to / progress (1 = arrived) of each.
    readonly property bool islandGlide: Motion.curveSet("island")
    readonly property bool pageGlide: Motion.curveSet("pages")
    property easingCurve islandEase: Motion.curve("island", Easing.OutCubic)
    property easingCurve pageEase: Motion.curve("pages", Easing.OutCubic)
    property var glideFrom: []
    property var glideTo: []
    property real glideT: 1
    property real pageFrom: 0
    property real pageTo: 0
    property real pageT: 1

    // Page Carousel Spring State
    property real pgVal: 0
    property real pgVel: 0
    property real pgTarget: 0
    property string lastSyncedPage: ""
    property string jumpFromKey: ""
    property string jumpToKey: ""
    property real jumpStart: 0
    property real jumpTarget: 0
    property bool pageDragging: false
    property real dragStartPg: 0

    // Non-squashing Expanded / Overlay Stage Dimensions
    property real expStageW: 420
    property real expStageH: 232
    property real shakeX: 0
    property bool dragFilesHover: false
    property bool springsRunning: false

    function modPos(a, n) {
        if (n <= 0) return 0
        return ((a % n) + n) % n
    }

    function pageIndexForKey(key) {
        var list = pagesList
        for (var i = 0; i < list.length; ++i) {
            if (list[i].key === key) return i
        }
        return 0
    }

    function syncCarouselTarget(animate) {
        var n = pagesList.length
        if (n <= 0) return
        var wantIdx = pageIndexForKey(currentPage)
        var loop = Backend.settings.LoopPages !== false

        // Snap (don't slide) while the pages stage isn't on screen yet: when the island opens straight
        // onto a page (hotkey, file drop), the page change and the expand arrive together, and sliding
        // would briefly show the previously open page first.
        if (!animate || !Motion.enabled("pages") || lastSyncedPage === "" || expandedStage.opacity < 0.05) {
            pgVal = wantIdx
            pgTarget = wantIdx
            pgVel = 0
            pageT = 1
            jumpFromKey = ""
            jumpToKey = ""
            lastSyncedPage = currentPage
            return
        }

        if (currentPage === lastSyncedPage) {
            // Page list may have changed order/visibility; snap index cleanly
            pgVal = wantIdx
            pgTarget = wantIdx
            pgVel = 0
            pageT = 1
            jumpFromKey = ""
            return
        }

        var oldKey = lastSyncedPage
        lastSyncedPage = currentPage

        var target = wantIdx
        if (loop && n > 2) {
            var best = wantIdx
            var bestDist = 1e9
            for (var k = -2; k <= 2; ++k) {
                var cand = wantIdx + k * n
                var d = Math.abs(cand - pgVal)
                if (d < bestDist) {
                    bestDist = d
                    best = cand
                }
            }
            target = best
        }

        if (Math.abs(target - pgVal) > 1.05) {
            jumpFromKey = oldKey
            jumpToKey = currentPage
            jumpStart = pgVal
            jumpTarget = target
        } else {
            jumpFromKey = ""
            jumpToKey = ""
        }

        pgTarget = target
        kickSprings()
    }

    // A target moved: what animates heads there (spring or glide), what doesn't is put there.
    function kickSprings() {
        var islandOn = Motion.enabled("island")
        var pagesOn = Motion.enabled("pages")
        var hoverOn = Motion.enabled("hover")
        if (!islandOn) snapIsland()
        else if (islandGlide) startIslandGlide()
        if (!pagesOn) snapPages()
        else if (pageGlide) startPageGlide()
        if (!hoverOn) { interactScale = targetScale; scaleVel = 0 }
        if (!islandOn && !pagesOn && !hoverOn && bumpS === 0 && bumpVel === 0) {
            springsRunning = false
            syncInteractiveRect()
            return
        }
        springsRunning = true
    }

    function snapIsland() {
        bodyW = targetW; wVel = 0
        bodyH = targetH; hVel = 0
        cornerR = targetR; rVel = 0
        earS = targetEar; earVel = 0
        topGap = targetGap; gapVel = 0
        glideT = 1
    }

    function snapPages() {
        if (!pageDragging) { pgVal = pgTarget; pgVel = 0 }
        jumpFromKey = ""
        pageT = 1
    }

    // Starts a glide toward the targets, unless one is already on its way there undisturbed.
    function startIslandGlide() {
        var to = [targetW, targetH, targetR, targetEar, targetGap]
        var cur = [bodyW, bodyH, cornerR, earS, topGap]
        var e = islandEase.valueForProgress(glideT)
        var onCourse = glideTo.length === 5 && glideFrom.length === 5
        for (var i = 0; onCourse && i < 5; ++i) {
            if (Math.abs(to[i] - glideTo[i]) > 0.01
                    || Math.abs(cur[i] - (glideFrom[i] + (glideTo[i] - glideFrom[i]) * e)) > 0.5)
                onCourse = false
        }
        if (onCourse) return
        glideFrom = cur
        glideTo = to
        glideT = 0
        wVel = 0; hVel = 0; rVel = 0; earVel = 0; gapVel = 0
    }

    function startPageGlide() {
        var expected = pageFrom + (pageTo - pageFrom) * pageEase.valueForProgress(pageT)
        if (Math.abs(pgTarget - pageTo) < 1e-4 && Math.abs(pgVal - expected) < 1e-3) return
        pageFrom = pgVal
        pageTo = pgTarget
        pageT = Math.abs(pgTarget - pgVal) < 1e-4 ? 1 : 0
        pgVel = 0
    }

    // The nudge when something arrives; impulse ≈ how hard (Settings → What moves → bump).
    function bumpIsland(impulse) {
        if (!Motion.enabled("bump")) return
        bumpVel += (impulse !== undefined ? impulse : 0.55) * Motion.strength("bump")
        springsRunning = true
    }

    // The open stage's size, read from the slice itself. When a new island slice lands, its
    // derived properties (isExpanded, overlayMode, targetW/H, currentPage) are re-evaluated one at
    // a time and each change handler runs at once, so a handler can see some of them new and some
    // still old. Going from the launcher straight to a page (a timer started from the launcher)
    // left the stage at the launcher's height: the page sat too low and was cut off.
    function syncStageSize() {
        var s = Backend.island || ({})
        if ((s.expanded || false) && (s.overlay || "") === "") {
            expStageW = s.targetW || 128
            expStageH = s.targetH || 34
        }
    }

    onTargetWChanged: {
        syncStageSize()
        syncInteractiveRect()
        kickSprings()
    }
    onTargetHChanged: {
        syncStageSize()
        syncInteractiveRect()
        kickSprings()
    }
    onTargetRChanged: kickSprings()
    onTargetEarChanged: kickSprings()
    onTargetGapChanged: kickSprings()
    onTargetScaleChanged: kickSprings()

    onCurrentPageChanged: {
        syncStageSize()
        syncCarouselTarget(isExpanded && overlayMode === "")
    }

    onPagesListChanged: {
        syncCarouselTarget(false)
    }

    // Where the island's body is on screen (global logical px), for the floating To-do hand-off:
    // the card leaves from this exact shape and is swallowed back into it.
    function bodyGlobalRect() {
        var a = bodyClip.mapToGlobal(0, 0)
        var b = bodyClip.mapToGlobal(bodyClip.width, bodyClip.height)
        var w = b.x - a.x
        var h = b.y - a.y
        var s = w / Math.max(1, bodyClip.width)
        return {
            x: a.x, y: a.y, w: w, h: h,
            r: Math.max(0, Math.min(cornerR * s, w * 0.5, h * 0.5)),
            attached: isl.attached || false,
            ok: islandWin.visible && w > 4 && h > 4
        }
    }

    function screenRect() {
        return { x: scrX, y: scrY, w: scrW, h: scrH }
    }

    // Screen readers (Narrator, NVDA, JAWS) read each note and notification as it comes
    // (events:announce). Never volume or brightness: those come many to a second while dragged.
    // Here, not in EventToast, which is built only when a note first shows.
    readonly property var announceEv: Backend.activeEvent || ({})
    readonly property string announceKey: (announceEv.kind || "") + "|" + (announceEv.title || "") + "|"
        + (announceEv.subtitle || "") + "|" + (announceEv.body || "")
    property string lastAnnounced: ""
    onAnnounceKeyChanged: {
        var e = announceEv
        if (!e.kind || e.kind === "osd" || announceKey === lastAnnounced) return
        lastAnnounced = announceKey
        if (Backend.settings.Announce === false) return
        var words = []
        if (e.kind === "notify" && (e.appName || "").length > 0 && e.appName !== e.title) words.push(e.appName)
        if ((e.title || "").length > 0) words.push(e.title)
        if ((e.subtitle || "").length > 0) words.push(e.subtitle)
        if ((e.body || "").length > 0) words.push(e.body)
        if (words.length > 0) islandContainer.Accessible.announce(words.join(". "))
    }

    onIsExpandedChanged: {
        if (isExpanded) {
            closedPill.endFly()
            syncStageSize()
            syncCarouselTarget(false)
            outlineTop.triggerShine()
        } else {
            leaveCollapseTimer.stop()
            // closing from Home: the hero clock shrinks into the pill's clock
            // (measured on callLater so the pill's size/text bindings have caught up with the new slice)
            if (overlayMode === "" && (isl.closedMode || "idle") === "idle"
                    && Math.abs(pageRelativeOffset("home")) < 0.5 && expandedStage.opacity > 0.5) {
                Qt.callLater(function() { closedPill.flyFrom(expandedStage.homePage.heroClock) })
            }
        }
        syncInteractiveRect()
        kickSprings()
    }

    onOverlayModeChanged: {
        if (overlayMode !== "") {
            outlineTop.triggerShine()
        }
        // an overlay closing into an open page
        syncStageSize()
        syncInteractiveRect()
        kickSprings()
    }

    FrameAnimation {
        id: springDriver
        running: islandWin.springsRunning
        onTriggered: {
            var dt = Math.min(0.05, Math.max(0.001, frameTime))
            var steps = Math.max(1, Math.ceil(dt / 0.004))
            var h = dt / steps

            // Each part moves at its own moment's pace (the speed setting × that moment's pace).
            // A part whose moment is off sits at its target; one with a curve set glides (below).
            var islandOn = Motion.enabled("island")
            var pagesOn = Motion.enabled("pages")
            var islandGliding = islandOn && islandWin.islandGlide
            var pagesGliding = pagesOn && islandWin.pageGlide && !islandWin.pageDragging
            var islandSpring = islandOn && !islandWin.islandGlide
            var pageSpring = pagesOn && !islandWin.pageGlide && !islandWin.pageDragging

            var sc = Math.max(0.3, Motion.pace("island"))
            var sHover = Math.max(0.3, Motion.pace("hover"))
            var sBump = Math.max(0.3, Motion.pace("bump"))
            var sPg = Math.max(0.3, Motion.pace("pages"))
            var calm = islandWin.closedMode === "mini" && !islandWin.isExpanded && islandWin.overlayMode === ""
            var kBase = (calm ? 340.0 : 255.0) / (sc * sc)
            var zW = (islandWin.springy && !calm) ? 0.75 : 1.0
            var zH = Math.min(1.0, zW + 0.06)
            var kH = kBase * 1.18
            var kR = kBase * 1.22
            var zR = Math.min(1.0, zW + 0.14)
            var kY = kBase
            var zY = 0.95
            var kS = 430.0 / (sHover * sHover)
            var zS = islandWin.springy ? 0.82 : 1.0
            var kB = 430.0 / (sBump * sBump)
            var kPg = 295.0 / (sPg * sPg)
            var zPg = islandWin.springy ? 0.86 : 0.96

            var cW = 2.0 * zW * Math.sqrt(kBase)
            var cH = 2.0 * zH * Math.sqrt(kH)
            var cR = 2.0 * zR * Math.sqrt(kR)
            var cY = 2.0 * zY * Math.sqrt(kY)
            var cS = 2.0 * zS * Math.sqrt(kS)
            var cB = 2.0 * zS * Math.sqrt(kB)
            var cPg = 2.0 * zPg * Math.sqrt(kPg)

            var bw = islandWin.bodyW, wv = islandWin.wVel
            var bh = islandWin.bodyH, hv = islandWin.hVel
            var br = islandWin.cornerR, rv = islandWin.rVel
            var be = islandWin.earS, ev = islandWin.earVel
            var bg = islandWin.topGap, gv = islandWin.gapVel
            var bs = islandWin.interactScale, sv = islandWin.scaleVel
            var bb = islandWin.bumpS, bv = islandWin.bumpVel
            var bp = islandWin.pgVal, pv = islandWin.pgVel

            for (var i = 0; i < steps; ++i) {
                if (islandSpring) {
                    wv += (-kBase * (bw - islandWin.targetW) - cW * wv) * h
                    bw += wv * h

                    hv += (-kH * (bh - islandWin.targetH) - cH * hv) * h
                    bh += hv * h

                    rv += (-kR * (br - islandWin.targetR) - cR * rv) * h
                    br += rv * h

                    ev += (-kR * (be - islandWin.targetEar) - cR * ev) * h
                    be += ev * h

                    gv += (-kY * (bg - islandWin.targetGap) - cY * gv) * h
                    bg += gv * h
                }

                sv += (-kS * (bs - islandWin.targetScale) - cS * sv) * h
                bs += sv * h

                bv += (-kB * bb - cB * bv) * h
                bb += bv * h

                if (pageSpring) {
                    pv += (-kPg * (bp - islandWin.pgTarget) - cPg * pv) * h
                    bp += pv * h
                }
            }

            if (islandGliding) {
                // (a curve set while the spring was on its way: the glide picks up from here)
                islandWin.startIslandGlide()
                var gMs = Math.max(1, Motion.dur("island", Motion.tokens.emphasisMs || 520))
                islandWin.glideT = Math.min(1, islandWin.glideT + dt * 1000 / gMs)
                var ge = islandWin.islandEase.valueForProgress(islandWin.glideT)
                var gf = islandWin.glideFrom, gt = islandWin.glideTo
                if (gf.length === 5 && gt.length === 5) {
                    bw = gf[0] + (gt[0] - gf[0]) * ge
                    bh = gf[1] + (gt[1] - gf[1]) * ge
                    br = gf[2] + (gt[2] - gf[2]) * ge
                    be = gf[3] + (gt[3] - gf[3]) * ge
                    bg = gf[4] + (gt[4] - gf[4]) * ge
                }
                wv = 0; hv = 0; rv = 0; ev = 0; gv = 0
            } else if (!islandOn) {
                bw = islandWin.targetW; bh = islandWin.targetH; br = islandWin.targetR
                be = islandWin.targetEar; bg = islandWin.targetGap
                wv = 0; hv = 0; rv = 0; ev = 0; gv = 0
            }
            if (pagesGliding) {
                islandWin.startPageGlide()
                if (islandWin.pageT < 1) {
                    var pMs = Math.max(1, Motion.dur("pages", Motion.tokens.emphasisMs || 520))
                    islandWin.pageT = Math.min(1, islandWin.pageT + dt * 1000 / pMs)
                    bp = islandWin.pageFrom + (islandWin.pageTo - islandWin.pageFrom)
                        * islandWin.pageEase.valueForProgress(islandWin.pageT)
                }
                pv = 0
            } else if (!pagesOn && !islandWin.pageDragging) {
                bp = islandWin.pgTarget; pv = 0
            }

            islandWin.bodyW = Math.max(12, bw); islandWin.wVel = wv
            islandWin.bodyH = Math.max(6, bh); islandWin.hVel = hv
            islandWin.cornerR = Math.max(0, br); islandWin.rVel = rv
            islandWin.earS = Math.max(0, be); islandWin.earVel = ev
            islandWin.topGap = Math.max(0, bg); islandWin.gapVel = gv
            islandWin.interactScale = Math.max(0.85, Math.min(1.15, bs)); islandWin.scaleVel = sv
            islandWin.bumpS = Math.max(-0.15, Math.min(0.15, bb)); islandWin.bumpVel = bv
            if (!islandWin.pageDragging) {
                islandWin.pgVal = bp
                islandWin.pgVel = pv
            }

            // (a glide along an overshooting curve can pass its target mid-way: only its end counts)
            var settled = Math.abs(bw - islandWin.targetW) < 0.12 && Math.abs(wv) < 0.6
                && Math.abs(bh - islandWin.targetH) < 0.12 && Math.abs(hv) < 0.6
                && Math.abs(br - islandWin.targetR) < 0.08 && Math.abs(rv) < 0.4
                && Math.abs(be - islandWin.targetEar) < 0.05 && Math.abs(ev) < 0.3
                && Math.abs(bg - islandWin.targetGap) < 0.08 && Math.abs(gv) < 0.4
                && (!islandGliding || islandWin.glideT >= 1)
                && Math.abs(bs - islandWin.targetScale) < 0.002 && Math.abs(sv) < 0.01
                && Math.abs(bb) < 0.002 && Math.abs(bv) < 0.01
                && (islandWin.pageDragging || (Math.abs(bp - islandWin.pgTarget) < 0.004 && Math.abs(pv) < 0.02
                    && (!pagesGliding || islandWin.pageT >= 1)))

            if (settled) {
                islandWin.bodyW = islandWin.targetW; islandWin.wVel = 0
                islandWin.bodyH = islandWin.targetH; islandWin.hVel = 0
                islandWin.cornerR = islandWin.targetR; islandWin.rVel = 0
                islandWin.earS = islandWin.targetEar; islandWin.earVel = 0
                islandWin.topGap = islandWin.targetGap; islandWin.gapVel = 0
                islandWin.interactScale = islandWin.targetScale; islandWin.scaleVel = 0
                islandWin.bumpS = 0; islandWin.bumpVel = 0
                islandWin.glideT = 1
                if (!islandWin.pageDragging) {
                    var n = islandWin.pagesList.length
                    if (n > 0) {
                        var wrapped = islandWin.modPos(Math.round(islandWin.pgTarget), n)
                        islandWin.pgVal = wrapped
                        islandWin.pgTarget = wrapped
                    } else {
                        islandWin.pgVal = islandWin.pgTarget
                    }
                    islandWin.pgVel = 0
                    islandWin.pageT = 1
                    islandWin.jumpFromKey = ""
                    islandWin.jumpToKey = ""
                }
                if (!islandWin.pageDragging) {
                    islandWin.springsRunning = false
                }
                closedPill.endFly()
            }
            islandWin.syncInteractiveRect()
        }
    }

    Component.onCompleted: {
        placed = Backend.islandScreen || ({})
        placedSet = true
        expStageW = targetW
        expStageH = targetH
        syncCarouselTarget(false)
        Backend.registerIslandWindow(islandWin)
        syncInteractiveRect()
    }

    // Union of live animated rect and target rect so clicks during open/resize never miss!
    function syncInteractiveRect() {
        var curW = (bodyW + earS * 2) * uiScale * bodyScale
        var curH = bodyH * uiScale * bodyScale
        var tgtW = (targetW + targetEar * 2) * uiScale
        var tgtH = targetH * uiScale

        var effW = (isExpanded || overlayMode !== "") ? Math.max(curW, tgtW) : curW
        var effH = (isExpanded || overlayMode !== "") ? Math.max(curH, tgtH) : curH
        var sx = (width - effW) * 0.5
        var sy = Math.min(topGap, targetGap)

        Backend.setIslandInteractiveRect(sx, sy, effW, effH)
        Backend.dispatch("island:rect", { x: sx, y: sy, w: effW, h: effH })
        // the bubbles ride on the body's ends, so they move whenever the body does
        syncBubbleRects()
    }

    onUiScaleChanged: syncInteractiveRect()
    onWidthChanged: syncInteractiveRect()

    readonly property bool wantsFocus: isl.wantsFocus || false
    onWantsFocusChanged: {
        Backend.setKeyboardFocusAllowed(wantsFocus, wantsFocus)
    }

    // ---- Bubbles beside the pill -----------------------------------------------------------------
    // While an activity holds the pill, what it displaced moves to a bubble that splits off it like a
    // drop of liquid (components/LiquidBubble.qml): the clock on the right (music or a timer holds the
    // pill), the timer on the left (it runs while music holds the pill). Hovering a bubble only
    // stretches it to show more; clicking opens its page.
    readonly property bool clockBubbleWanted: (isl.clockBubble || false) && !isExpanded
        && overlayMode === "" && (closedMode === "media" || closedMode === "timer") && pillFormed
    readonly property bool timerBubbleWanted: (isl.timerBubble || false) && !isExpanded
        && overlayMode === "" && closedMode === "media" && pillFormed
    // A bubble splits off only once the pill has (nearly) its shape: coming back from the fullscreen
    // tab, splitting off a sliver still hanging from the edge looked like a block stuck on it.
    readonly property bool pillFormed: Math.abs(att - (attachedTarget ? 1 : 0)) < 0.2
        && bodyH > (isl.pillH || 34) * 0.8
    // which bubble the cursor is on (bridge hit-test): 0 clock, 1 timer, -1 none
    readonly property int cursorBubble: Backend.cursorBubble !== undefined ? Backend.cursorBubble : -1

    // Each bubble is a hover zone of its own (the bridge keeps the window solid over it), armed once
    // the drop is out; it follows the bubble's body as the hover capsule widens it.
    function syncBubbleRects() {
        syncBubbleRect(0, clockBubble, clockBubbleWanted)
        syncBubbleRect(1, timerBubble, timerBubbleWanted)
    }
    function syncBubbleRect(index, bubble, wanted) {
        if (wanted && bubble.out > 0.85) {
            var body = bubble.body
            var a = body.mapToItem(null, 0, 0)
            var b = body.mapToItem(null, body.width, body.height)
            Backend.setIslandBubbleRect(index, a.x, a.y, b.x - a.x, b.y - a.y)
        } else {
            Backend.setIslandBubbleRect(index, 0, 0, 0, 0)
        }
    }
    onClockBubbleWantedChanged: syncBubbleRects()
    onTimerBubbleWantedChanged: syncBubbleRects()

    // Ground-Truth Win32 Hover -> Open & Leave -> Collapse
    onCursorInIslandChanged: {
        Backend.dispatch("island:hover", cursorInIsland)
        if (cursorInIsland) {
            leaveCollapseTimer.stop()
            if (!isExpanded && overlayMode === "") {
                hoverOpenTimer.restart()
            }
        } else {
            hoverOpenTimer.stop()
            if (isExpanded && !(isl.pinned || false) && overlayMode === "") {
                leaveCollapseTimer.restart()
            }
        }
    }

    Connections {
        target: Backend
        function onPartyTriggered(seed) {
            outlineTop.triggerShine()
            islandWin.bumpIsland(0.8)
            // the light show, ending in confetti; with its moment off, only the confetti
            if (Motion.enabled("lightshow")) {
                if (lightShowLoader.item) lightShowLoader.item.start()
                else lightShowLoader.wanted = true
            } else {
                confetti.burst()
            }
        }
        function onMiniPingTriggered(colHex) {
            closedPill.triggerMiniPing(colHex)
        }
        function onShakeTriggered() {
            if (Motion.enabled("shake")) shakeAnim.restart()
        }
        function onActiveEventChanged() {
            if ((Backend.activeEvent.kind || "").length > 0 && !islandWin.isExpanded) {
                islandWin.bumpIsland(0.45)
            }
        }
    }

    // The shake when a countdown ends (the `shake` moment: its pace, curve and strength)
    readonly property real shakeK: Motion.strength("shake")
    SequentialAnimation {
        id: shakeAnim
        loops: 2
        NumberAnimation { target: islandWin; property: "shakeX"; to: -10 * islandWin.shakeK; duration: Motion.dur("shake", 45); easing: Motion.curve("shake", Easing.Linear) }
        NumberAnimation { target: islandWin; property: "shakeX"; to: 10 * islandWin.shakeK; duration: Motion.dur("shake", 60); easing: Motion.curve("shake", Easing.Linear) }
        NumberAnimation { target: islandWin; property: "shakeX"; to: -7 * islandWin.shakeK; duration: Motion.dur("shake", 55); easing: Motion.curve("shake", Easing.Linear) }
        NumberAnimation { target: islandWin; property: "shakeX"; to: 7 * islandWin.shakeK; duration: Motion.dur("shake", 55); easing: Motion.curve("shake", Easing.Linear) }
        NumberAnimation { target: islandWin; property: "shakeX"; to: -3 * islandWin.shakeK; duration: Motion.dur("shake", 50); easing: Motion.curve("shake", Easing.Linear) }
        NumberAnimation { target: islandWin; property: "shakeX"; to: 0; duration: Motion.dur("shake", 45); easing: Motion.curve("shake", Easing.Linear) }
    }

    Timer {
        id: hoverOpenTimer
        interval: Math.max(70, Backend.settings.HoverDelay || 240)
        onTriggered: {
            if (islandWin.cursorInIsland && !islandWin.isExpanded && islandWin.overlayMode === "") {
                Backend.dispatch("island:hoverOpen")
            }
        }
    }

    Timer {
        id: leaveCollapseTimer
        interval: 460
        onTriggered: {
            if (!islandWin.cursorInIsland && islandWin.isExpanded && !(islandWin.isl.pinned || false) && islandWin.overlayMode === "") {
                Backend.dispatch("island:leaveCollapse")
            }
        }
    }

    // How page `key` is built and kept (its default, the user's `pages:build` / `release` /
    // `precompile` over it): { build: "start"|"near"|"visit", release: s, preload, async }.
    // A page not in the list (hidden): the usual.
    readonly property var usualLoad: ({ build: "near", release: 0, preload: true, async: true })
    function pageLoad(key) {
        var list = pagesList
        for (var i = 0; i < list.length; ++i)
            if (list[i].key === key) return list[i].load || usualLoad
        return usualLoad
    }

    // Helper: compute normalized horizontal slot [-N/2 .. +N/2] for page `key`
    function pageRelativeOffset(key) {
        var list = pagesList
        var n = list.length
        if (n <= 0) return key === currentPage ? 0.0 : 9.0
        var idx = -1
        for (var i = 0; i < n; ++i) {
            if (list[i].key === key) { idx = i; break }
        }
        if (idx < 0) {
            return key === currentPage ? 0.0 : 9.0
        }

        if (jumpFromKey !== "" && jumpToKey !== "" && !pageDragging && Math.abs(jumpTarget - jumpStart) > 0.01) {
            var dir = jumpTarget > jumpStart ? 1.0 : -1.0
            var jf = (pgVal - jumpStart) / (jumpTarget - jumpStart)
            if (key === jumpFromKey) return -dir * jf
            if (key === jumpToKey) return dir * (1.0 - jf)
            return 9.0
        }

        var pos = idx - pgVal
        if ((Backend.settings.LoopPages !== false) && n > 2) {
            pos = modPos(pos + n * 0.5, n) - n * 0.5
        }
        return pos
    }

    // ========================================================================
    // Root Keyboard & Visual Scene
    // ========================================================================
    Item {
        id: keyRoot
        anchors.fill: parent
        focus: true

        // moving to another screen (`travel`, see placeScreen): the whole island rises into the top
        // edge as it fades, and drops back in on the new screen. One layer only while it travels, so
        // the shadow doesn't show through the island as both fade.
        readonly property real travelGone: Math.max(0, Math.min(1, islandWin.travel))
        opacity: 1.0 - travelGone
        layer.enabled: islandWin.travel !== 0
        transform: [
            Scale {
                origin.x: keyRoot.width * 0.5
                origin.y: 0
                xScale: islandWin.travelFade ? 1.0 : 1.0 - 0.14 * islandWin.travel
                yScale: xScale
            },
            Translate {
                y: islandWin.travelFade ? 0 : -islandWin.travel * (islandWin.topGap + islandWin.bodyH + 18) * islandWin.uiScale
            }
        ]

        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Escape) {
                Backend.dispatch("island:escape")
                event.accepted = true
                return
            }
            var af = islandWin.activeFocusItem
            var typing = af && (af.toString().indexOf("TextInput") >= 0 || af.toString().indexOf("TextArea") >= 0)
            // ? or F1: every shortcut (again: closed); ? only while not typing
            if ((event.key === Qt.Key_F1 || (event.key === Qt.Key_Question && !typing))
                    && (islandWin.isExpanded || islandWin.overlayMode === "shortcuts")) {
                Backend.dispatch("island:shortcuts")
                event.accepted = true
                return
            }
            if (!islandWin.isExpanded || islandWin.overlayMode !== "") return
            if (typing) return
            if (islandWin.currentPage === "games" && (Backend.games.activeGame || "") !== "") {
                return
            }

            if (event.key === Qt.Key_Left) {
                Backend.dispatch("page:step", { value: -1, swipe: false })
                event.accepted = true
            } else if (event.key === Qt.Key_Right) {
                Backend.dispatch("page:step", { value: 1, swipe: false })
                event.accepted = true
            } else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_8) {
                Backend.dispatch("page:index", event.key - Qt.Key_1)
                event.accepted = true
            } else if (event.key === Qt.Key_Space) {
                Backend.dispatch("island:spaceKey")
                event.accepted = true
            }
        }

        readonly property bool playingGlow: (Backend.theme.extraMotion || false)
            && (Backend.media.playing || false)
            && !islandWin.isExpanded
            && islandWin.overlayMode === ""
            && islandWin.closedMode === "media"
        readonly property bool partyGlow: islandWin.isl.partyActive || false
        readonly property bool showShadow: partyGlow || playingGlow
            || ((Backend.theme.shadows !== false) && (islandWin.isExpanded || islandWin.overlayMode !== "" || islandWin.closedMode === "event"))

        // The secret's light show (island/LightShow.qml), built only while one plays. Declared
        // before the island so its beams come out from under the island's bottom edge; the island's
        // rim and halo follow it (outlineTop.rim, the shadow's color).
        readonly property var show: lightShowLoader.item
        Loader {
            id: lightShowLoader
            property bool wanted: false
            anchors.fill: parent
            source: wanted ? "island/LightShow.qml" : ""
            onLoaded: {
                item.originX = Qt.binding(function() { return keyRoot.width * 0.5 + islandWin.shakeX })
                item.originY = Qt.binding(function() { return islandContainer.y + islandContainer.height * islandWin.uiScale * islandWin.bodyScale })
                item.islandW = Qt.binding(function() { return islandWin.bodyW * islandWin.uiScale })
                item.start()
            }
        }
        Connections {
            target: lightShowLoader.item
            // the island dances a little on each beat, and jolts with the thunder
            function onBeat(n) { islandWin.bumpIsland(0.16) }
            function onStrike() { islandWin.bumpIsland(0.5) }
            // the beams have met: the confetti cannon, in the rig's colors
            function onFinale() {
                confetti.burst(lightShowLoader.item.confettiColors)
                outlineTop.triggerShine()
                islandWin.bumpIsland(0.8)
            }
            // let it go (after its own signal has returned)
            function onFinished() { Qt.callLater(function() { lightShowLoader.wanted = false }) }
        }

        // Main Scaled & Spring-Animated Island Container
        Item {
            id: islandContainer
            Accessible.role: Accessible.Grouping
            Accessible.name: Backend.appName
            width: islandWin.bodyW + islandWin.earS * 2
            height: islandWin.bodyH
            x: (parent.width - width) * 0.5 + islandWin.shakeX
            y: islandWin.topGap

            transform: Scale {
                origin.x: islandContainer.width * 0.5
                origin.y: 0
                xScale: islandWin.uiScale * islandWin.bodyScale
                yScale: islandWin.uiScale * islandWin.bodyScale
            }

            // Soft drop shadow / playing aura / party halo.
            // An analytic rounded-rect shadow (one quad, one shader). It replaces a MultiEffect blur that
            // re-ran its whole blur chain on every frame the bars moved: ~8% of a CPU core while music
            // played, for the same look.
            RectangularShadow {
                readonly property bool glow: keyRoot.partyGlow || keyRoot.playingGlow
                readonly property real topSq: Math.max(0, Math.min(1, islandWin.att * 2))
                visible: opacity > 0.01
                x: islandWin.earS
                y: 0
                width: islandWin.bodyW
                height: islandWin.bodyH
                radius: Math.min(islandWin.cornerR, width * 0.5, height * 0.5)
                topLeftRadius: radius * (1 - topSq)
                topRightRadius: radius * (1 - topSq)
                bottomLeftRadius: radius
                bottomRightRadius: radius
                // during the light show the halo takes the beat's color and swells with it
                readonly property real showGlow: keyRoot.show ? keyRoot.show.glow : 0
                blur: glow ? 22 + 10 * showGlow : 26
                spread: glow ? 2.5 + 5 * showGlow : 0
                offset: Qt.vector2d(0, glow ? 2 : 8)
                color: {
                    if (keyRoot.partyGlow && keyRoot.show) {
                        var c = keyRoot.show.glowColor
                        return Qt.rgba(c.r, c.g, c.b, 0.85)
                    }
                    if (keyRoot.partyGlow) return "#d9a78bfa"
                    if (keyRoot.playingGlow) return Backend.media.artColor || "#800a84ff"
                    return "#96000000"
                }
                opacity: keyRoot.showShadow ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: Motion.ms(240); easing.type: Motion.enter } }
                Behavior on color { ColorAnimation { duration: Motion.ms(400) } }
            }

            // Bubbles beside the pill (components/LiquidBubble.qml). Declared before the body so they
            // sit *under* it: each separates from its end of the pill like a drop of liquid and
            // merges back the same way.
            // The clock, on the right, while music or a timer holds the pill
            ClockBubble {
                id: clockBubble
                wanted: islandWin.clockBubbleWanted
                hovered: islandWin.cursorBubble === 0
                animScale: Motion.pace("bubbles")
                springy: islandWin.springy
                // never taller than the pill: it shrinks with it as the pill tucks into the tab
                h: Math.min(islandWin.isl.pillH || 34, islandWin.bodyH)
                capR: Math.min(islandWin.bodyH * 0.5, islandWin.cornerR)
                capCx: islandWin.earS + islandWin.bodyW - capR
                capCy: islandWin.bodyH * 0.5
                capsuleStyle: islandWin.cornerR >= islandWin.bodyH * 0.45
                notchStyle: islandWin.att > 0.5 && islandWin.earS > 0.05
                tuck: islandWin.closedMode === "mini"
                earS: islandWin.earS
                cornerRadius: Math.max(6, islandWin.cornerR)
                hour: islandWin.isl.bubbleHour || ""
                minute: islandWin.isl.bubbleMinute || ""
                weekday: islandWin.isl.bubbleWeekday || ""
                day: islandWin.isl.bubbleDay || ""
                weather: (islandWin.isl.home || ({})).weather || ({})
                onClicked: Backend.dispatch("island:openPage", "home")
                onOutChanged: islandWin.syncBubbleRects()
                onPeekChanged: islandWin.syncBubbleRects()
            }
            // The timer, on the left, while it runs under music
            TimerBubble {
                id: timerBubble
                wanted: islandWin.timerBubbleWanted
                hovered: islandWin.cursorBubble === 1
                animScale: Motion.pace("bubbles")
                springy: islandWin.springy
                // never taller than the pill: it shrinks with it as the pill tucks into the tab
                h: Math.min(islandWin.isl.pillH || 34, islandWin.bodyH)
                capR: Math.min(islandWin.bodyH * 0.5, islandWin.cornerR)
                capCx: islandWin.earS + capR
                capCy: islandWin.bodyH * 0.5
                capsuleStyle: islandWin.cornerR >= islandWin.bodyH * 0.45
                notchStyle: islandWin.att > 0.5 && islandWin.earS > 0.05
                tuck: islandWin.closedMode === "mini"
                earS: islandWin.earS
                cornerRadius: Math.max(6, islandWin.cornerR)
                onClicked: Backend.dispatch("island:openPage", "timer")
                onOutChanged: islandWin.syncBubbleRects()
                onPeekChanged: islandWin.syncBubbleRects()
            }

            // Right-Click Context Menu & Middle-Click Play/Pause Anywhere on Island
            TapHandler {
                acceptedButtons: Qt.RightButton
                onTapped: Backend.openContextMenu()
            }

            TapHandler {
                acceptedButtons: Qt.MiddleButton
                onTapped: Backend.dispatch("island:middleClick")
            }

            // Precision Touchpad Horizontal Swipe, Shift+Wheel Page Flip, & Closed Vertical Scroll Volume
            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                property real hAcc: 0
                property double lastSwipeMs: 0
                property double lastEventMs: 0
                onWheel: function(event) {
                    var nowMs = Date.now()
                    if (nowMs - lastEventMs > 180) {
                        hAcc = 0
                    }
                    lastEventMs = nowMs

                    var dx = event.pixelDelta.x !== 0 ? event.pixelDelta.x * 1.4 : event.angleDelta.x
                    var dy = event.pixelDelta.y !== 0 ? event.pixelDelta.y * 1.4 : event.angleDelta.y

                    // Shift + vertical mouse wheel flips pages when expanded
                    if (islandWin.isExpanded && islandWin.overlayMode === "" && (event.modifiers & Qt.ShiftModifier) && Math.abs(dy) > 0) {
                        if (nowMs - lastSwipeMs > 220) {
                            lastSwipeMs = nowMs
                            Backend.dispatch("page:step", { value: dy > 0 ? -1 : 1, swipe: false })
                        }
                        event.accepted = true
                        return
                    }

                    // Horizontal two-finger touchpad swipe or tilt wheel
                    if (Math.abs(dx) > Math.abs(dy) * 1.15 && Math.abs(dx) > 0) {
                        if ((hAcc > 0 && dx < 0) || (hAcc < 0 && dx > 0)) {
                            hAcc = 0
                        }
                        hAcc += dx
                        if (Math.abs(hAcc) >= 52 && nowMs - lastSwipeMs > 260) {
                            lastSwipeMs = nowMs
                            var step = hAcc > 0 ? -1 : 1
                            hAcc = 0
                            Backend.dispatch("page:step", { value: step, swipe: true })
                        }
                        event.accepted = true
                        return
                    }

                    // Closed pill vertical wheel adjusts system volume
                    if (!islandWin.isExpanded && islandWin.overlayMode === "" && event.angleDelta.y !== 0) {
                        Backend.dispatch("island:wheelVolume", event.angleDelta.y > 0 ? 1 : -1)
                        event.accepted = true
                    }
                }
            }

            // 1. Vector Notch / Pill Background Fill
            IslandShape {
                id: silhouetteFill
                bodyW: islandWin.bodyW
                bodyH: islandWin.bodyH
                cornerR: islandWin.cornerR
                earS: islandWin.earS
                att: islandWin.att
                showFill: true
                showOutline: false
            }

            // Rounded Mask Source for `bodyClip` so album art & sliding pages never bleed square corners
            Item {
                id: bodyMaskSource
                width: Math.max(1, Math.round(islandWin.bodyW))
                height: Math.max(1, Math.round(islandWin.bodyH))
                layer.enabled: true
                visible: false

                Rectangle {
                    anchors.fill: parent
                    radius: Math.min(islandWin.cornerR, width * 0.5, height * 0.5)
                    color: "#ffffff"
                }
                // Keep top corners square when attached to top screen edge so notch shoulders stay flush
                Rectangle {
                    visible: islandWin.att > 0.5
                    width: parent.width
                    height: Math.min(parent.height, islandWin.cornerR)
                    anchors.top: parent.top
                    color: "#ffffff"
                }
            }

            // 2. Inner Rounded-Clipped Content Body
            Item {
                id: bodyClip
                x: islandWin.earS
                y: 0
                width: islandWin.bodyW
                height: islandWin.bodyH
                clip: true

                // The rounded mask renders the whole body into a texture every frame. The settled closed
                // pill keeps its content inside its own rounded ends, so it only needs the cheap rectangular
                // clip; the mask comes back for anything that can overflow a corner (open pages, overlays,
                // and the morph in between).
                layer.enabled: islandWin.isExpanded || islandWin.overlayMode !== "" || islandWin.springsRunning
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: bodyMaskSource
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }

                // Ambient Blurred Album Art (smoothly weighted on Media + subtle aurora on Home!)
                // A new song's glow fades in over the old one (the `track` moment) instead of the
                // whole island switching color at once.
                Item {
                    id: ambient
                    // On Home the song's glow shows only while it plays: it fades in as the song
                    // starts and out as it pauses (it used to switch on and off at once).
                    property real playGlow: (Backend.media.playing || false) ? 1.0 : 0.0
                    Behavior on playGlow {
                        id: playGlowFade
                        enabled: Motion.enabled("track")
                        // in like a light warming up, out a little quicker (keyed on where it's
                        // going, not on `playing`: binding order)
                        NumberAnimation {
                            duration: playGlowFade.targetValue > 0.5 ? Motion.dur("track", 900) : Motion.dur("track", 650)
                            easing.type: Motion.move
                        }
                    }
                    readonly property real mediaProx: {
                        if (!islandWin.isExpanded || islandWin.overlayMode !== "") return 0.0
                        var dMedia = Math.abs(islandWin.pageRelativeOffset("media"))
                        var dHome = Math.abs(islandWin.pageRelativeOffset("home"))
                        var mWeight = Math.max(0.0, 1.0 - dMedia)
                        var hWeight = playGlow * Math.max(0.0, 1.0 - dHome) * 0.42
                        return Math.max(mWeight, hWeight)
                    }
                    readonly property string src: Backend.media.ambientUrl || ""
                    readonly property bool wanted: (Backend.theme.ambientMedia !== false) && mediaProx > 0.01
                    property Image front: ambA
                    property Image back: ambB
                    visible: wanted && (front.opacity > 0.01 || back.opacity > 0.01)
                    anchors.fill: parent
                    anchors.margins: -32
                    opacity: 0.42 * mediaProx * expandedStage.opacity
                    // Faded as one picture while two are stacked: without the layer the 0.42 would
                    // apply to each on its own, the old glow would show through the new one, and
                    // vanish with a jump when it's cleared.
                    layer.enabled: ambFade.running

                    onSrcChanged: swap()
                    Component.onCompleted: swap()
                    // A fade already going finishes first and the newest glow follows it, so
                    // skipping quickly through songs never makes the glow jump.
                    property bool swapPending: false
                    // A moment with no song (players switching songs can report nothing in
                    // between) keeps the last glow up a little while, as the Media page keeps the
                    // last song's title and artwork.
                    property double blankSince: 0
                    Timer {
                        id: ambBlankHold
                        onTriggered: ambient.swap()
                    }
                    function swap() {
                        if (ambFade.running) {
                            swapPending = true
                            return
                        }
                        var show = src.length > 0
                        var had = front.opacity > 0.01 && front.source.toString().length > 0
                        if (show) {
                            blankSince = 0
                            ambBlankHold.stop()
                        }
                        if (front.source.toString() === src && (show ? front.opacity > 0.99 : !had))
                            return
                        if (!show && had && wanted && !(Backend.media.hasMedia || false)) {
                            if (blankSince === 0)
                                blankSince = Date.now()
                            var left = 700 - (Date.now() - blankSince)
                            if (left > 0) {
                                ambBlankHold.interval = left
                                ambBlankHold.restart()
                                return
                            }
                        }
                        blankSince = 0
                        ambBlankHold.stop()
                        if (wanted && Motion.enabled("track") && (had || show)) {
                            // the new glow fades in on top of the old one, which goes once it's
                            // covered (two half-faded layers would dim the island in between);
                            // no new glow: the old one fades out
                            var incoming = back
                            var outgoing = front
                            incoming.source = src
                            incoming.opacity = 0
                            incoming.z = 1
                            outgoing.z = 0
                            front = incoming
                            back = outgoing
                            ambIn.to = show ? 1 : 0
                            ambOut.to = show ? outgoing.opacity : 0
                            ambFade.start()
                        } else {
                            front.source = src
                            front.opacity = show ? 1 : 0
                            back.opacity = 0
                            back.source = ""
                        }
                    }
                    ParallelAnimation {
                        id: ambFade
                        NumberAnimation { id: ambIn; target: ambient.front; property: "opacity"; duration: Motion.dur("track", 700); easing.type: Motion.move }
                        NumberAnimation { id: ambOut; target: ambient.back; property: "opacity"; duration: Motion.dur("track", 700); easing.type: Motion.move }
                        onFinished: {
                            ambient.back.opacity = 0
                            ambient.back.source = ""
                            if (ambient.swapPending) {
                                ambient.swapPending = false
                                ambient.swap()
                            }
                        }
                    }

                    Image {
                        id: ambA
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectCrop
                        cache: false
                        opacity: 0
                    }
                    Image {
                        id: ambB
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectCrop
                        cache: false
                        opacity: 0
                    }
                }

                // Subtle Top Ambient Aurora Sheen Inside Expanded Island
                // Only while open: a tall closed toast (welcome is 76 px) settles onto the cheap square
                // clip, and this sheen's square corners then showed as a pale haze past the rounded body.
                Rectangle {
                    visible: islandWin.bodyH > 60 && (islandWin.isExpanded || islandWin.overlayMode !== "")
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 64
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#0effffff" }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }

                // ============================================================
                // Stage A: Closed Base Pill (`idle`, `media`, `timer`, `dual`, `mini`)
                // ============================================================
                ClosedPill {
                    id: closedPill
                    readonly property bool active: !islandWin.isExpanded && islandWin.overlayMode === "" && islandWin.closedMode !== "event"
                    // Pinned to the top at its closed size: while the body springs shut around it, the
                    // content already sits where it will land instead of riding up from the middle.
                    width: islandWin.targetW
                    height: islandWin.targetH
                    springH: islandWin.bodyH
                    restH: islandWin.targetH
                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: opacity > 0.01
                    opacity: active ? 1.0 : 0.0
                    scale: active ? 1.0 : 0.92
                    // leave fast (so it never ghosts over the opening stage), arrive a touch slower
                    // arrival is short enough to cross-fade with the Home clock it takes over from
                    Behavior on opacity { NumberAnimation { duration: closedPill.active ? Motion.ms(150) : Motion.ms(75); easing.type: Motion.enter } }
                    Behavior on scale { NumberAnimation { duration: Motion.ms(180); easing.type: Motion.enter } }
                }

                // ============================================================
                // Stage B: Closed Event Toast (`osd`, `charging`, `track`, `notify`, `welcome`, `drop`, `system`)
                // ============================================================
                EventToast {
                    id: eventToast
                    readonly property bool active: !islandWin.isExpanded && islandWin.overlayMode === "" && islandWin.closedMode === "event"
                    width: active ? islandWin.targetW : Math.max(260, islandWin.bodyW)
                    height: active ? islandWin.targetH : Math.max(44, islandWin.bodyH)
                    anchors.centerIn: parent
                    visible: opacity > 0.01
                    opacity: active ? 1.0 : 0.0
                    // the card itself comes in with the `notifications` moment too ("fade": no scale)
                    scale: (active || !slideIn) ? 1.0 : 0.94
                    Behavior on opacity { NumberAnimation { duration: eventToast.active ? Motion.dur("notifications", 190) : Motion.dur("notifications", 85); easing.type: Motion.enter } }
                    Behavior on scale { NumberAnimation { duration: Motion.dur("notifications", 220); easing: Motion.curve("notifications", Easing.OutQuint) } }
                }

                // Closed Island Click Target
                MouseArea {
                    id: closedTapArea
                    anchors.fill: parent
                    visible: !islandWin.isExpanded && islandWin.overlayMode === ""
                    z: -1
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Backend.dispatch("island:click")
                }

                TapHandler {
                    enabled: !islandWin.isExpanded && islandWin.overlayMode === ""
                        && (islandWin.closedMode !== "event" || (Backend.activeEvent.kind || "") !== "osd")
                    acceptedButtons: Qt.LeftButton
                    onTapped: Backend.dispatch("island:click")
                }

                // The open island, clicked where there's no control: it takes the keyboard, so ← →,
                // 1–8, Space, ? and F1 reach it after a hover opened it (a hover never takes it, and
                // a button pressed doesn't either: playing a song mustn't steal your typing). The
                // press goes on (not accepted), so a page swipe still starts from here.
                MouseArea {
                    anchors.fill: parent
                    visible: islandWin.isExpanded && islandWin.overlayMode === ""
                    z: -1
                    onPressed: function(mouse) {
                        Backend.setKeyboardFocusAllowed(true, true)
                        keyRoot.forceActiveFocus()
                        mouse.accepted = false
                    }
                }

                // ============================================================
                // Stage C: Expanded Pages Carousel + Interactive Drag + PageDock
                // (island/ExpandedStage.qml)
                // ============================================================
                ExpandedStage {
                    id: expandedStage
                    win: islandWin
                }

                // ============================================================
                // Stage D: Overlays (`Launcher` & `Wallpaper Picker`)
                // ============================================================
                // Built when first needed: the launcher at the first Alt+Space (at once: it takes
                // the keyboard right away) or by the background preload a few seconds after start
                // (across frames); the wallpaper picker when first opened. Then kept. Named by file,
                // not written inline, so neither is compiled at start either.
                Loader {
                    id: launcherLoader
                    readonly property bool shown: islandWin.overlayMode === "launcher"
                    property bool wanted: false
                    onShownChanged: if (shown) wanted = true
                    width: 568
                    height: shown ? islandWin.targetH : 452
                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: opacity > 0.01
                    opacity: shown ? 1.0 : 0.0
                    scale: shown ? Math.min(1.0, islandWin.bodyW / 568.0) : 0.95
                    Behavior on opacity { NumberAnimation { duration: Motion.ms(180); easing.type: Motion.enter } }
                    asynchronous: !shown
                    source: (shown || wanted) ? "overlays/LauncherOverlay.qml" : ""
                    Timer {
                        interval: 3500
                        running: Backend.settings.PagePreload !== false
                        onTriggered: launcherLoader.wanted = true
                    }
                }

                Loader {
                    readonly property bool shown: islandWin.overlayMode === "wallpaper"
                    property bool wanted: false
                    onShownChanged: if (shown) wanted = true
                    width: 668
                    height: 480
                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: opacity > 0.01
                    opacity: shown ? 1.0 : 0.0
                    scale: shown ? Math.min(1.0, islandWin.bodyW / 668.0) : 0.95
                    Behavior on opacity { NumberAnimation { duration: Motion.ms(180); easing.type: Motion.enter } }
                    source: (shown || wanted) ? "overlays/WallpaperOverlay.qml" : ""
                }

                // every shortcut (? / F1, the menu, --ipc shortcuts): built when first asked for
                Loader {
                    readonly property bool shown: islandWin.overlayMode === "shortcuts"
                    property bool wanted: false
                    onShownChanged: if (shown) wanted = true
                    width: 560
                    height: 456
                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: opacity > 0.01
                    opacity: shown ? 1.0 : 0.0
                    scale: shown ? Math.min(1.0, islandWin.bodyW / 560.0) : 0.95
                    Behavior on opacity { NumberAnimation { duration: Motion.ms(180); easing.type: Motion.enter } }
                    source: (shown || wanted) ? "overlays/ShortcutsOverlay.qml" : ""
                }

                // Incoming File Drag-and-Drop Overlay Ring & DropArea
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 6
                    radius: Math.max(10, islandWin.cornerR - 6)
                    visible: islandWin.dragFilesHover && islandWin.isExpanded
                    color: Backend.theme.accentSoft || "#330a84ff"
                    border.width: 2
                    border.color: Backend.theme.accent || "#0a84ff"
                    z: 30

                    Text {
                        anchors.centerIn: parent
                        text: (islandWin.isExpanded && islandWin.currentPage === "ai")
                            ? "Drop image to attach to AI chat"
                            : "Drop files to add to Shelf"
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Backend.theme.text || "#f5f5f7"
                    }
                }

                // The island reshapes when a drag starts (collapses to the "Drop to add to Shelf" hint),
                // which can fire a spurious exit: only report a leave that lasts.
                Timer {
                    id: dragLeaveTimer
                    interval: 250
                    onTriggered: Backend.dispatch("island:dragLeave")
                }

                DropArea {
                    anchors.fill: parent
                    onEntered: function(drag) {
                        if (drag.hasUrls) {
                            islandWin.dragFilesHover = true
                            drag.accept(Qt.CopyAction)
                            if (dragLeaveTimer.running) {
                                dragLeaveTimer.stop()
                                return
                            }
                            var images = drag.urls.length > 0
                            for (var i = 0; i < drag.urls.length; ++i) {
                                if (!/\.(png|jpe?g|gif|webp|bmp)$/i.test(drag.urls[i].toString())) { images = false; break }
                            }
                            Backend.dispatch("island:dragEnter", images)
                        }
                    }
                    onExited: {
                        islandWin.dragFilesHover = false
                        dragLeaveTimer.restart()
                    }
                    onDropped: function(drop) {
                        islandWin.dragFilesHover = false
                        dragLeaveTimer.stop()
                        if (drop.hasUrls) {
                            var list = []
                            for (var i = 0; i < drop.urls.length; ++i) {
                                list.push(drop.urls[i].toString())
                            }
                            Backend.dispatch("island:dropFiles", { paths: list })
                            drop.accept(Qt.CopyAction)
                        }
                    }
                }
            }

            // 3. Crisp Outline & Shine Sweep Rendered ABOVE Content
            IslandShape {
                id: outlineTop
                bodyW: islandWin.bodyW
                bodyH: islandWin.bodyH
                cornerR: islandWin.cornerR
                earS: islandWin.earS
                att: islandWin.att
                showFill: false
                showOutline: true
                // the light show: the rim lit in the rig's color, a spot running round it
                rim: keyRoot.show ? keyRoot.show.rim : 0
                rimColor: keyRoot.show ? keyRoot.show.rimColor : "white"
                rimAngle: keyRoot.show ? keyRoot.show.rimAngle : 0
                z: 20
            }
        }

        // Easter Egg Confetti Layer
        ConfettiOverlay {
            id: confetti
            anchors.fill: parent
            originX: parent.width * 0.5
            originY: islandContainer.y + islandContainer.height * islandWin.uiScale
            z: 50
        }
    }
}
