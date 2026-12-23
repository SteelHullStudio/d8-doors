// d8-doors lockpicking NUI minigame controller.
(() => {
    const RES_NAME = 'd8-doors';

    const rootEl = document.getElementById('lockpick-root');
    const ownerBadge = document.getElementById('owner-badge');
    const pinsRow = document.getElementById('pins-row');
    const sweetEl = document.getElementById('bar-sweet');
    const needleEl = document.getElementById('bar-needle');
    const statusEl = document.getElementById('status-text');
    const breaksEl = document.getElementById('breaks-text');
    const strikeBtn = document.getElementById('btn-strike');
    const cancelBtn = document.getElementById('btn-cancel');

    const state = {
        open: false,
        token: null,
        pins: 3,
        currentPin: 0,
        sweetStart: 0.4,
        sweetWidth: 0.16,
        speed: 0.78,
        needlePos: 0,
        pinStartTs: 0,
        waiting: false,
        breaksLeft: 2,
        rafId: null,
    };

    function postNui(action, payload) {
        fetch(`https://${RES_NAME}/${action}`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify(payload || {}),
        }).catch(() => {});
    }

    function setStatus(text, cls) {
        statusEl.textContent = text;
        statusEl.className = 'status' + (cls ? ' ' + cls : '');
    }

    // The server chooses where each pin's sweet spot is.
    function showSweetSpot(start) {
        state.sweetStart = Math.max(0, Math.min(1, Number(start) || 0));
        sweetEl.style.left = (state.sweetStart * 100).toFixed(2) + '%';
        sweetEl.style.width = (state.sweetWidth * 100).toFixed(2) + '%';
    }

    function renderPins() {
        pinsRow.innerHTML = '';
        for (let i = 0; i < state.pins; i++) {
            const cell = document.createElement('div');
            cell.className = 'pin-cell';
            if (i < state.currentPin) {
                cell.classList.add('done');
                cell.textContent = 'SET';
            } else if (i === state.currentPin) {
                cell.classList.add('active');
                cell.textContent = 'PIN ' + (i + 1);
            } else {
                cell.textContent = 'PIN ' + (i + 1);
            }
            pinsRow.appendChild(cell);
        }
        breaksEl.textContent = 'Attempts: ' + state.breaksLeft;
    }

    function stopLoop() {
        if (state.rafId !== null) {
            cancelAnimationFrame(state.rafId);
            state.rafId = null;
        }
    }

    // The needle runs from 0 to 1 and back from the start of the pin, as the server works it out.
    function needleAt(t) {
        const pinSpeed = state.speed * (1 + state.currentPin * 0.14);
        const f = ((Math.max(0, t) / 1000) * pinSpeed * 2) % 2;
        return f <= 1 ? f : 2 - f;
    }

    function startPin() {
        state.pinStartTs = performance.now();
        state.waiting = false;
    }

    function tick() {
        if (!state.open) return;
        if (!state.waiting) state.needlePos = needleAt(performance.now() - state.pinStartTs);
        needleEl.style.left = (state.needlePos * 100).toFixed(2) + '%';
        state.rafId = requestAnimationFrame(tick);
    }

    function openMinigame(msg) {
        state.open = true;
        state.token = msg.token;
        state.pins = msg.pins || 3;
        state.currentPin = 0;
        state.sweetWidth = Math.max(0.08, Math.min(0.3, msg.sweetWidth || 0.16));
        state.speed = Math.max(0.35, Math.min(1.6, msg.speed || 0.78));
        state.breaksLeft = Math.max(1, msg.maxBreaks || 2);
        state.needlePos = 0;

        ownerBadge.classList.toggle('hidden', !msg.owned);
        showSweetSpot(msg.sweetStart);
        startPin();
        renderPins();
        setStatus('Strike when the pin enters the sweet spot', '');
        rootEl.classList.remove('hidden');

        stopLoop();
        state.rafId = requestAnimationFrame(tick);
    }

    function closeMinigame() {
        state.open = false;
        state.token = null;
        stopLoop();
        rootEl.classList.add('hidden');
    }

    function strike() {
        if (!state.open || state.waiting) return;
        state.waiting = true;
        postNui('lockpickStrike', { token: state.token, t: Math.round(performance.now() - state.pinStartTs) });
    }

    // The server's answer to a strike.
    function onResult(msg) {
        if (!state.open || msg.token !== state.token) return;
        if (typeof msg.breaksLeft === 'number') state.breaksLeft = msg.breaksLeft;
        if (msg.done) {
            state.currentPin = state.pins;
            renderPins();
            setStatus('Unlocked!', 'ok');
            return;
        }
        if (msg.hit) {
            state.currentPin = Math.max(0, (Number(msg.pin) || 1) - 1);
            setStatus('Pin ' + state.currentPin + ' set', 'ok');
        } else {
            setStatus('Missed! Tension slipped.', 'err');
        }
        showSweetSpot(msg.sweetStart);
        renderPins();
        startPin();
    }

    function cancel() {
        if (!state.open) return;
        const token = state.token;
        closeMinigame();
        postNui('lockpickCancel', { token });
    }

    strikeBtn.addEventListener('click', strike);
    cancelBtn.addEventListener('click', cancel);

    window.addEventListener('keydown', (e) => {
        if (!state.open) return;
        if (e.code === 'Space') {
            e.preventDefault();
            strike();
        } else if (e.code === 'Escape') {
            e.preventDefault();
            cancel();
        }
    });

    window.addEventListener('message', (e) => {
        const msg = e.data;
        if (!msg || typeof msg !== 'object') return;
        if (msg.type === 'openLockpick') {
            openMinigame(msg);
        } else if (msg.type === 'pickResult') {
            onResult(msg);
        } else if (msg.type === 'closeLockpick') {
            closeMinigame();
        }
    });
})();
