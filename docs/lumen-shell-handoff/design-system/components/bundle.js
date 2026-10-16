/* @ds-bundle: {"format":4,"namespace":"Lumen","components":[{"name":"Shell"},{"name":"LockScreen"},{"name":"Wallpaper"},{"name":"Favorites"},{"name":"AppRail"},{"name":"StatusBar"},{"name":"Osd"},{"name":"ControlPanel"},{"name":"QuickToggle"},{"name":"Slider"},{"name":"NotificationPanel"},{"name":"Notification"},{"name":"Launcher"},{"name":"Terminal"},{"name":"Switch"},{"name":"Button"},{"name":"Icon"}]} */
(function () {
  var React = window.React, h = React.createElement;
  function cx() { return Array.prototype.filter.call(arguments, Boolean).join(' '); }

  /* Built-in stroke icons, 24-unit grid, drawn in currentColor. */
  var ICONS = {
    wifi: ['M2.5 9a14 14 0 0 1 19 0', 'M5.5 12.5a9.5 9.5 0 0 1 13 0', 'M8.8 16a5 5 0 0 1 6.4 0', 'M12 19.5h.01'],
    bluetooth: ['M7 7l10 10-5 4.5V2.5L17 7 7 17'],
    moon: ['M20 14.5A8.5 8.5 0 1 1 9.5 4a6.8 6.8 0 0 0 10.5 10.5z'],
    sun: ['M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8z', 'M12 2v2', 'M12 20v2', 'M2 12h2', 'M20 12h2', 'M4.9 4.9l1.4 1.4', 'M17.7 17.7l1.4 1.4', 'M4.9 19.1l1.4-1.4', 'M17.7 6.3l1.4-1.4'],
    volume: ['M4 9.5h3.5L12 6v12l-4.5-3.5H4z', 'M15.5 9a4.5 4.5 0 0 1 0 6', 'M18 6.5a8 8 0 0 1 0 11'],
    power: ['M12 3v8', 'M6.6 6.6a7.5 7.5 0 1 0 10.8 0'],
    settings: ['M4 7h9', 'M17 7h3', 'M15 5v4', 'M4 17h3', 'M11 17h9', 'M9 15v4'],
    lock: ['M6 11h12v9H6z', 'M8.5 11V8a3.5 3.5 0 0 1 7 0v3'],
    camera: ['M4 8h3l1.5-2.5h7L17 8h3v11H4z', 'M12 10.5a3 3 0 1 0 0 6 3 3 0 0 0 0-6z'],
    plane: ['M10.5 13.5L3 11l1.5-1.5 8 .5 4-4.5a1.8 1.8 0 0 1 2.5 2.5L14.5 12l.5 8L13.5 21.5 11 14z'],
    battery: ['M3.5 8h15v8h-15z', 'M21 11v2'],
    leaf: ['M5 19c0-8 5-13 15-14-1 10-6 15-14 15', 'M5 19l7-7'],
    mic: ['M12 3.5a2.5 2.5 0 0 0-2.5 2.5v5a2.5 2.5 0 0 0 5 0V6A2.5 2.5 0 0 0 12 3.5z', 'M6.5 11a5.5 5.5 0 0 0 11 0', 'M12 16.5V20'],
    rotate: ['M20 12a8 8 0 1 1-2.4-5.7', 'M20 4v4h-4'],
    chevron: ['M9.5 6l6 6-6 6'],
    close: ['M6 6l12 12', 'M18 6L6 18'],
    bell: ['M6 16V11a6 6 0 0 1 12 0v5l1.5 2h-15z', 'M10 20.5h4'],
    search: ['M10.5 4a6.5 6.5 0 1 0 0 13 6.5 6.5 0 0 0 0-13z', 'M15.5 15.5L20 20'],
    grid: ['M4 4h6v6H4z', 'M14 4h6v6h-6z', 'M4 14h6v6H4z', 'M14 14h6v6h-6z'],
    terminal: ['M5 8l4 4-4 4', 'M12 16h7'],
    folder: ['M3.5 6.5h6l2 2h9v10h-17z'],
    file: ['M6 3.5h8l4 4v13H6z', 'M14 3.5v4h4'],
    flash: ['M13 3L6 13.5h5.5L10.5 21 18 10.5h-5.5z'],
    fingerprint: ['M5.5 10a7 7 0 0 1 13 0', 'M8 18.5c-.8-1.8-1-3.4-1-5a5 5 0 0 1 10 0c0 1.2-.1 2.4-.4 3.5', 'M12 13.5c0 2.8-.5 5-1.6 7', 'M14.8 19.8c.5-1.2.8-2.6.9-4']
  };
  function Icon(p) {
    var paths = ICONS[p.name] || ICONS.close;
    return h('svg', { className: cx('lm-ico', p.className), viewBox: '0 0 24 24', 'aria-hidden': true, style: p.size ? { width: p.size, height: p.size } : undefined },
      paths.map(function (d, i) { return h('path', { key: i, d: d }); }));
  }

  function Button(p) {
    var variant = p.variant || 'primary';
    var rest = Object.assign({}, p); delete rest.variant; delete rest.className; delete rest.small;
    return h('button', Object.assign({ type: 'button' }, rest, { className: cx('lm-btn', 'lm-btn-' + variant, p.small && 'lm-btn-sm', p.className) }), p.children);
  }

  function Switch(p) {
    return h('button', { type: 'button', role: 'switch', 'aria-checked': !!p.checked, 'aria-label': p.label, className: 'lm-switch', onClick: p.onChange ? function () { p.onChange(!p.checked); } : undefined });
  }

  function StatusBar(p) {
    var batt = p.battery == null ? 82 : p.battery;
    var battCls = batt <= 10 ? 'lm-crit' : batt <= 20 ? 'lm-warn' : null;
    return h('div', { className: 'lm-bar', role: 'status' },
      p.clock === '' ? h('span') : h('span', { className: 'lm-pill lm-surf' }, h('b', null, p.clock || '09:41'), p.micInUse ? h('span', { className: 'lm-dot', 'aria-label': 'microphone in use' }) : null),
      h('span', { className: 'lm-pill lm-surf' },
        h('span', { className: 'lm-mod lm-net' }, h(Icon, { name: 'wifi' }), p.network || 'oasis'),
        h('span', { className: cx('lm-mod', battCls) }, h(Icon, { name: 'battery' }), batt + '%' + (p.charging ? '+' : ''))));
  }

  function Osd(p) {
    var kind = p.kind || 'volume', v = p.value == null ? 80 : p.value;
    var label = kind === 'brightness' ? 'Brightness' : 'Volume';
    return h('div', { className: 'lm-osd lm-surf', role: 'status', 'aria-live': 'polite' },
      h(Icon, { name: kind === 'brightness' ? 'sun' : 'volume' }),
      h('div', { className: 'lm-osd-body' },
        h('div', { className: 'lm-osd-text' }, label + ' : ' + v + '%'),
        h('div', { className: 'lm-osd-bar' }, h('i', { style: { width: v + '%' } }))));
  }

  function QuickToggle(p) {
    return h('div', { className: cx('lm-qt', p.on && 'on') },
      h('button', { type: 'button', className: 'lm-qt-main', 'aria-pressed': !!p.on, onClick: p.onToggle },
        h(Icon, { name: p.icon || 'settings' }),
        h('span', { className: 'lm-qt-text' },
          h('span', { className: 'lm-qt-label' }, p.label),
          h('span', { className: 'lm-qt-sub' }, p.subtitle || (p.on ? 'On' : 'Off')))),
      p.menu ? h('button', { type: 'button', className: 'lm-qt-more', 'aria-label': p.label + ' options', onClick: p.onMenu }, h(Icon, { name: 'chevron', size: 16 })) : null);
  }

  function Slider(p) {
    var v = p.value == null ? 50 : p.value;
    return h('div', { className: 'lm-slider' },
      h(Icon, { name: p.icon || 'volume' }),
      h('input', { type: 'range', min: 0, max: 100, value: v, 'aria-label': p.label, className: 'lm-range', style: { '--v': v + '%' },
        onChange: function (e) { if (p.onChange) p.onChange(+e.target.value); } }),
      h('span', { className: 'lm-slider-val' }, v + '%'));
  }

  var DEFAULT_TOGGLES = [
    { id: 'wifi', label: 'Wi-Fi', subtitle: 'oasis', icon: 'wifi', on: true, menu: true },
    { id: 'bt', label: 'Bluetooth', subtitle: 'Off', icon: 'bluetooth', on: false, menu: true },
    { id: 'saver', label: 'Power', subtitle: 'Balanced', icon: 'leaf', on: false, menu: true },
    { id: 'night', label: 'Night Light', subtitle: 'Until 07:00', icon: 'moon', on: true },
    { id: 'plane', label: 'Airplane', subtitle: 'Off', icon: 'plane', on: false },
    { id: 'rotate', label: 'Rotate', subtitle: 'Locked', icon: 'rotate', on: false }
  ];

  function ControlPanel(p) {
    var st = React.useState(p.toggles || DEFAULT_TOGGLES), toggles = st[0], setToggles = st[1];
    var vol = React.useState(p.volume == null ? 80 : p.volume), bri = React.useState(p.brightness == null ? 40 : p.brightness);
    function flip(id) {
      if (p.onToggle) p.onToggle(id);
      setToggles(toggles.map(function (t) { return t.id === id ? Object.assign({}, t, { on: !t.on, subtitle: t.on ? 'Off' : (t.onSubtitle || 'On') }) : t; }));
    }
    return h('section', { className: 'lm-panel lm-surf', role: 'dialog', 'aria-label': 'Control panel', style: p.style },
      h('div', { className: 'lm-cp-top' },
        h('span', { className: 'lm-cp-batt' }, h(Icon, { name: 'battery', size: 18 }), (p.battery == null ? 82 : p.battery) + '%'),
        h('button', { type: 'button', className: 'lm-round', 'aria-label': 'Screenshot' }, h(Icon, { name: 'camera' })),
        h('button', { type: 'button', className: 'lm-round', 'aria-label': 'Settings' }, h(Icon, { name: 'settings' })),
        h('button', { type: 'button', className: 'lm-round', 'aria-label': 'Lock' }, h(Icon, { name: 'lock' })),
        h('button', { type: 'button', className: 'lm-round', 'aria-label': 'Power off' }, h(Icon, { name: 'power' }))),
      h('div', { className: 'lm-cp-sliders' },
        h(Slider, { icon: 'volume', label: 'Volume', value: vol[0], onChange: vol[1] }),
        h(Slider, { icon: 'sun', label: 'Brightness', value: bri[0], onChange: bri[1] })),
      h('div', { className: 'lm-cp-grid' }, toggles.map(function (t) {
        return h(QuickToggle, Object.assign({ key: t.id }, t, { onToggle: function () { flip(t.id); } }));
      })));
  }

  function Notification(p) {
    var crit = p.urgency === 'critical';
    return h('article', { className: cx('lm-note', crit && 'critical', p.banner && 'banner'), role: crit ? 'alert' : undefined },
      h('div', { className: 'lm-note-top' },
        crit ? h('span', { className: 'lm-urg' }, 'critical') : null,
        h('span', null, p.app || '~/system'),
        p.time ? h('time', null, p.time) : null,
        p.onDismiss !== false ? h('button', { type: 'button', className: 'lm-x', 'aria-label': 'Dismiss', onClick: p.onDismiss || undefined }, h(Icon, { name: 'close' })) : null),
      h('div', { className: 'lm-note-title' }, p.title),
      p.body ? h('div', { className: 'lm-note-body' }, p.body) : null,
      p.actions && p.actions.length ? h('div', { className: 'lm-note-actions' }, p.actions.map(function (a, i) {
        return h(Button, { key: a.label, small: true, variant: a.variant || (i === 0 ? (crit ? 'danger' : 'primary') : 'ghost'), onClick: a.onClick }, a.label);
      })) : null);
  }

  function NotificationPanel(p) {
    var st = React.useState(p.notifications || []), list = st[0], setList = st[1];
    var dnd = React.useState(!!p.dnd);
    function drop(i) { setList(list.filter(function (_, j) { return j !== i; })); }
    /* Bottom-up: newest sits at the bottom, nearest the thumb; older ones stack upwards. */
    return h('section', { className: 'lm-panel lm-surf', role: 'dialog', 'aria-label': 'Notifications', style: p.style },
      h('div', { className: 'lm-np-head' },
        h('div', { className: 'lm-np-title' }, 'Notifications', list.length ? h('span', null, list.length) : null)),
      list.length
        ? h('div', { className: 'lm-np-list' }, list.map(function (n, i) { return h(Notification, Object.assign({ key: n.title + i }, n, { onDismiss: function () { drop(i); } })); }))
        : h('div', { className: 'lm-np-empty' }, 'No notifications'),
      h('div', { className: 'lm-np-foot' },
        h('span', { className: 'lm-np-dnd' }, h(Switch, { label: 'Do not disturb', checked: dnd[0], onChange: dnd[1] }), 'Do not disturb'),
        list.length ? h(Button, { variant: 'ghost', small: true, onClick: function () { setList([]); if (p.onClear) p.onClear(); } }, 'Clear all') : null));
  }

  /* ---------- Wallpaper: the picture set in Settings, else the built-in dusk landscape ---------- */
  var STARS = [[38,64],[92,128],[150,48],[214,96],[262,40],[330,118],[372,70],[60,212],[120,250],[188,180],[248,226],[352,186],[24,290],[210,280],[170,300],[96,310]];
  function Wallpaper(p) {
    return h('div', { className: 'lm-wall', 'aria-hidden': true },
      p.src ? h('img', { className: 'lm-wall-img', src: p.src, alt: '' }) :
      h('svg', { viewBox: '0 0 400 760', preserveAspectRatio: 'xMidYMid slice' },
        h('defs', null, h('linearGradient', { id: 'lmsky', x1: 0, y1: 0, x2: 0, y2: 1 },
          h('stop', { offset: '0.1', className: 'w-sky0' }), h('stop', { offset: '0.5', className: 'w-sky1' }))),
        h('rect', { width: 400, height: 760, fill: 'url(#lmsky)' }),
        STARS.map(function (s, i) { return h('circle', { key: i, className: 'w-star', cx: s[0], cy: s[1], r: i % 3 ? 0.9 : 1.4 }); }),
        h('circle', { className: 'w-moon', cx: 318, cy: 272, r: 18 }),
        h('path', { className: 'w-far', d: 'M0 380 C 40 362 82 318 128 332 S 206 292 256 314 S 338 360 400 338 L400 760 L0 760 Z' }),
        h('path', { className: 'w-mid', d: 'M0 446 C 52 420 104 408 156 432 S 246 478 300 446 S 370 410 400 424 L400 760 L0 760 Z' }),
        h('path', { className: 'w-near', d: 'M0 520 C 64 494 128 500 190 526 S 302 560 400 506 L400 760 L0 760 Z' })),
      h('div', { className: 'lm-shade' }));
  }

  /* ---------- Rofi-style list rows ---------- */
  function highlight(name, q) {
    if (!q) return name;
    var out = [], qi = 0, lq = q.toLowerCase();
    for (var i = 0; i < name.length; i++) {
      var c = name[i];
      if (qi < lq.length && c.toLowerCase() === lq[qi]) { out.push(h('mark', { key: i }, c)); qi++; } else out.push(c);
    }
    return out;
  }
  function Row(p) {
    return h('li', { role: 'option', 'aria-selected': !!p.sel, tabIndex: 0, className: cx('lm-row', p.sel && 'sel'), onClick: p.onClick },
      h('span', { className: 'lm-row-glyph', 'aria-hidden': true }, p.icon ? h(Icon, { name: p.icon, size: 14 }) : (p.item.glyph || p.item.name.charAt(0).toUpperCase())),
      h('span', { className: 'lm-row-name' }, highlight(p.item.name, p.query)),
      p.item.hint ? h('span', { className: 'lm-row-hint' }, p.item.hint) : null);
  }

  /* ---------- Terminal: the Run tab ---------- */
  var SWATCHES = ['--accent', '--amber', '--danger', '--info', '--ink-muted', '--ink'];
  function runCmd(raw, env) {
    var cmd = raw.trim(), arg = cmd.split(/\s+/), c = arg[0];
    if (!cmd) return [];
    if (c === 'clear') return 'CLEAR';
    if (c === 'help') return [{ t: 'commands: help, ls, pwd, whoami, uname, uptime, date, echo, ip, nmcli, battery, neofetch, clear', k: 'dim' }];
    if (c === 'whoami') return [{ t: env.user }];
    if (c === 'pwd') return [{ t: '/home/' + env.user }];
    if (c === 'ls') return [{ t: 'Documents  Downloads  Music  Pictures  Projects  dotfiles' }];
    if (c === 'uname') return [{ t: arg[1] === '-r' ? '6.1.75-lumen-bluejay' : 'Linux pixel 6.1.75-lumen-bluejay aarch64 GNU/Linux' }];
    if (c === 'uptime') return [{ t: 'up 3 days, 4:12,  load average: 0.31, 0.24, 0.20' }];
    if (c === 'date') return [{ t: 'Fri Oct 16 09:41:07 IST 2026' }];
    if (c === 'echo') return [{ t: cmd.slice(5) }];
    if (c === 'ip') return [{ t: 'wlan0  UP  192.168.1.24/24' }, { t: 'rmnet0 UP  10.71.4.9/30', k: 'dim' }];
    if (c === 'nmcli') return [{ t: 'oasis   wifi  connected  ▂▄▆_' }, { t: 'eduroam wifi  --         ▂▄__', k: 'dim' }];
    if (c === 'battery') return [{ t: '82%  discharging  · 6h 10m left' }];
    if (c === 'neofetch' || c === 'fastfetch') return [
      { t: env.user + '@pixel', k: 'u' }, { t: 'os      Lumen OS (Halium 12)' }, { t: 'device  Pixel 6a (bluejay)' },
      { t: 'kernel  6.1.75-lumen' }, { t: 'shell   zsh 5.9' }, { t: 'theme   ' + env.theme }, { t: 'SW' }];
    return [{ t: 'lumen: command not found: ' + c, k: 'err' }];
  }
  function Ps(p) { return h('span', { className: 'lm-term-ps' }, h('span', { className: 'u' }, p.user + '@pixel'), ' ', h('span', { className: 'd' }, '~'), ' ', h('span', { className: 'c' }, '❯'), ' '); }
  function Terminal(p) {
    var user = p.user || 'rishi';
    var seed = p.history || [{ cmd: 'uname -r' }, { cmd: 'nmcli' }];
    var init = []; seed.forEach(function (s) { init.push({ ps: true, t: s.cmd }); runCmd(s.cmd, { user: user, theme: 'Night' }).forEach(function (l) { init.push(l); }); });
    var st = React.useState(init), lines = st[0], setLines = st[1];
    var v = React.useState(p.value || ''), val = v[0], setVal = v[1];
    var out = React.useRef(null);
    React.useEffect(function () { if (out.current) out.current.scrollTop = out.current.scrollHeight; }, [lines]);
    function run(cmd) {
      var res = runCmd(cmd, { user: user, theme: document.documentElement.getAttribute('data-theme') || 'Night' });
      if (p.onRun) p.onRun(cmd);
      setLines(res === 'CLEAR' ? [] : lines.concat([{ ps: true, t: cmd }], res)); setVal('');
    }
    var chips = p.chips || ['neofetch', 'ip', 'battery', 'uptime', 'ls', 'help'];
    return h('div', { className: 'lm-term' },
      h('div', { className: 'lm-term-out', ref: out, role: 'log', 'aria-label': 'Terminal output' },
        h('div', null, lines.map(function (l, i) {
          if (l.ps) return h('div', { key: i, className: 'lm-term-line' }, h(Ps, { user: user }), l.t);
          if (l.t === 'SW') return h('div', { key: i, className: 'lm-term-line' }, SWATCHES.map(function (s) { return h('span', { key: s, className: 'lm-term-sw', style: { background: 'var(' + s + ')' } }); }));
          return h('div', { key: i, className: cx('lm-term-line', l.k === 'err' && 'err', l.k === 'dim' && 'dim'), style: l.k === 'u' ? { color: 'var(--accent)', fontWeight: 700 } : undefined }, l.t);
        }))),
      h('div', { className: 'lm-term-chips' }, chips.map(function (c) { return h('button', { key: c, type: 'button', className: 'lm-term-chip', onClick: function () { run(c); } }, c); })),
      h('label', { className: 'lm-term-in' }, h(Ps, { user: user }),
        h('input', { value: val, 'aria-label': 'Command', spellCheck: false, autoCapitalize: 'off', autoComplete: 'off', placeholder: 'type a command',
          onChange: function (e) { setVal(e.target.value); }, onKeyDown: function (e) { if (e.key === 'Enter') run(val); } })));
  }

  /* ---------- Launcher: Apps / Run / Files ---------- */
  var DEFAULT_APPS = [
    { name: 'Terminal', glyph: '>', hint: '~/term' }, { name: 'Browser', hint: 'web' }, { name: 'Messages' }, { name: 'Music' }, { name: 'Camera' },
    { name: 'Settings', hint: 'sys' }, { name: 'Files' }, { name: 'Mail', hint: 'web app' }, { name: 'Maps', hint: 'web app' }, { name: 'Calendar' },
    { name: 'Telegram', hint: 'web app' }, { name: 'Notes' }, { name: 'Weather' }, { name: 'Clock' }, { name: 'Calculator' }, { name: 'Gallery' },
    { name: 'Contacts' }, { name: 'Phone' }, { name: 'Podcasts' }, { name: 'Recorder' }, { name: 'Translate', hint: 'web app' }, { name: 'Wallet' },
    { name: 'KeePassXC', hint: 'vault' }, { name: 'Discord', hint: 'web app' }, { name: 'YouTube', hint: 'web app' }, { name: 'Hacker News', hint: 'web app' },
    { name: 'Audio', hint: 'sys' }, { name: 'Volume Control', hint: 'sys' }, { name: 'Network', hint: 'sys' }, { name: 'Image Viewer' }
  ];
  var DEFAULT_FILES = [
    { name: 'lumen-shell.md', hint: '~/Projects' }, { name: 'config.kdl', hint: '~/.config/lumen' }, { name: 'cv-2026.pdf', hint: '~/Documents' },
    { name: 'wallpaper.png', hint: '~/Pictures' }, { name: 'notes.txt', hint: '~/Documents' }
  ];
  var TABS = [{ id: 'apps', label: 'Apps', icon: 'grid' }, { id: 'run', label: 'Run', icon: 'terminal' }, { id: 'files', label: 'Files', icon: 'folder' }];
  function matches(list, q) { if (!q) return list; var lq = q.toLowerCase(); return list.filter(function (it) { var n = it.name.toLowerCase(), qi = 0; for (var i = 0; i < n.length && qi < lq.length; i++) if (n[i] === lq[qi]) qi++; return qi === lq.length; }); }

  function Launcher(p) {
    var t = React.useState(p.tab || 'apps'), tab = t[0];
    var q = React.useState(p.query || ''), query = q[0];
    var items = matches(tab === 'files' ? (p.files || DEFAULT_FILES) : (p.items || DEFAULT_APPS), query);
    function setTab(id) { t[1](id); q[1](''); if (p.onTab) p.onTab(id); }
    return h('div', { className: 'lm-launch lm-surf', role: 'dialog', 'aria-label': 'Launcher', style: p.style },
      tab === 'run' ? h(Terminal, { user: p.user, history: p.history }) : h(React.Fragment, null,
        h('ul', { className: 'lm-list', role: 'listbox' }, items.map(function (it, i) {
          return h(Row, { key: it.name, item: it, query: query, sel: i === 0, icon: tab === 'files' ? 'file' : null, onClick: p.onPick ? function () { p.onPick(it, tab); } : undefined });
        })),
        h('div', { className: 'lm-search' },
          h('span', { className: 'lm-search-ico', 'aria-hidden': true }, h(Icon, { name: 'search' })),
          h('label', { className: 'lm-search-field' },
            h('input', { value: query, placeholder: tab === 'files' ? 'Search files...' : 'Search...', 'aria-label': 'Search', spellCheck: false,
              style: { flex: 1, minWidth: 0, border: 0, outline: 0, background: 'none', color: 'var(--ink)', font: 'inherit', caretColor: 'var(--accent)', padding: 0 },
              onChange: function (e) { q[1](e.target.value); } })))),
      h('div', { className: 'lm-tabs', role: 'tablist' }, TABS.map(function (x) {
        return h('button', { key: x.id, type: 'button', role: 'tab', 'aria-selected': tab === x.id, className: cx('lm-tab', tab === x.id && 'on'), onClick: function () { setTab(x.id); } }, h(Icon, { name: x.icon }), x.label);
      })));
  }

  /* ---------- Home: favourites ---------- */
  var DEFAULT_FAVS = [
    { name: 'Browser' }, { name: 'Camera' }, { name: 'Messages', note: 'Mum: call when free' }, { name: 'Music', note: 'Heroes Tonight' },
    { name: 'Phone' }, { name: 'Terminal', glyph: '>' }
  ];
  function Favorites(p) {
    var favs = p.apps || DEFAULT_FAVS;
    return h('nav', { className: 'lm-favs', 'aria-label': 'Favourite apps', style: p.style }, favs.map(function (a) {
      return h('button', { key: a.name, type: 'button', className: 'lm-pin', onClick: p.onOpen ? function () { p.onOpen(a); } : undefined },
        h('span', { className: 'lm-pin-glyph', 'aria-hidden': true }, a.glyph || a.name.charAt(0)),
        h('span', { className: 'lm-pin-name' }, a.name),
        h('span', { className: 'lm-pin-note' }, a.note || ''),
        a.note ? h('span', { className: 'lm-pin-dot', 'aria-label': 'has notification' }) : null);
    }));
  }

  /* ---------- App rail: A–Z on home's right edge, peeks a letter's apps ---------- */
  function groupByLetter(apps) {
    var g = {}, order = [];
    apps.slice().sort(function (a, b) { return a.name.localeCompare(b.name); }).forEach(function (a) {
      var L = a.name.charAt(0).toUpperCase(); if (!g[L]) { g[L] = []; order.push(L); } g[L].push(a);
    });
    return { groups: g, letters: order };
  }
  function AppRail(p) {
    var data = groupByLetter(p.apps || DEFAULT_APPS), keys = data.letters;
    var a = React.useState(p.letter || null), act = a[0];
    var o = React.useState(!!p.letter), open = o[0];
    var d = React.useState(false), dragging = d[0] || !!p.frozen;
    var ref = React.useRef(null);
    function setOpen(v) { o[1](v); if (p.onPeek) p.onPeek(v); }
    React.useEffect(function () { if (p.letter && p.onPeek) p.onPeek(true); }, []);
    function pick(e) {
      var r = ref.current.getBoundingClientRect();
      var i = Math.max(0, Math.min(keys.length - 1, Math.floor((e.clientY - r.top) / r.height * keys.length)));
      if (keys[i] !== act) a[1](keys[i]);
      if (!open) setOpen(true);
    }
    var ai = keys.indexOf(act), pct = ((ai + 0.5) / keys.length) * 100;
    var apps = act ? data.groups[act] : [];
    var peekPos = pct > 40 ? { bottom: (100 - pct) + '%', transform: 'translateY(22px)' } : { top: pct + '%', transform: 'translateY(-22px)' };
    return h('div', { className: 'lm-railzone', style: p.style },
      open ? h('div', { className: 'lm-peek-catch', onClick: function () { setOpen(false); a[1](null); } }) : null,
      h('div', { className: 'lm-railwrap' },
        h('div', { className: cx('lm-rail lm-surf', dragging && 'live'), ref: ref, role: 'slider', 'aria-label': 'Apps by letter', 'aria-valuetext': act || 'none',
          onPointerDown: function (e) { e.currentTarget.setPointerCapture(e.pointerId); d[1](true); pick(e); },
          onPointerMove: function (e) { if (d[0]) pick(e); },
          onPointerUp: function () { d[1](false); }, onPointerCancel: function () { d[1](false); } },
          keys.map(function (k, i) {
            var w = ai < 0 || !dragging ? 0 : Math.max(0, 1 - Math.abs(i - ai) / 3);
            return h('span', { key: k, className: cx('lm-rail-key', i === ai && open && 'on'), style: w ? { transform: 'translateX(' + (-w * 8) + 'px) scale(' + (1 + w * 0.25) + ')' } : undefined }, k);
          })),
        open && act ? h('div', { className: 'lm-peek lm-surf', style: peekPos, role: 'dialog', 'aria-label': 'Apps starting with ' + act },
          h('div', { className: 'lm-peek-head' }, h('span', { className: 'lm-peek-letter' }, act), h('span', { className: 'lm-peek-count' }, apps.length + (apps.length === 1 ? ' app' : ' apps'))),
          h('ul', { className: 'lm-list', role: 'listbox' }, apps.map(function (x, i) {
            return h(Row, { key: x.name, item: x, sel: i === 0, onClick: function () { setOpen(false); if (p.onOpen) p.onOpen(x); } });
          }))) : null));
  }

  /* ---------- Lock screen ---------- */
  var DEFAULT_LOCK_NOTES = [{ app: 'Messages', count: 2 }, { app: 'Mail', count: 1 }, { app: 'Battery', text: 'at 9%', urgency: 'critical' }];
  function LockScreen(p) {
    var m = React.useState(p.mode || 'locked'), mode = m[0];
    var d = React.useState(p.digits || 0), n = d[0];
    var len = p.pinLength || 4, done = n >= len;
    function press(k) { if (k === 'del') d[1](Math.max(0, n - 1)); else if (n < len) { d[1](n + 1); if (n + 1 === len && p.onUnlock) p.onUnlock(); } }
    var notes = p.notifications || DEFAULT_LOCK_NOTES;
    return h('div', { className: 'lm-lock' },
      h('div', { className: 'lm-lock-time', style: mode === 'pin' ? { top: 72 } : undefined },
        h('div', { className: 'lm-lock-clock', style: mode === 'pin' ? { fontSize: 56, lineHeight: '56px' } : undefined }, p.clock || '09:41'),
        h('div', { className: 'lm-lock-date' }, p.date || 'Fri 16 Oct', '  ', h('b', null, p.weather || '12° showers'))),
      h('div', { className: 'lm-lock-bottom' },
        mode === 'pin' ? h('div', { className: 'lm-pinpad lm-surf', role: 'dialog', 'aria-label': 'Enter PIN' },
          h('div', { className: 'lm-pin-title' }, done ? 'Unlocked' : 'Enter PIN'),
          h('div', { className: 'lm-pin-dots', 'aria-label': n + ' of ' + len + ' digits' }, Array.apply(null, Array(len)).map(function (_, i) { return h('i', { key: i, className: i < n ? 'on' : '' }); })),
          h('div', { className: 'lm-keys' },
            ['1', '2', '3', '4', '5', '6', '7', '8', '9'].map(function (k) { return h('button', { key: k, type: 'button', className: 'lm-key', onClick: function () { press(k); } }, k); }),
            h('button', { type: 'button', className: 'lm-key fn', 'aria-label': 'Use fingerprint', onClick: function () { m[1]('locked'); d[1](0); } }, h(Icon, { name: 'fingerprint', size: 22 })),
            h('button', { type: 'button', className: 'lm-key', onClick: function () { press('0'); } }, '0'),
            h('button', { type: 'button', className: 'lm-key fn', 'aria-label': 'Delete', onClick: function () { press('del'); } }, '⌫'))) :
        h(React.Fragment, null,
          h('div', { className: 'lm-lock-notes', 'aria-label': 'Notifications (content hidden until unlocked)' }, notes.map(function (x, i) {
            return h('div', { key: i, className: cx('lm-lock-note lm-surf', x.urgency === 'critical' && 'critical') },
              h('span', { className: 'lm-row-glyph', 'aria-hidden': true }, x.app.charAt(0)),
              h('span', { className: 'lm-lock-note-app' }, x.app),
              h('span', { className: 'lm-lock-note-n' }, x.text || (x.count + ' new')));
          })),
          h('div', { className: 'lm-lock-row' },
            h('button', { type: 'button', className: 'lm-round', 'aria-label': 'Torch' }, h(Icon, { name: 'flash' })),
            h('button', { type: 'button', className: 'lm-finger', onClick: function () { m[1]('pin'); } },
              h('span', { className: 'lm-finger-ring' }, h(Icon, { name: 'fingerprint' })),
              h('span', { className: 'lm-finger-hint' }, 'touch to unlock · tap for PIN')),
            h('button', { type: 'button', className: 'lm-round', 'aria-label': 'Camera' }, h(Icon, { name: 'camera' }))))));
  }

  /* ---------- Shell ---------- */
  function Shell(p) {
    var open = p.open || 'none', locked = open === 'lock' || open === 'pin';
    var peek = React.useState(false);
    var where = { controls: 'from-left', notifications: 'from-right', launcher: 'from-centre' }[open];
    return h('div', { className: 'lm-phone', style: p.style },
      h(Wallpaper, { src: locked ? (p.lockWallpaper || p.wallpaper) : p.wallpaper }),
      locked ? h(LockScreen, { mode: open === 'pin' ? 'pin' : 'locked', digits: p.digits, clock: p.clock, date: p.date, notifications: p.lockNotifications }) :
      (p.children || h(React.Fragment, null,
        h('div', { className: 'lm-home', style: where ? { opacity: 0 } : undefined },
          h('div', { className: 'lm-home-clock' }, p.clock || '09:41'),
          h('div', { className: 'lm-home-date' }, p.date || 'Fri 16 Oct', '  ', h('b', null, p.weather || '12° showers'))),
        h(Favorites, { apps: p.favorites, onOpen: p.onOpen, style: where ? { opacity: 0, pointerEvents: 'none' } : (peek[0] ? { opacity: 0.3 } : undefined) }),
        p.rail === false || where ? null : h(AppRail, { apps: p.apps, letter: p.railLetter, frozen: p.railFrozen, onOpen: p.onOpen, onPeek: peek[1] }))),
      where ? h('div', { className: 'lm-scrim' }) : null,
      h('div', { style: { position: 'absolute', top: 0, left: 0, right: 0 } }, h(StatusBar, { clock: locked ? '' : p.clock, battery: p.battery, network: p.network })),
      p.osd ? h('div', { className: 'lm-osd-slot' }, h(Osd, p.osd)) : null,
      where ? h('div', { className: cx('lm-dock', where) },
        open === 'controls' ? h(ControlPanel, { battery: p.battery }) :
        open === 'notifications' ? h(NotificationPanel, { notifications: p.notifications }) :
        h(Launcher, { tab: p.launcherTab, query: p.query, items: p.launcherItems, history: p.history })) : null,
      h('div', { className: 'lm-gesture', 'aria-hidden': true },
        h('i', { className: open === 'controls' ? 'lit' : '' }),
        h('i', { className: cx('home', open === 'launcher' && 'lit') }),
        h('i', { className: open === 'notifications' ? 'lit' : '' })));
  }

  window.Lumen = { Shell: Shell, LockScreen: LockScreen, Wallpaper: Wallpaper, Favorites: Favorites, AppRail: AppRail, StatusBar: StatusBar, Osd: Osd, ControlPanel: ControlPanel, QuickToggle: QuickToggle, Slider: Slider, NotificationPanel: NotificationPanel, Notification: Notification, Launcher: Launcher, Terminal: Terminal, Switch: Switch, Button: Button, Icon: Icon };
})();
