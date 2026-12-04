// SPDX-FileCopyrightText: 2026 New Horizon Electronics
// SPDX-License-Identifier: AGPL-3.0-or-later

/*
 * NHE loader: the only file MOD's index.html points at.
 *
 *   <script type="text/javascript" src="nhe/loader.js?v=<version>"></script>
 *
 * Keep this file small and stable. MOD's server tells browsers to cache
 * static files for a year, so the loader asks for version.json fresh on
 * every page load and uses that version to fetch everything else. The
 * loader itself is fetched anew because device/install.sh (run by every
 * deploy) writes the deploy's version into the tag's ?v=: without that, a
 * browser kept its old loader, and a feature added to the list below never
 * loaded.
 *
 * Features are listed below. Each can be switched off with a MOD preference
 * "nhe-<id>" = "false" (the same store as Settings' "Show MOD Labs plugins").
 *
 * boot.css (linked in <head> by install.sh) hides MOD's page until NHE has
 * started: this file sets html.nhe-ready once the features have run, or
 * at once if it can't get going. A feature registered with { early: true }
 * starts as soon as MOD's page exists, without waiting for the pedalboard
 * (the connection screen: MOD may never get that far).
 *
 * Plain ES5 on purpose.
 */
(function () {
    if (window.NHE) {
        return  // loaded twice (e.g. dev proxy + installed tag)
    }

    var script = document.currentScript
    var BASE = script ? script.src.replace(/loader\.js.*$/, '') : '/nhe/'

    // the Pi's touch-screen kiosk (device/kiosk/session.sh) opens MOD's page
    // with ?nhe-kiosk: html.nhe-kiosk, and boot.css hides the pointer (under
    // Wayland the compositor draws one even with only a touch screen). Kept
    // for the tab's life, as MOD reloads its page without the query.
    try {
        if (/[?&]nhe-kiosk\b/.test(window.location.search)) window.sessionStorage.setItem('nhe-kiosk', '1')
        if (window.sessionStorage.getItem('nhe-kiosk') === '1') document.documentElement.classList.add('nhe-kiosk')
    } catch (e) { }

    var FEATURES = [
        {
            // NHE's connection lost / updating screen in place of MOD's (early)
            id: 'connection',
            files: [
                'components/controls/controls.css',
                'components/controls/controls.js',
                'features/connection/connection.css',
                'features/connection/index.js'
            ]
        },
        {
            id: 'performance',
            files: [
                'components/icons.js',
                'features/performance/performance.css',
                'features/performance/nhe.css',
                'features/performance/performance.js',
                'features/performance/index.js'
            ]
        },
        {
            id: 'background',
            files: ['features/background/index.js']
        },
        {
            id: 'settings',
            files: [
                'components/icons.js',
                'components/slider/slider.css',
                'components/slider/slider.js',
                'components/controls/controls.css',
                'components/controls/controls.js',
                'components/controls/systembar.js',
                'components/controls/panel.js',
                'components/controls/addressing.js',
                'components/controls/colour.js',
                'components/controls/name.js',
                'components/controls/confirm.js',
                'components/controls/presetfile.js',
                'components/controls/ports.js',
                // the info page and the healing on delete (the constructor's)
                'components/constructor/constructor.css',
                'components/constructor/autowire.js',
                'components/constructor/add.js',
                'features/settings/settings.css',
                'features/settings/index.js'
            ]
        },
        {
            // Morph targets: the live surface's Morph tab (before live, which shows it)
            id: 'morph',
            files: ['features/morph/morph.css', 'features/morph/index.js']
        },
        {
            // the live surface: controls picked from any plugin, on one screen
            // (before the bars, which give it its button)
            id: 'live',
            files: ['features/live/live.css', 'features/live/index.js']
        },
        {
            // NHE's top and bottom bars in place of MOD's (SET → Menus)
            id: 'bars',
            files: [
                'components/icons.js',
                'components/controls/controls.css',
                'components/controls/controls.js',
                'components/controls/confirm.js',
                'components/slider/slider.css',
                'components/slider/slider.js',
                'components/controls/tempo.js',
                'components/controls/addressing.js',
                'features/bars/bars.css',
                'features/bars/index.js'
            ]
        },
        {
            // a layout readout for phones and tablets, only with ?nhe-debug in the URL
            id: 'debug',
            files: ['features/debug/index.js']
        },
        {
            // NHE's builder over MOD's (SET → Builder); MOD's stays the default
            id: 'constructor',
            files: [
                'components/icons.js',
                'components/controls/controls.css',
                'components/controls/controls.js',
                'components/constructor/constructor.css',
                'components/constructor/autowire.js',
                'components/constructor/add.js',
                'components/constructor/surface.js',
                'features/constructor/constructor.css',
                'features/constructor/index.js'
            ]
        }
    ]

    var NHE = window.NHE = {
        base: BASE,
        version: null,
        features: {},
        log: function () {
            var args = Array.prototype.slice.call(arguments)
            args.unshift('[nhe]')
            if (window.console) console.log.apply(console, args)
        },
        // the screen's shorter side in page px (a phone: under 600). In the
        // kiosk the window is the screen, and is measured instead: Chromium
        // under Wayland reports screen.* in device pixels (1560 x 720 at
        // dpr 1.5 for a 1040 x 480 page), which made a 6.25" screen a desktop
        screenMin: function () {
            if (document.documentElement.classList.contains('nhe-kiosk')) return Math.min(window.innerWidth, window.innerHeight)
            return Math.min(screen.width, screen.height)
        },
        enabled: function (id) {
            var prefs = window.PREFERENCES || {}
            return prefs['nhe-' + id] !== 'false'
        },
        // features call NHE.register('id', function (mod) { ... }) from their
        // index.js; the function runs once MOD's UI is ready, or (options
        // { early: true }) once its page exists
        register: function (id, start, options) {
            NHE.features[id] = { start: start, started: false, early: !!(options && options.early) }
        },
        // MOD's page shows (boot.css hid it); once, from any path
        ready: function () {
            var html = document.documentElement
            if (html.classList.contains('nhe-ready')) return
            var show = function () { html.classList.add('nhe-ready') }
            if (window.requestAnimationFrame) requestAnimationFrame(show)
            else show()
        }
    }

    var startFeature = function (id) {
        var f = NHE.features[id]
        if (!f || f.started) return
        f.started = true
        try {
            f.start(NHE.mod)
            NHE.log(id, 'started')
        } catch (e) {
            NHE.log(id, 'failed to start:', e)
        }
    }

    var loadFile = function (path, version, done) {
        var url = BASE + path + '?v=' + encodeURIComponent(version)
        var el
        if (/\.css$/.test(path)) {
            el = document.createElement('link')
            el.rel = 'stylesheet'
            el.type = 'text/css'
            el.href = url
            document.head.appendChild(el)
            done()  // stylesheets don't need to block
            return
        }
        el = document.createElement('script')
        el.type = 'text/javascript'
        el.src = url
        el.onload = function () { done() }
        el.onerror = function () { NHE.log('failed to load', path); done() }
        document.body.appendChild(el)
    }

    var loadAll = function (version) {
        NHE.version = version
        var queue = []
        FEATURES.forEach(function (f) {
            if (!NHE.enabled(f.id)) {
                NHE.log(f.id, 'is switched off (preference nhe-' + f.id + ')')
                return
            }
            // features may share components: each file loads once
            f.files.forEach(function (file) { if (queue.indexOf(file) < 0) queue.push(file) })
        })
        // design tokens and the adapter (its CSS overrides of MOD, then mod.js) first, NHE's settings from the MOD
        // (before any feature reads them), then features in order
        queue.unshift('theme/tokens.css', 'adapter/mod.css', 'adapter/mod.js', 'components/config.js')
        var next = function () {
            if (!queue.length) {
                if (!NHE.mod) { NHE.ready(); return }      // the adapter didn't load: show MOD as it is
                // early features: as soon as MOD's page exists
                $(function () {
                    Object.keys(NHE.features).forEach(function (id) { if (NHE.features[id].early) startFeature(id) })
                })
                NHE.mod.ready(function () {
                    Object.keys(NHE.features).forEach(startFeature)
                    NHE.ready()
                })
                return
            }
            loadFile(queue.shift(), version, next)
        }
        next()
    }

    // version.json is fetched fresh every time (it is tiny)
    var xhr = new XMLHttpRequest()
    xhr.open('GET', BASE + 'version.json?t=' + Date.now())
    xhr.onload = function () {
        var v = 'unknown'
        try { v = JSON.parse(xhr.responseText).version || v } catch (e) {}
        loadAll(v)
    }
    xhr.onerror = function () { loadAll(String(Date.now())) }
    xhr.send()
})();
