// SPDX-FileCopyrightText: 2026 New Horizon Electronics
// SPDX-License-Identifier: AGPL-3.0-or-later

/*
 * A layout readout for a phone or tablet, where there's no console: open
 * MOD's page with ?nhe-debug (http://patchbox.local/?nhe-debug) and a small
 * box at the top left shows the window's size, the screen's, the page's
 * scale, NHE's classes, zoom and bar sizes, and the viewport tag. It
 * updates on every resize and turn, and keeps the last few events, each
 * with the size it reported then (iOS reports the old size mid-turn).
 * Tap it to move it to the other corner. Off unless the URL asks for it.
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

    var log = []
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
            'meta ' + (meta ? meta.content + (meta.hasAttribute('data-nhe') ? ' (nhe)' : '') : 'none')
        ].concat(log).join('\n')
    }
    var note = function (what) {
        var t = new Date(), stamp = ('0' + t.getSeconds()).slice(-2) + '.' + ('00' + t.getMilliseconds()).slice(-3)
        log.unshift(stamp + ' ' + what + ' ' + size())
        log.length = Math.min(log.length, 8)
        show()
    }
    window.addEventListener('resize', function (e) { if (e.target === window) note('resize') })
    window.addEventListener('orientationchange', function () {
        note('turn')
        // and how it settles, whether or not more events come
        ;[100, 300, 600, 1000, 2000].forEach(function (ms) { setTimeout(function () { note('+' + ms) }, ms) })
    })
    if (window.visualViewport) window.visualViewport.addEventListener('resize', function () { note('vv') })
    setInterval(show, 1000)
    show()
}, { early: true })
