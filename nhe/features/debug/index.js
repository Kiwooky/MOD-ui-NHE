// SPDX-FileCopyrightText: 2026 New Horizon Electronics
// SPDX-License-Identifier: AGPL-3.0-or-later

/*
 * A layout readout for a phone or tablet, where there's no console: open
 * MOD's page with ?nhe-debug (http://patchbox.local/?nhe-debug) and a small
 * box at the top left shows the window's size, the screen's, the page's
 * scale, NHE's classes, zoom and bar sizes, and the viewport tag. It
 * updates on every resize and turn, and keeps the last few events, each
 * with the size it reported then (iOS reports the old size mid-turn).
 * Also how this page came to be (a reload, a fresh load, Safari restoring
 * it), how long ago, which stylesheets failed to arrive, and the last lines
 * of the page before it (sessionStorage, so a reload that leaves MOD's page
 * unstyled still shows what led up to it). Screens opening and closing are
 * logged too. Tap it to move it to the other corner. Off unless the URL
 * asks for it.
 */
NHE.register('debug', function () {
    if (!/[?&]nhe-debug\b/.test(window.location.search)) return
    var box = document.createElement('pre')
    box.style.cssText = 'position:fixed;left:4px;top:4px;z-index:100000;margin:0;padding:6px 8px;' +
        'background:rgba(0,0,0,.82);color:#9f6;font:11px/1.35 ui-monospace,Menlo,monospace;' +
        'white-space:pre;pointer-events:auto;border-radius:6px;max-width:96vw;overflow:hidden'
    document.body.appendChild(box)
    box.addEventListener('click', function () {
        var right = box.style.right === '4px'
        box.style.right = right ? '' : '4px'
        box.style.left = right ? '4px' : ''
    })

    var KEY = 'nhe.debug-log'
    var log = [], before = []
    try { before = JSON.parse(sessionStorage.getItem(KEY) || '[]') } catch (e) {}
    var save = function () { try { sessionStorage.setItem(KEY, JSON.stringify(log)) } catch (e) {} }
    var nav = (function () {
        var p = window.performance, e = p && p.getEntriesByType && p.getEntriesByType('navigation')[0]
        if (e && e.type) return e.type
        var t = p && p.navigation && p.navigation.type
        return t === 1 ? 'reload' : t === 2 ? 'back_forward' : t === 0 ? 'navigate' : '?'
    })()
    var loaded = Date.now()
    var sheetsText = '', sheetsAt = 0
    var sheets = function () {
        if (Date.now() - sheetsAt < 5000 && sheetsText) return sheetsText
        sheetsAt = Date.now()
        return (sheetsText = sheetsNow())
    }
    var sheetsNow = function () {
        var links = document.querySelectorAll('link[rel=stylesheet]'), bad = []
        for (var i = 0; i < links.length; i++) {
            // a sheet that arrived has .sheet (its rules aren't read: WebKit copies a sheet to give them out)
            if (!links[i].sheet) bad.push((links[i].getAttribute('href') || '').replace(/\?.*$/, '').split('/').slice(-2).join('/'))
        }
        return links.length + ' css' + (bad.length ? ', missing: ' + bad.join(' ') : ', all in')
    }
    var size = function () { return window.innerWidth + 'x' + window.innerHeight }
    var rect = function (sel) {
        var e = document.querySelector(sel)
        if (!e) return '-'
        var r = e.getBoundingClientRect(), cs = getComputedStyle(e)
        if (cs.display === 'none') return 'hidden'
        return Math.round(r.left) + ',' + Math.round(r.top) + ' ' + Math.round(r.width) + 'x' + Math.round(r.height)
    }
    var cls = function (sel) { var e = document.querySelector(sel); return e ? e.className.replace(/nhe-ctl|nhe-menus/g, '').trim() : '-' }
    var show = function () {
        var html = document.documentElement, st = html.style, vv = window.visualViewport
        var meta = document.querySelector('meta[name=viewport]')
        var pv = document.getElementById('performance-view')
        box.textContent = [
            'window ' + size() + '  doc ' + html.clientWidth + 'x' + html.clientHeight,
            'screen ' + screen.width + 'x' + screen.height + '  dpr ' + window.devicePixelRatio,
            'orient ' + (window.matchMedia('(orientation: landscape)').matches ? 'landscape' : 'portrait') +
                (typeof window.orientation === 'number' ? ' (' + window.orientation + ')' : ''),
            'vv ' + (vv ? Math.round(vv.width) + 'x' + Math.round(vv.height) + ' scale ' + vv.scale.toFixed(3) + ' at ' + Math.round(vv.offsetLeft) + ',' + Math.round(vv.offsetTop) : '-'),
            'scroll ' + Math.round(window.scrollX) + ',' + Math.round(window.scrollY) + '  sw ' + html.scrollWidth + 'x' + html.scrollHeight,
            'html ' + html.className.replace(/nhe-/g, ''),
            'zoom ' + st.getPropertyValue('--nhe-zoom') + '  bar ' + st.getPropertyValue('--nhe-bar-zoom'),
            'bars ' + (st.getPropertyValue('--nhe-bars-top') || '-') + ' / ' + (st.getPropertyValue('--nhe-bars-bottom') || '-') +
                '  ui ' + (NHE.uiScaleSetting ? NHE.uiScaleSetting() : '-'),
            'top ' + rect('.nhe-topbar') + ' [' + cls('.nhe-topbar') + ']',
            'bottom ' + rect('.nhe-bottombar') + ' [' + cls('.nhe-bottombar') + ']',
            'gallery ' + (pv && pv.offsetParent ? rect('#performance-view') : 'closed'),
            'meta ' + (meta ? meta.content + (meta.hasAttribute('data-nhe') ? ' (nhe)' : '') : 'none'),
            'page ' + nav + ' ' + Math.round((Date.now() - loaded) / 1000) + 's ago  ' + sheets()
        ].concat(log).concat(before.length ? ['-- before this page:'].concat(before.slice(0, 5)) : []).join('\n')
    }
    var note = function (what) {
        var t = new Date(), stamp = ('0' + t.getSeconds()).slice(-2) + '.' + ('00' + t.getMilliseconds()).slice(-3)
        log.unshift(stamp + ' ' + what + ' ' + size())
        log.length = Math.min(log.length, 8)
        save()
        show()
    }
    window.addEventListener('resize', function (e) { if (e.target === window) note('resize') })
    window.addEventListener('orientationchange', function () {
        note('turn')
        // and how it settles, whether or not more events come
        ;[100, 300, 600, 1000, 2000].forEach(function (ms) { setTimeout(function () { note('+' + ms) }, ms) })
    })
    if (window.visualViewport) window.visualViewport.addEventListener('resize', function () { note('vv') })
    // screens: a settings window, the gallery, the live surface, MOD's windows
    // (their ids), and the viewport tag changing
    var shown = {}
    var watch = function () {
        var list = { gallery: '#performance-view', live: '#nhe-live', settings: '.mod-settings.nhe-settings-on' }
        Object.keys(list).forEach(function (k) {
            var e = document.querySelector(list[k]), on = !!(e && e.offsetParent)
            if (on !== !!shown[k]) { shown[k] = on; note(k + (on ? ' open' : ' closed')) }
        })
        var m = document.querySelector('meta[name=viewport]'), c = m ? m.content : 'none'
        if (c !== shown.meta) { if (shown.meta !== undefined) note('meta ' + c.replace('width=980', '980').replace('viewport-fit=', '')); shown.meta = c }
    }
    setInterval(watch, 1000)
    window.addEventListener('pagehide', function () { note('pagehide') })
    note('load ' + nav)
    setInterval(show, 2000)
    show()
}, { early: true })
