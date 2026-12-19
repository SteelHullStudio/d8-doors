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
        direction: 1,
        breaksLeft: 2,
        rafId: null,
        lastTs: 0,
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

    function randomizeSweetSpot() {
        const margin = 0.08;
        const maxStart = Math.max(margin, 1 - state.sweetWidth - margin);
        state.sweetStart = margin + Math.random() * (maxStart - margin);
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

    function tick(ts) {
        if (!state.open) return;
        if (!state.lastTs) state.lastTs = ts;
        const dt = Math.min(0.05, (ts - state.lastTs) / 1000);
        state.lastTs = ts;

        const pinSpeed = state.speed * (1 + state.currentPin * 0.14);
        state.needlePos += state.direction * pinSpeed * dt * 2;
        if (state.needlePos >= 1) {
            state.needlePos = 1;
            state.direction = -1;
        } else if (state.needlePos <= 0) {
            state.needlePos = 0;
            state.direction = 1;
        }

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
        state.direction = 1;
        state.lastTs = 0;

        ownerBadge.classList.toggle('hidden', !msg.owned);
        randomizeSweetSpot();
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
        if (!state.open) return;
        const inSweet = state.needlePos >= state.sweetStart &&
            state.needlePos <= (state.sweetStart + state.sweetWidth);

        if (inSweet) {
            state.currentPin += 1;
            if (state.currentPin >= state.pins) {
                const token = state.token;
                setStatus('Unlocked!', 'ok');
                closeMinigame();
                postNui('lockpickComplete', { token });
                return;
            }
            setStatus('Pin ' + state.currentPin + ' set', 'ok');
            randomizeSweetSpot();
            renderPins();
        } else {
            state.breaksLeft = Math.max(0, state.breaksLeft - 1);
            renderPins();
            setStatus('Missed! Tension slipped.', 'err');
            postNui('lockpickBreak', { token: state.token });
            if (state.breaksLeft <= 0) {
                closeMinigame();
            }
        }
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
        } else if (msg.type === 'closeLockpick') {
            closeMinigame();
        }
    });
})();
