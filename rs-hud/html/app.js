(() => {
    'use strict';

    const inGame = typeof window.GetParentResourceName === 'function';
    const RESOURCE = inGame ? window.GetParentResourceName() : 'rs-hud';
    const $ = (selector) => document.querySelector(selector);

    const STATS = [
        ['voice', 'mic'], ['health', 'heart'], ['armor', 'shield'], ['hunger', 'utensils'],
        ['thirst', 'droplet'], ['stamina', 'zap'], ['oxygen', 'bubbles'], ['drunk', 'wine'],
    ];
    // these rings use a picture, img/icons/<name>.png, instead of a line icon
    const STAT_IMAGES = ['health', 'hunger', 'thirst', 'stamina'];
    const LOW_ONLY = ['health', 'hunger', 'thirst'];
    const COLOR_KEYS = ['accent', 'health', 'armor', 'hunger', 'thirst', 'stamina', 'oxygen', 'drunk', 'voice'];
    const TOAST_ICONS = { success: 'circle-check', error: 'circle-x', info: 'info', warning: 'triangle-alert' };
    // GTA text colour codes such as ~r~ (ESX scripts use them a lot)
    const GTA_COLORS = {
        r: '#ff6b78', g: '#4ade80', b: '#60a5fa', y: '#facc15', p: '#c084fc',
        o: '#fb923c', c: '#a1a1aa', m: '#71717a', u: '#52525b', w: '#ffffff',
    };

    const state = {
        strings: {},
        settings: null,
        defaults: null,
        lowThreshold: 30,
        cancelKey: 'X',
        currency: '$',
        hideIdle: false,
        status: null,
        vehicle: null,
        location: null,
        info: null,
        weapon: null,
        radio: {},
    };

    let initialised = false;

    const t = (key) => state.strings[key] || key;
    const clone = (value) => JSON.parse(JSON.stringify(value));

    function post(name, data = {}) {
        if (!inGame) {
            window.parent.postMessage({ nuiCallback: name, data: clone(data) }, '*');
            return;
        }
        fetch(`https://${RESOURCE}/${name}`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify(data),
        }).catch(() => {});
    }

    function setIcon(element, name) {
        element.innerHTML = `<svg viewBox="0 0 24 24">${window.ICONS[name]}</svg>`;
    }

    /* ---------------------------------------------------------- static parts */

    document.querySelectorAll('[data-icon]').forEach((el) => setIcon(el, el.dataset.icon));

    const rings = {};
    for (const [key, iconName] of STATS) {
        const el = document.createElement('div');
        el.className = 'stat hidden';
        el.dataset.key = key;
        el.innerHTML = '<svg class="ring" viewBox="0 0 40 40">'
            + '<circle class="bg" cx="20" cy="20" r="19.5"></circle>'
            + '<circle class="track" cx="20" cy="20" r="16.5"></circle>'
            + '<circle class="value" cx="20" cy="20" r="16.5" pathLength="100"></circle>'
            + '</svg><span class="icon"></span>';
        const icon = el.querySelector('.icon');
        if (STAT_IMAGES.includes(key)) {
            const img = document.createElement('img');
            img.src = `img/icons/${key}.png`;
            img.alt = '';
            icon.classList.add('image');
            icon.appendChild(img);
            // fall back to the line icon if the picture is missing
            img.addEventListener('error', () => {
                icon.classList.remove('image');
                setIcon(icon, iconName);
            });
        } else {
            setIcon(icon, iconName);
        }
        $('#dock').appendChild(el);
        rings[key] = { el, value: el.querySelector('.value'), icon: el.querySelector('.icon'), iconName };
    }

    /* the dial: one open arc from the lower left, over the top, to the lower right.
       Degrees are screen angles: 0 points right, 90 points down. */
    const DIAL = { cx: 100, cy: 100, r: 82, from: 170, to: 370 };
    const REDLINE = 0.86;
    const SVG = 'http://www.w3.org/2000/svg';
    const RAD = Math.PI / 180;

    const dialPoint = (angle, radius) => [
        DIAL.cx + Math.cos(angle * RAD) * radius,
        DIAL.cy + Math.sin(angle * RAD) * radius,
    ];

    // a single arc from `from` to `to`, drawn the short way round
    const dialPath = (() => {
        const [x1, y1] = dialPoint(DIAL.from, DIAL.r);
        const [x2, y2] = dialPoint(DIAL.to, DIAL.r);
        const large = Math.abs(DIAL.to - DIAL.from) > 180 ? 1 : 0;
        const sweep = DIAL.to < DIAL.from ? 0 : 1;
        return `M ${x1.toFixed(2)} ${y1.toFixed(2)} A ${DIAL.r} ${DIAL.r} 0 ${large} ${sweep} ${x2.toFixed(2)} ${y2.toFixed(2)}`;
    })();

    for (const id of ['#rpm-track', '#rpm-redline', '#rpm-value']) $(id).setAttribute('d', dialPath);

    // 4 small ticks per number, numbers 1..8
    const STEPS = 32;
    for (let i = 0; i <= STEPS; i++) {
        const ratio = i / STEPS;
        const angle = DIAL.from + (DIAL.to - DIAL.from) * ratio;
        const major = i % 4 === 0;
        const red = ratio >= REDLINE;
        const [x1, y1] = dialPoint(angle, DIAL.r - 0.8);
        const [x2, y2] = dialPoint(angle, DIAL.r + (major ? 7 : 3.5));

        const line = document.createElementNS(SVG, 'line');
        line.setAttribute('x1', x1.toFixed(2));
        line.setAttribute('y1', y1.toFixed(2));
        line.setAttribute('x2', x2.toFixed(2));
        line.setAttribute('y2', y2.toFixed(2));
        line.setAttribute('class', `tick${major ? ' major' : ''}${red ? ' red' : ''}`);
        $('#ticks').appendChild(line);

        if (!major || i === 0) continue;
        const [tx, ty] = dialPoint(angle, DIAL.r - 11.5);
        const number = document.createElementNS(SVG, 'text');
        number.setAttribute('x', tx.toFixed(2));
        number.setAttribute('y', ty.toFixed(2));
        number.setAttribute('class', `dial-number${red ? ' red' : ''}`);
        number.textContent = String(i / 4);
        $('#numbers').appendChild(number);
    }

    for (const key of COLOR_KEYS) {
        const label = document.createElement('label');
        label.className = 'color';
        const text = document.createElement('span');
        text.dataset.i18n = key;
        const input = document.createElement('input');
        input.type = 'color';
        input.dataset.color = key;
        label.append(text, input);
        $('#colors').appendChild(label);
    }

    /* ---------------------------------------------------------- rendering */

    function renderStatus() {
        const status = state.status;
        if (!status) return;
        const lowOnly = state.settings && state.settings.lowOnly;
        let shown = 0;

        for (const [key] of STATS) {
            const ring = rings[key];
            const value = status[key];
            let show = value !== undefined && value !== null;
            if (show && state.hideIdle && key === 'armor') show = value > 0;
            if (show && state.hideIdle && key === 'stamina') show = value < 100;
            if (show && lowOnly && LOW_ONLY.includes(key)) show = value <= state.lowThreshold;

            // the voice ring is a live microphone: full while you transmit, empty while you don't
            if (key === 'voice') {
                ring.el.classList.toggle('hidden', !show);
                if (!show) continue;
                shown += 1;
                const talking = Boolean(status.talking || status.radio);
                ring.el.classList.toggle('talking', talking);
                ring.value.style.strokeDasharray = `${talking ? 100 : 0} 100`;
                ring.value.style.opacity = ''; // the stylesheet hides the empty arc

                const voiceIcon = status.radio ? 'radio' : 'mic';
                if (ring.iconName !== voiceIcon) {
                    setIcon(ring.icon, voiceIcon);
                    ring.iconName = voiceIcon;
                }
                continue;
            }

            ring.el.classList.toggle('hidden', !show);
            if (!show) continue;
            shown += 1;
            ring.value.style.strokeDasharray = `${value} 100`;
            ring.value.style.opacity = value > 0 ? '1' : '0';
            ring.el.classList.toggle('low', (LOW_ONLY.includes(key) || key === 'oxygen') && value <= 15);
        }

        // a full row reaches from one edge of the map to the other; a few rings stay together
        $('#dock').classList.toggle('spread', shown >= 6);

        $('#card-id').textContent = status.id ? `ID ${status.id}` : '';
    }

    function setIndicator(id, className, hidden = false) {
        const el = $(id);
        el.className = `ind ${className}`;
        el.classList.toggle('hidden', hidden);
    }

    function renderVehicle() {
        const vehicle = state.vehicle;
        const visible = Boolean(vehicle && vehicle.show);
        $('#speedo').classList.toggle('hidden', !visible);
        if (!visible) return;

        const mph = state.settings && state.settings.units === 'mph';
        const speed = Math.min(999, Math.round(vehicle.speed * (mph ? 2.236936 : 3.6)));
        $('#speed').textContent = String(speed);
        $('#unit').textContent = mph ? 'mph' : 'km/h';
        $('#gear').textContent = vehicle.bicycle ? '' : vehicle.gear;
        $('#rpm-value').style.strokeDasharray = `${Math.max(0, Math.min(100, (vehicle.rpm || 0) * 100))} 100`;

        // fuel is an icon now: amber, red when it is nearly empty
        const hasFuel = vehicle.fuel !== undefined && vehicle.fuel !== null;
        setIndicator('#ind-fuel', !hasFuel ? '' : (vehicle.fuel <= 15 ? 'bad' : 'warn'), !hasFuel);

        const engine = vehicle.engine ? (vehicle.engineDamaged ? 'warn' : 'ok') : '';
        setIndicator('#ind-engine', engine, vehicle.bicycle);
        setIndicator('#ind-lights', ['', 'ok', 'blue'][vehicle.lights || 0], vehicle.bicycle);

        setIndicator('#ind-lock', vehicle.locked ? 'bad' : '', vehicle.bicycle);
        const lockIcon = vehicle.locked ? 'lock' : 'lock-open';
        const lock = $('#ind-lock .icon');
        if (lock.dataset.icon !== lockIcon) {
            lock.dataset.icon = lockIcon;
            setIcon(lock, lockIcon);
        }

        const noBelt = vehicle.belt === undefined || vehicle.belt === null;
        const belt = vehicle.belt ? 'ok' : (vehicle.beltWarn ? 'bad blink' : 'warn');
        setIndicator('#ind-belt', noBelt ? '' : belt, noBelt);

        // turn signals, blinking on their own in css
        $('#turn-left').classList.toggle('on', vehicle.signal === 'left');
        $('#turn-right').classList.toggle('on', vehicle.signal === 'right');
        $('#indicators').classList.toggle('turning', Boolean(vehicle.signal));
    }

    function renderLocation() {
        const location = state.location;
        const show = Boolean(location && location.show && state.settings && state.settings.location);
        $('#location').classList.toggle('hidden', !show);
        if (!show) return;
        $('#loc-dir').textContent = location.dir;
        $('#loc-street').textContent = location.street;
        $('#loc-zone').textContent = location.zone;
    }

    const money = (amount) => `${amount < 0 ? '-' : ''}${state.currency}`
        + Math.floor(Math.abs(amount)).toLocaleString('en-US');

    function setRow(id, value) {
        const row = $(id);
        const show = value !== undefined && value !== null;
        row.classList.toggle('hidden', !show);
        if (show) row.querySelector('.value').textContent = value;
    }

    // the picture and the label at the start of an info row (job row wears the mask in a gang)
    function setRowFace(row, image, labelKey) {
        if (row.dataset.face === labelKey) return;
        row.dataset.face = labelKey;
        const picture = row.querySelector('.info-icon img');
        if (picture) picture.src = image;
        row.querySelector('.label').textContent = t(labelKey);
    }

    function renderInfo() {
        const info = state.info || {};

        setRow('#info-cash', info.cash === undefined ? undefined : money(info.cash));
        setRow('#info-bank', info.bank === undefined ? undefined : money(info.bank));
        setRow('#info-job', !info.job ? undefined
            : (info.grade && info.grade !== info.job ? `${info.job} · ${info.grade}` : info.job));

        // gangs are jobs on most ESX servers: the job row gets the mask, so the gang
        // is not written twice. A gang that is separate gets its own row under the job.
        const gangOn = Boolean(state.settings && state.settings.gang);
        const maskOnJob = gangOn && Boolean(info.jobGang) && !info.gang;
        setRowFace($('#info-job'), maskOnJob ? 'img/icons/gang.png' : 'img/icons/job.png', maskOnJob ? 'gang' : 'job');
        setRow('#info-gang', gangOn && info.gang ? info.gang : undefined);

        const enabled = Boolean(state.settings && state.settings.info);
        const empty = !$('#info .info-row:not(.hidden)');
        $('#info').classList.toggle('hidden', !enabled || empty);
    }

    function renderWeapon() {
        const weapon = state.weapon;
        const show = Boolean(weapon && weapon.show && state.settings && state.settings.weapon);
        $('#weapon').classList.toggle('hidden', !show);
        if (!show) return;

        const hasAmmo = weapon.clip !== undefined && weapon.clip !== null;
        $('#weapon-name').textContent = weapon.name || '';
        $('#weapon-clip').textContent = hasAmmo ? weapon.clip : '';
        $('#weapon-reserve').textContent = hasAmmo && weapon.reserve !== undefined ? `/ ${weapon.reserve}` : '';
        $('#weapon-ammo').classList.toggle('empty', hasAmmo && weapon.clip === 0);
        $('#weapon-ammo').classList.toggle('hidden', !hasAmmo);

        const image = $('#weapon-image');
        const src = weapon.image || '';
        if (image.dataset.src !== src) {
            image.dataset.src = src;
            // the crosshair shows until the picture has loaded, or if there is none
            $('#weapon-art').classList.add('no-image');
            if (src) image.src = src;
            else image.removeAttribute('src');
        }
    }

    $('#weapon-image').addEventListener('load', () => $('#weapon-art').classList.remove('no-image'));
    $('#weapon-image').addEventListener('error', () => $('#weapon-art').classList.add('no-image'));

    // if img/icons/gang.png is missing the gang row falls back to a line icon
    $('#info-gang-image').addEventListener('error', () => {
        const tile = $('#info-gang .info-icon');
        const icon = document.createElement('span');
        icon.className = 'icon';
        setIcon(icon, 'shield');
        tile.replaceChildren(icon);
    });

    function renderCard(server) {
        $('#card-name').textContent = server.name || '';
        $('#card-discord').textContent = server.discord || '';

        const logo = $('#card-logo');
        const emblem = () => {
            logo.classList.remove('image');
            const icon = document.createElement('span');
            icon.className = 'icon';
            setIcon(icon, 'star');
            logo.replaceChildren(icon);
        };
        if (!server.logo) return emblem();
        const img = document.createElement('img');
        img.addEventListener('error', emblem);
        img.src = server.logo;
        logo.classList.add('image'); // a picture needs no coloured tile behind it
        logo.replaceChildren(img);
    }

    // vi_radio wheel open: the page only dims the side panels (see style.css)
    function applyRadioState() {
        $('#hud').classList.toggle('radio-open', Boolean(state.radio && state.radio.wheelOpen));
    }

    function applySettings() {
        const settings = state.settings;
        const root = document.documentElement.style;
        for (const key of COLOR_KEYS) {
            const color = settings.colors[key];
            if (color) root.setProperty(key === 'accent' ? '--accent' : `--c-${key}`, color);
        }
        $('#brand').classList.toggle('hidden', !settings.card);
        renderStatus();
        renderVehicle();
        renderLocation();
        renderInfo();
        renderWeapon();
    }

    /* ---------------------------------------------------------- notifications */

    function richText(target, text) {
        target.textContent = '';
        const tokens = String(text).split(/(~[a-zA-Z0-9_]+~|<br\s*\/?>)/i);
        let color = null;
        let bold = false;

        for (const token of tokens) {
            if (!token) continue;
            const code = /^~([a-zA-Z0-9_]+)~$/.exec(token);
            const name = code ? code[1].toLowerCase() : null;

            if (/^<br/i.test(token) || name === 'n' || name === 'br') {
                target.append('\n');
            } else if (name) {
                if (name === 's') { color = null; bold = false; }
                else if (name === 'h') bold = !bold;
                else if (GTA_COLORS[name]) color = GTA_COLORS[name];
                else if (name === 'input_context' || name === 'input_pickup') target.append('[E]');
            } else {
                // text nodes only, so messages can never inject HTML
                const span = document.createElement('span');
                span.textContent = token;
                if (color) span.style.color = color;
                if (bold) span.style.fontWeight = '700';
                target.appendChild(span);
            }
        }
    }

    function toast({ type = 'info', message = '', title, duration = 5000 }) {
        const el = document.createElement('div');
        el.className = `toast glass ${type}`;

        const icon = document.createElement('span');
        icon.className = 'icon';
        setIcon(icon, TOAST_ICONS[type] || 'info');

        const body = document.createElement('div');
        body.className = 'body';
        const heading = document.createElement('h4');
        richText(heading, title || t(`notify_${type}`));
        const text = document.createElement('p');
        richText(text, message);
        body.append(heading, text);

        const timer = document.createElement('i');
        timer.className = 'timer';
        timer.style.animationDuration = `${duration}ms`;

        el.append(icon, body, timer);
        const list = $('#notifications');
        list.appendChild(el);
        while (list.children.length > 5) list.firstElementChild.remove();

        setTimeout(() => {
            el.classList.add('out');
            setTimeout(() => el.remove(), 260);
        }, duration);
    }

    /* ---------------------------------------------------------- progress bar */

    let progressFrame = 0;
    let progressHide = 0;

    function progressStart({ label = '', duration = 3000, canCancel = true }) {
        clearTimeout(progressHide);
        cancelAnimationFrame(progressFrame);
        $('#progress').classList.remove('hidden', 'cancelled');
        richText($('#progress-label'), label);
        $('#progress-hint').textContent = canCancel ? t('cancel_hint').replace('%s', state.cancelKey) : '';

        const start = performance.now();
        const step = (now) => {
            const ratio = Math.min(1, Math.max(0, (now - start) / duration));
            $('#progress-fill').style.width = `${ratio * 100}%`;
            $('#progress-percent').textContent = `${Math.floor(ratio * 100)}%`;
            if (ratio < 1) progressFrame = requestAnimationFrame(step);
        };
        step(start);
    }

    function progressEnd({ cancelled }) {
        cancelAnimationFrame(progressFrame);
        if (cancelled) {
            $('#progress').classList.add('cancelled');
        } else {
            $('#progress-fill').style.width = '100%';
            $('#progress-percent').textContent = '100%';
        }
        progressHide = setTimeout(() => $('#progress').classList.add('hidden'), cancelled ? 450 : 200);
    }

    /* ---------------------------------------------------------- sounds */

    let audio = null;

    // seatbelt clicks are synthesised, so no audio files are needed
    function playSound(name) {
        const notes = name === 'buckle' ? [900, 1400] : [700, 480];
        audio = audio || new AudioContext();
        if (audio.state === 'suspended') audio.resume();

        notes.forEach((frequency, i) => {
            const start = audio.currentTime + i * 0.07;
            const oscillator = audio.createOscillator();
            const gain = audio.createGain();
            oscillator.type = 'square';
            oscillator.frequency.value = frequency;
            gain.gain.setValueAtTime(0.05, start);
            gain.gain.exponentialRampToValueAtTime(0.001, start + 0.05);
            oscillator.connect(gain).connect(audio.destination);
            oscillator.start(start);
            oscillator.stop(start + 0.06);
        });
    }

    /* ---------------------------------------------------------- settings panel */

    function fillSettings() {
        const settings = state.settings;
        document.querySelectorAll('[data-setting]').forEach((input) => {
            input.checked = Boolean(settings[input.dataset.setting]);
        });
        document.querySelectorAll('[data-units]').forEach((button) => {
            button.classList.toggle('active', button.dataset.units === settings.units);
        });
        document.querySelectorAll('[data-color]').forEach((input) => {
            input.value = settings.colors[input.dataset.color];
        });
    }

    const save = () => post('saveSettings', state.settings);

    function closePanel() {
        $('#settings').classList.add('hidden');
    }

    function userClose() {
        closePanel();
        post('closeSettings');
    }

    $('#settings').addEventListener('change', (event) => {
        const input = event.target;
        if (input.dataset.setting) state.settings[input.dataset.setting] = input.checked;
        else if (input.dataset.color) state.settings.colors[input.dataset.color] = input.value;
        else return;
        applySettings();
        save();
    });

    // live preview while dragging in the colour picker
    $('#settings').addEventListener('input', (event) => {
        const input = event.target;
        if (!input.dataset.color) return;
        state.settings.colors[input.dataset.color] = input.value;
        applySettings();
    });

    document.querySelectorAll('[data-units]').forEach((button) => {
        button.addEventListener('click', () => {
            state.settings.units = button.dataset.units;
            fillSettings();
            applySettings();
            save();
        });
    });

    $('#btn-reset').addEventListener('click', () => {
        state.settings = clone(state.defaults);
        fillSettings();
        applySettings();
        save();
    });

    $('#btn-close').addEventListener('click', userClose);

    document.addEventListener('keydown', (event) => {
        if (event.key === 'Escape' && !$('#settings').classList.contains('hidden')) userClose();
    });

    /* ---------------------------------------------------------- messages */

    const handlers = {
        init(data) {
            initialised = true;
            state.strings = data.strings || {};
            state.defaults = data.defaults;
            state.settings = clone(data.settings);
            state.lowThreshold = data.lowThreshold ?? 30;
            state.cancelKey = data.cancelKey || 'X';
            state.currency = data.currency ?? '$';
            state.hideIdle = Boolean(data.hideIdle);
            state.radio = data.radio || {};
            applyRadioState();

            const dir = data.rtl ? 'rtl' : 'ltr';
            for (const id of ['#panel', '#notifications', '#progress', '#info']) $(id).setAttribute('dir', dir);
            document.querySelectorAll('[data-i18n]').forEach((el) => { el.textContent = t(el.dataset.i18n); });
            document.querySelectorAll('[data-i18n-title]').forEach((el) => { el.title = t(el.dataset.i18nTitle); });

            renderCard(data.server || {});
            fillSettings();
            applySettings();
        },
        visibility({ hud, overlay }) {
            $('#hud').classList.toggle('hidden', !hud);
            $('#overlay').classList.toggle('hidden', !overlay);
        },
        layout(data) {
            const root = document.documentElement.style;
            root.setProperty('--safe', data.safe);
            for (const [key, name] of [['mapX', 'x'], ['mapY', 'y'], ['mapW', 'w'], ['mapH', 'h']]) {
                if (Number.isFinite(data[key])) root.setProperty(`--map-${name}`, data[key]);
            }
        },
        status(data) {
            state.status = data;
            renderStatus();
        },
        vehicle(data) {
            state.vehicle = data;
            renderVehicle();
        },
        location(data) {
            state.location = data;
            renderLocation();
        },
        info(data) {
            state.info = data;
            renderInfo();
        },
        weapon(data) {
            state.weapon = data;
            renderWeapon();
        },
        radioState(data) {
            state.radio = data || {};
            applyRadioState();
        },
        notify: toast,
        progressStart,
        progressEnd,
        openSettings() {
            if (!state.settings) return;
            fillSettings();
            $('#settings').classList.remove('hidden');
        },
        closeSettings: closePanel,
        sound({ name }) {
            playSound(name);
        },
    };

    window.addEventListener('message', (event) => {
        const { action, data } = event.data || {};
        if (Object.prototype.hasOwnProperty.call(handlers, action)) handlers[action](data || {});
    });

    // notifications start right below the server card and info panel, whatever their height
    function measureSide() {
        const side = $('#side');
        document.documentElement.style.setProperty('--side-end', `${side.offsetTop + side.offsetHeight}px`);
    }

    if (typeof window.ResizeObserver === 'function') {
        new window.ResizeObserver(measureSide).observe($('#side'));
    } else {
        // very old embedded browsers: fall back to measuring after every update
        measureSide();
        setInterval(measureSide, 1000);
    }

    // keep saying hello until the client script answers with "init"
    (function hello() {
        if (initialised) return;
        post('uiReady');
        setTimeout(hello, 1000);
    })();
})();
