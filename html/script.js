const { createApp } = Vue;

createApp({
    data() {
        return {
            lang: {},
            scoreboardVisible: false,
            hudVisible: false,

            frames: [],
            total: 0,
            animatedTotal: 0,
            current: 1,

            hud: { frame: 1, power: 0, accuracy: 0, phase: 'aim' },

            builder: { visible: false, title: '', hints: [] },

            prompt: { visible: false, locked: false, key: 'E', label: '' },

            banner: { show: false, kind: '', title: '', sub: '', id: 0 },

            _bannerTimer: null,
            _totalTimer: null,
        };
    },

    computed: {
        displayFrames() {
            const out = [];
            for (let i = 0; i < 10; i++) {
                out.push(this.frames[i] || { marks: [], score: null });
            }
            return out;
        },

        hints() {
            return [
                { keys: ['A', 'D'], label: this.t('hud.move', 'Move'), aimOnly: true },
                { keys: ['SPACE'], label: this.t('hud.confirm', 'Confirm'), aimOnly: false },
                { keys: ['X'], label: this.t('hud.leave', 'Leave'), aimOnly: false },
            ];
        },

        accPct() {
            return 50 + (this.clamp(this.hud.accuracy, -100, 100) / 100) * 44;
        },
    },

    methods: {
        t(path, fallback) {
            let cur = this.lang;
            for (const key of path.split('.')) {
                if (cur && cur[key] != null) cur = cur[key];
                else return fallback != null ? fallback : path;
            }
            return cur;
        },

        format(str, ...args) {
            let i = 0;
            return String(str).replace(/%[ds]/g, () => args[i++]);
        },

        clamp(v, min, max) {
            return v < min ? min : v > max ? max : v;
        },

        markClass(mark) {
            if (mark === 'X') return 'strike';
            if (mark === '/') return 'spare';
            return '';
        },

        scoreText(f) {
            return f.score === null || f.score === undefined ? '' : f.score;
        },

        animateTotal(target) {
            clearInterval(this._totalTimer);
            const step = () => {
                const diff = target - this.animatedTotal;
                if (Math.abs(diff) <= 1) {
                    this.animatedTotal = target;
                    clearInterval(this._totalTimer);
                    return;
                }
                this.animatedTotal += Math.sign(diff) * Math.max(1, Math.round(Math.abs(diff) / 6));
            };
            this._totalTimer = setInterval(step, 30);
        },

        showBanner(data) {
            let title = '';
            let sub = '';
            switch (data.kind) {
                case 'strike': title = this.t('strike', 'STRIKE!'); break;
                case 'spare': title = this.t('spare', 'SPARE!'); break;
                case 'gutter': title = this.t('gutter', 'Gutter ball'); break;
                case 'open':
                    title = this.format(this.t('open_frame', 'You downed %d pins'), data.downed);
                    break;
                case 'gameover':
                    title = this.t('game_over_title', 'GAME OVER');
                    sub = this.format(this.t('final_score', 'Final score: %d'), data.total);
                    break;
                default:
                    title = data.title || '';
            }

            this.banner = { show: true, kind: data.kind, title, sub, id: Date.now() };
            clearTimeout(this._bannerTimer);
            this._bannerTimer = setTimeout(() => { this.banner.show = false; }, 2200);
        },

        onMessage(event) {
            const data = event.data || {};
            switch (data.action) {
                case 'lang':
                    this.lang = data.lang || {};
                    break;

                case 'scoreboard':
                    this.scoreboardVisible = !!data.visible;
                    if (!data.visible) this.hudVisible = false;
                    break;

                case 'score':
                    if (data.frames !== undefined) this.frames = data.frames;
                    if (data.current !== undefined) this.current = data.current;
                    if (data.total !== undefined) {
                        this.total = data.total;
                        this.animateTotal(this.total);
                    }
                    break;

                case 'hud':
                    if (data.visible === false) {
                        this.hudVisible = false;
                        return;
                    }
                    this.hudVisible = true;
                    if (data.frame !== undefined) this.hud.frame = data.frame;
                    if (data.power !== undefined) this.hud.power = data.power;
                    if (data.accuracy !== undefined) this.hud.accuracy = data.accuracy;
                    if (data.phase !== undefined) this.hud.phase = data.phase;
                    break;

                case 'builder':
                    if (data.visible === false) {
                        this.builder.visible = false;
                        return;
                    }
                    this.builder.visible = true;
                    if (data.title !== undefined) this.builder.title = data.title;
                    if (data.hints !== undefined) this.builder.hints = data.hints;
                    break;

                case 'prompt':
                    if (data.visible === false) {
                        this.prompt.visible = false;
                        return;
                    }
                    this.prompt.visible = true;
                    this.prompt.locked = !!data.locked;
                    if (data.key !== undefined) this.prompt.key = data.key;
                    if (data.label !== undefined) this.prompt.label = data.label;
                    break;

                case 'banner':
                    this.showBanner(data);
                    break;
            }
        },
    },

    mounted() {
        window.addEventListener('message', this.onMessage);

        const resource = (typeof GetParentResourceName === 'function')
            ? GetParentResourceName()
            : 'sh-bowling';
        fetch(`https://${resource}/nuiReady`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: '{}',
        }).catch(() => {});
    },
}).mount('#app');
