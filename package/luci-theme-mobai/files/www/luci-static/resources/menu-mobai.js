'use strict';
'require baseclass';
'require ui';

/*
 * Mobai 菜单渲染器
 *  - 侧栏导航（图标 + 文字），可切换为纯图标栏（图标栏模式下子菜单浮出）
 *  - Ctrl+K / "/" 命令面板：搜索所有可访问页面
 *  - 外观面板：明暗（自动/浅/深）、侧栏形态、动效、登录背景
 *  - 明暗切换按钮 + 移动端抽屉
 * 所有偏好存在 localStorage，不写路由器配置。
 */

const K_THEME = 'mobai.theme';
const K_RAIL = 'mobai.rail';
const K_MOTION = 'mobai.motion';
const K_LOGIN = 'mobai.login';

const ICON_PATHS = {
	home: [ 'M3.5 10.8 12 3.5l8.5 7.3', 'M5.5 9.5V20.5h13V9.5', 'M9.5 20.5v-6h5v6' ],
	status: [ 'M3 12h3.2l2.3-5.6 3 11.2 2.3-5.6H21' ],
	system: [ 'M4 7h8.4M17.6 7H20', 'M4 17h4.4M13.6 17H20',
		'M15.6 7a2 2 0 1 0 4 0 2 2 0 1 0-4 0', 'M11.6 17a2 2 0 1 0 4 0 2 2 0 1 0-4 0' ],
	network: [ 'M12 3.6a1.9 1.9 0 1 0 0 3.8 1.9 1.9 0 0 0 0-3.8', 'M12 7.4v4',
		'M6 20.2v-3.6h12v3.6', 'M6 16.6l6-5.2M18 16.6l-6-5.2' ],
	services: [ 'M4.6 4.6h6v6h-6z', 'M13.4 4.6h6v6h-6z', 'M4.6 13.4h6v6h-6z', 'M13.4 13.4h6v6h-6z' ],
	vpn: [ 'M12 3.4l7 2.8v5.4c0 4.6-3 7.6-7 9-4-1.4-7-4.4-7-9V6.2z' ],
	firewall: [ 'M12 3.4l7 2.8v5.4c0 4.6-3 7.6-7 9-4-1.4-7-4.4-7-9V6.2z', 'M9.2 12l2 2 3.7-3.8' ],
	statistics: [ 'M5.6 19.4V10', 'M12 19.4V4.6', 'M18.4 19.4v-6' ],
	cellular: [ 'M12 20v-6', 'M8.4 14.6a5.1 5.1 0 0 1 7.2 0', 'M5.6 11.8a9.1 9.1 0 0 1 12.8 0', 'M12 19.6h.01' ],
	nas: [ 'M4 6.5h16v11H4z', 'M7.4 13.6h9.2', 'M7.4 10.2h.01', 'M10.4 10.2h.01' ],
	logout: [ 'M14.4 5.6H6.6v12.8h7.8', 'M12.6 12h7.4', 'M17 8.6 20.4 12 17 15.4' ],
	docker: [ 'M22 12.54c-1.804 -.345 -2.701 -1.08 -3.523 -2.94c-.487 .696 -1.102 1.568 -.92 2.4c.028 .238 -.32 1 -.557 1h-14c0 5.208 3.164 7 6.196 7c4.124 .022 7.828 -1.376 9.854 -5c1.146 -.101 2.296 -1.505 2.95 -2.46', 'M5 10h3v3h-3l0 -3', 'M8 10h3v3h-3l0 -3', 'M11 10h3v3h-3l0 -3', 'M8 7h3v3h-3l0 -3', 'M11 7h3v3h-3l0 -3', 'M11 4h3v3h-3l0 -3', 'M4.571 18c1.5 0 2.047 -.074 2.958 -.78', 'M10 16l0 .01' ],
	default: [ 'M4.6 7h14.8', 'M4.6 12h14.8', 'M4.6 17h9.4' ]
};

const GEAR = [ 'M12 15.2a3.2 3.2 0 1 0 0-6.4 3.2 3.2 0 0 0 0 6.4',
	'M19.4 15a1.7 1.7 0 0 0 .3 1.9l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.9-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.9.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.9 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1A1.7 1.7 0 0 0 4.6 9a1.7 1.7 0 0 0-.3-1.9l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.9.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.9-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.9V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z' ];

function lsGet(key, fallback) {
	try {
		const v = localStorage.getItem(key);
		return (v == null) ? fallback : v;
	} catch (e) { return fallback; }
}

function lsSet(key, value) {
	try { localStorage.setItem(key, value); } catch (e) {}
}

const SVGNS = 'http://www.w3.org/2000/svg';

/* 必须走 createElementNS：HTML 文档里 createElement('svg') 得到的是未知元素，画不出来 */
function svg(paths, size) {
	const el = document.createElementNS(SVGNS, 'svg');

	el.setAttribute('viewBox', '0 0 24 24');
	el.setAttribute('width', size || 18);
	el.setAttribute('height', size || 18);
	el.setAttribute('fill', 'none');
	el.setAttribute('stroke', 'currentColor');
	el.setAttribute('stroke-width', '1.7');
	el.setAttribute('stroke-linecap', 'round');
	el.setAttribute('stroke-linejoin', 'round');
	el.setAttribute('aria-hidden', 'true');

	paths.forEach((d) => {
		const path = document.createElementNS(SVGNS, 'path');

		path.setAttribute('d', d);
		el.appendChild(path);
	});

	return el;
}

function iconKey(name, title) {
	const s = ((name || '') + ' ' + (title || '')).toLowerCase();

	if (/dashboard|home|主页|仪表盘/.test(s)) return 'home';
	if (/firewall|防火墙/.test(s)) return 'firewall';
	/* 蜂窝网络/网络存储 都含"网络"，必须先判 */
	if (/cellular|modem|4g|5g|sim|蜂窝/.test(s)) return 'cellular';
	if (/nas|storage|disk|存储/.test(s)) return 'nas';
	if (/logout|signout|退出|reboot|重启/.test(s)) return 'logout';
	if (/status|overview|状态/.test(s)) return 'status';
	if (/system|系统/.test(s)) return 'system';
	if (/network|网络/.test(s)) return 'network';
	if (/service|服务/.test(s)) return 'services';
	if (/docker|容器/.test(s)) return 'docker';
	if (/vpn|tunnel|wireguard/.test(s)) return 'vpn';
	if (/statistic|统计/.test(s)) return 'statistics';

	return 'default';
}

return baseclass.extend({
	__init__() {
		this.tree = null;

		ui.menu.load().then((tree) => {
			this.tree = tree;
			this.render(tree);
		});

		this.initDarkToggle();
		this.initDrawer();
		this.initAccordion();
		this.initPalette();
		this.initAppearance();
		this.initRailToggle();
	},

	/* ------------------------------------------------------------ 状态应用 */

	applyTheme(mode) {
		const root = document.documentElement;
		const auto = (mode !== 'light' && mode !== 'dark');
		const dark = (mode === 'dark') ||
			(auto && !!(window.matchMedia && matchMedia('(prefers-color-scheme: dark)').matches));

		root.setAttribute('data-theme-mode', mode || 'auto');
		root.setAttribute('data-darkmode', dark ? 'true' : 'false');

		lsSet(K_THEME, mode || 'auto');

		if (auto && window.matchMedia && !this._mqBound) {
			this._mqBound = true;
			const mq = matchMedia('(prefers-color-scheme: dark)');
			const handler = () => {
				if ((lsGet(K_THEME, 'auto')) === 'auto')
					this.applyTheme('auto');
			};

			if (mq.addEventListener) mq.addEventListener('change', handler);
			else if (mq.addListener) mq.addListener(handler);
		}
	},

	applyRail(on) {
		document.documentElement.setAttribute('data-rail', on ? 'true' : 'false');
		lsSet(K_RAIL, on ? '1' : '0');

		if (this.appState)
			this.appState.rail = !!on;

		this.syncRailToggle();
		this.syncAppearance();
	},

	syncRailToggle() {
		const btn = document.getElementById('mobai-rail-toggle');

		if (!btn)
			return;

		const on = document.documentElement.getAttribute('data-rail') === 'true';
		const label = on ? _('Expand sidebar') : _('Collapse sidebar');

		btn.title = label;
		btn.setAttribute('aria-label', label);
		btn.setAttribute('aria-pressed', on ? 'true' : 'false');
	},

	applyMotion(on) {
		document.documentElement.setAttribute('data-motion', on ? 'on' : 'off');
		lsSet(K_MOTION, on ? 'on' : 'off');
	},

	/* ------------------------------------------------------------ 侧栏渲染 */

	/* 真实 LuCI 的菜单树是 root -> 模式(admin) -> 栏目 -> 子页。
	   ui.menu.load() 返回最外层 root，直接画只会得到一个"管理权"，
	   所以要先下钻到模式节点；没有模式层的精简树则直接用 root。 */
	/* 当前路径：优先 dispatchpath；它为空时退回 location.pathname（有些固件在首页不填） */
	curPath() {
		const dp = L.env.dispatchpath || [];

		if (dp.length)
			return dp.slice();

		return (location.pathname || '').split('/')
			.filter((x) => x && x !== 'cgi-bin' && x !== 'luci');
	},

	render(tree) {
		const dp = this.curPath();
		const top = document.querySelector('#topmenu');
		const modes = ui.menu.getChildren(tree);
		let root = tree, base = '';

		if (modes.length === 1 && (modes[0].name === 'admin' || dp[0] === modes[0].name)) {
			root = modes[0];
			base = modes[0].name;
		}

		this._dp = dp;
		this._sec = null;
		this._secIdx = -1;
		this._base = base;

		/* 定位当前一级栏目：URL 可能带 admin 前缀，按名字匹配到哪层算哪层 */
		const kids = ui.menu.getChildren(root);

		for (let i = 0; i < dp.length; i++) {
			const hit = kids.filter((k) => k.name === dp[i])[0];

			if (hit) {
				this._sec = hit;
				this._secIdx = i;
				break;
			}
		}

		if (top)
			top.innerHTML = '';

		this.renderMainMenu(root, base, 0);

		if (this._sec)
			this.renderTabs(base, dp);
	},

	/* 页签只用于三级以下的子栏目（如 PON 高级设置下的 状态/配置/硬件/诊断）。
	   一级栏目（网络/状态等）的子页已经在侧栏下拉里，不再重复渲染横向导航条。 */
	renderTabs(base, dp) {
		const container = document.querySelector('#tabmenu');

		if (!container)
			return;

		container.innerHTML = '';

		const tree = this.tree;

		if (!tree || !dp || !dp.length)
			return;

		/* dispatchpath 偶尔不带模式前缀，补全后再沿菜单树下钻 */
		const path = (base && dp[0] !== base) ? [ base ].concat(dp) : dp.slice();
		let node = tree, parent = null, parentPath = [], nodePath = [];

		for (let i = 0; i < path.length; i++) {
			const next = node && node.children ? node.children[path[i]] : null;

			if (!next)
				break;

			parent = node;
			parentPath = nodePath.slice();
			node = next;
			nodePath = nodePath.concat(path[i]);
		}

		const minParentDepth = (base && path[0] === base) ? 3 : 2;
		let tabParent = null, tabPath = [];

		if (node && ui.menu.getChildren(node).length >= 2) {
			/* URL 停在子栏目节点上（如 /admin/network/pon，由 firstchild 打开默认子页） */
			tabParent = node;
			tabPath = nodePath;
		}
		else if (parent && parentPath.length >= minParentDepth && ui.menu.getChildren(parent).length >= 2) {
			/* URL 指向子页（如 /admin/network/pon/config）：渲染其父栏目的子页 */
			tabParent = parent;
			tabPath = parentPath;
		}

		if (!tabParent)
			return;

		const children = ui.menu.getChildren(tabParent);

		if (children.length < 2)
			return;

		const activeName = path[tabPath.length];
		const tabUrl = tabPath.join('/');
		const ul = E('ul', { 'class': 'tabs' });

		children.forEach((child) => {
			ul.appendChild(E('li', { 'class': child.name === activeName ? 'active' : '' }, [
				E('a', { 'href': L.url(tabUrl, child.name) }, [ _(child.title) ])
			]));
		});

		container.appendChild(ul);
		container.style.display = '';
	},

	renderMainMenu(tree, url, level) {
		const ul = level ? E('ul', { 'class': 'dropdown-menu' }) : document.querySelector('#topmenu');
		const dp = this._dp || [];

		if (!ul)
			return E([]);

		const children = ui.menu.getChildren(tree);

		if (children.length == 0 || level > 1)
			return E([]);

		children.forEach((child) => {
			const submenu = this.renderMainMenu(child, url + '/' + child.name, (level || 0) + 1);
			const hasSub = !level && submenu.firstElementChild;
			const isActive = (!level && this._secIdx >= 0 && dp[this._secIdx] === child.name) ||
				(level === 1 && this._secIdx >= 0 && dp[this._secIdx + 1] === child.name);
			const classes = [];

			if (hasSub)
				classes.push('dropdown');
			if (isActive)
				classes.push('active');
			if (hasSub && isActive)
				classes.push('open');

			const label = _(child.title);

			const linkClass = [ hasSub ? 'menu' : '', (isActive && !level) ? 'active' : '' ].join(' ').trim();

			const link = E('a', {
				'class': linkClass,
				'href': hasSub ? '#' : L.url(url, child.name),
				'title': (!level) ? label : null
			}, []);

			if (hasSub && !level)
				link.setAttribute('aria-expanded', isActive ? 'true' : 'false');

			if (isActive && !level)
				link.setAttribute('aria-current', 'page');

			if (!level) {
				link.appendChild(E('span', { 'class': 'nav-icon' }, [ svg(ICON_PATHS[iconKey(child.name, child.title)]) ]));
				link.appendChild(E('span', { 'class': 'nav-label' }, [ label ]));
			}
			else {
				link.appendChild(document.createTextNode(label));
			}

			ul.appendChild(E('li', { 'class': classes.join(' ') }, [ link, submenu ]));
		});

		ul.style.display = '';

		return ul;
	},

	/* ------------------------------------------------------------ 明暗按钮 */

	initDarkToggle() {
		if (document.getElementById('mobai-darktoggle'))
			return;

		const sun = svg([ 'M12 7.8a4.2 4.2 0 1 0 0 8.4 4.2 4.2 0 0 0 0-8.4',
			'M12 2.2v2.4M12 19.4v2.4M2.2 12h2.4M19.4 12h2.4M5.1 5.1l1.7 1.7M17.2 17.2l1.7 1.7M18.9 5.1l-1.7 1.7M6.8 17.2l-1.7 1.7' ]);

		const moon = svg([ 'M20.4 14.2A8.6 8.6 0 1 1 9.8 3.6a6.9 6.9 0 0 0 10.6 10.6z' ]);

		sun.classList.add('ico-sun');
		moon.classList.add('ico-moon');

		const btn = E('button', {
			'id': 'mobai-darktoggle',
			'class': 'mobai-darktoggle',
			'type': 'button',
			'title': _('Dark mode'),
			'aria-label': _('Dark mode')
		}, [ sun, moon ]);

		btn.addEventListener('click', () => {
			const dark = document.documentElement.getAttribute('data-darkmode') === 'true';
			this.applyTheme(dark ? 'light' : 'dark');
			this.syncAppearance();
		});

		const hook = document.querySelector('.mb-sidebar-foot') || document.body;

		hook.appendChild(btn);
	},

	/* ------------------------------------------------------------ 移动端抽屉 */

	initDrawer() {
		const btn = document.querySelector('.mb-navtoggle');
		const scrim = document.getElementById('mbscrim');
		const nav = document.getElementById('topmenu');

		const close = () => document.body.classList.remove('mb-nav-open');

		if (btn)
			btn.addEventListener('click', () => document.body.classList.toggle('mb-nav-open'));

		if (scrim)
			scrim.addEventListener('click', close);

		if (nav)
			nav.addEventListener('click', (ev) => {
				const a = ev.target.closest('a');

				if (!a || a.classList.contains('menu'))
					return;

				close();
			});
	},

	/* ------------------------------------------------------------ 一级栏目手风琴 */

	/* 点击一级分类：展开/收起子菜单，并把选中态（高亮）移到该分类上。
	   选中并展开的一级分类同时带 active + open；收起后仍保留 active 高亮。 */
	initAccordion() {
		const nav = document.getElementById('topmenu');

		if (!nav || nav._mbAccordionBound)
			return;

		nav._mbAccordionBound = true;

		nav.addEventListener('click', (ev) => {
			const link = ev.target.closest('#topmenu > li > a.menu');

			if (!link)
				return;

			ev.preventDefault();
			ev.stopPropagation();

			const li = link.parentElement;
			const wasOpen = li.classList.contains('active') && li.classList.contains('open');

			nav.querySelectorAll(':scope > li').forEach((item) => {
				item.classList.remove('open');

				if (item !== li) {
					item.classList.remove('active');

					const itemLink = item.querySelector(':scope > a');

					if (itemLink) {
						itemLink.classList.remove('active');
						if (itemLink.hasAttribute('aria-expanded'))
							itemLink.setAttribute('aria-expanded', 'false');
					}
				}
			});

			if (wasOpen) {
				link.setAttribute('aria-expanded', 'false');
				return;
			}

			li.classList.add('active', 'open');
			link.classList.add('active');
			link.setAttribute('aria-expanded', 'true');
		});
	},

	/* ------------------------------------------------------------ 侧栏收起按钮 */

	initRailToggle() {
		if (document.getElementById('mobai-rail-toggle'))
			return;

		const btn = E('button', {
			'id': 'mobai-rail-toggle',
			'class': 'mb-iconbtn mb-rail-toggle',
			'type': 'button'
		}, [ svg([ 'M14.5 6.5L9 12l5.5 5.5' ]) ]);

		btn.addEventListener('click', (ev) => {
			ev.stopPropagation();

			const on = document.documentElement.getAttribute('data-rail') === 'true';

			this.applyRail(!on);
		});

		const hook = document.querySelector('.mb-sidebar-foot') || document.body;
		const appBtn = document.getElementById('mobai-appearance-btn');

		if (appBtn && appBtn.parentNode === hook)
			hook.insertBefore(btn, appBtn);
		else
			hook.insertBefore(btn, hook.firstChild);

		this.railBtn = btn;
		this.syncRailToggle();
	},

	/* ------------------------------------------------------------ 命令面板 */

	paletteEntries(tree) {
		const out = [];

		const walk = (node, url, trail) => {
			ui.menu.getChildren(node).forEach((child) => {
				const title = _(child.title);
				const path = url + (url ? '/' : '') + child.name;
				const nextTrail = trail.concat([ title ]);
				const kids = ui.menu.getChildren(child);

				if (kids.length == 0)
					out.push({ title: title, path: path, trail: nextTrail });
				else if (trail.length < 3)
					walk(child, path, nextTrail);
			});
		};

		walk(tree, '', []);

		return out;
	},

	rank(entries, query) {
		const q = query.trim().toLowerCase();

		if (!q)
			return entries.slice(0, 40);

		const scored = [];

		entries.forEach((e) => {
			const t = e.title.toLowerCase();
			const trail = e.trail.join(' ').toLowerCase();
			let score = -1;

			if (t === q) score = 0;
			else if (t.indexOf(q) === 0) score = 1;
			else if (new RegExp('(^|[\\s\\-_/])' + q.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')).test(t)) score = 2;
			else if (t.indexOf(q) >= 0) score = 3;
			else if (trail.indexOf(q) >= 0) score = 4;

			if (score >= 0)
				scored.push([ score, e ]);
		});

		scored.sort((a, b) => (a[0] - b[0]) || a[1].title.localeCompare(b[1].title));

		return scored.slice(0, 40).map((x) => x[1]);
	},

	initPalette() {
		let entries = null, sel = 0, results = [], overlay, input, list;

		const close = () => {
			overlay.hidden = true;
			document.body.classList.remove('mb-palette-open');
		};

		const renderList = () => {
			list.textContent = '';

			if (!results.length) {
				list.appendChild(E('li', { 'class': 'mb-palette-empty' }, [ _('No matching page') ]));
				return;
			}

			results.forEach((e, i) => {
				const trail = e.trail.slice(0, -1).join(' / ');
				const li = E('li', { 'class': i === sel ? 'sel' : '' }, [
					E('a', { 'href': L.url.apply(L, e.path.split('/')) }, [
						E('span', { 'class': 'mb-palette-title' }, [ e.title ]),
						trail ? E('span', { 'class': 'mb-palette-trail' }, [ trail ]) : ''
					])
				]);

				li.addEventListener('mousemove', () => {
					if (sel !== i) { sel = i; renderList(); }
				});

				list.appendChild(li);
			});
		};

		const refresh = () => {
			if (!entries) entries = this.paletteEntries(this.tree || { children: {} });
			results = this.rank(entries, input.value);
			sel = 0;
			renderList();
		};

		const open = () => {
			if (!overlay) build();
			overlay.hidden = false;
			document.body.classList.add('mb-palette-open');
			input.value = '';
			refresh();
			setTimeout(() => input.focus(), 10);
		};

		const build = () => {
			overlay = E('div', { 'class': 'mb-palette', 'hidden': '' });
			const box = E('div', { 'class': 'mb-palette-box' });

			const head = E('div', { 'class': 'mb-palette-head' }, [
				E('span', { 'class': 'mb-palette-glass' }, [ svg([ 'M11 4.6a6.4 6.4 0 1 0 0 12.8 6.4 6.4 0 0 0 0-12.8', 'M15.6 15.6L20 20' ]) ]),
				input,
				E('kbd', {}, [ 'Esc' ])
			]);

			list = E('ul', { 'class': 'mb-palette-list' });

			box.appendChild(head);
			box.appendChild(list);
			box.appendChild(E('div', { 'class': 'mb-palette-foot' }, [ _('↑↓ to move · Enter to open · Esc to close') ]));
			overlay.appendChild(box);
			overlay.addEventListener('click', (ev) => { if (ev.target === overlay) close(); });
			document.body.appendChild(overlay);
		};

		input = E('input', {
			'type': 'text',
			'class': 'mb-palette-input',
			'placeholder': _('Search pages…'),
			'autocomplete': 'off',
			'spellcheck': 'false'
		});

		input.addEventListener('input', refresh);

		input.addEventListener('keydown', (ev) => {
			if (ev.key === 'ArrowDown' || (ev.key === 'n' && ev.ctrlKey)) {
				ev.preventDefault();
				if (results.length) { sel = (sel + 1) % results.length; renderList(); }
			}
			else if (ev.key === 'ArrowUp' || (ev.key === 'p' && ev.ctrlKey)) {
				ev.preventDefault();
				if (results.length) { sel = (sel - 1 + results.length) % results.length; renderList(); }
			}
			else if (ev.key === 'Enter') {
				ev.preventDefault();
				if (results[sel]) location.href = L.url.apply(L, results[sel].path.split('/'));
			}
			else if (ev.key === 'Escape') {
				ev.preventDefault();
				close();
			}
		});

		document.addEventListener('keydown', (ev) => {
			const tag = (ev.target.tagName || '').toLowerCase();
			const typing = tag === 'input' || tag === 'textarea' || tag === 'select' || ev.target.isContentEditable;

			if ((ev.ctrlKey || ev.metaKey) && ev.key.toLowerCase() === 'k') {
				ev.preventDefault();
				open();
			}
			else if (ev.key === '/' && !typing) {
				ev.preventDefault();
				open();
			}
			else if (ev.key === 'Escape' && overlay && !overlay.hidden) {
				close();
			}
		});
	},

	/* ------------------------------------------------------------ 外观面板 */

	initAppearance() {
		/* 重复渲染时不要挂第二个面板/齿轮 */
		if (document.getElementById('mobai-appearance-btn'))
			return;

		this.appState = {
			theme: lsGet(K_THEME, 'auto'),
			rail: lsGet(K_RAIL, '0') === '1',
			motion: lsGet(K_MOTION, 'on') !== 'off',
			login: lsGet(K_LOGIN, 'packets') !== 'none'
		};

		const btn = E('button', {
			'id': 'mobai-appearance-btn',
			'class': 'mb-iconbtn mb-appearance-btn',
			'type': 'button',
			'title': _('Appearance'),
			'aria-label': _('Appearance')
		}, [ svg(GEAR, 17) ]);

		const panel = E('div', { 'class': 'mb-appearance', 'hidden': '' });

		const row = (label, key, options) => {
			const seg = E('div', { 'class': 'mb-seg', 'role': 'group' });

			options.forEach((opt) => {
				const b = E('button', {
					'type': 'button',
					'class': 'mb-seg-btn',
					'data-key': key,
					'data-value': String(opt.value)
				}, [ opt.label ]);

				b.addEventListener('click', () => {
					this.appState[key] = opt.value;
					this.applyState(key);
					this.syncAppearance();
				});

				seg.appendChild(b);
			});

			return E('div', { 'class': 'mb-appearance-row' }, [
				E('span', { 'class': 'mb-appearance-label' }, [ label ]),
				seg
			]);
		};

		panel.appendChild(row(_('Theme'), 'theme', [
			{ value: 'auto', label: _('Auto') },
			{ value: 'light', label: _('Light') },
			{ value: 'dark', label: _('Dark') }
		]));
		panel.appendChild(row(_('Sidebar'), 'rail', [
			{ value: false, label: _('Full') },
			{ value: true, label: _('Icons') }
		]));
		panel.appendChild(row(_('Motion'), 'motion', [
			{ value: true, label: _('On') },
			{ value: false, label: _('Off') }
		]));
		panel.appendChild(row(_('Login'), 'login', [
			{ value: 'packets', label: _('Packets') },
			{ value: 'none', label: _('Plain') }
		]));

		const reset = E('button', { 'type': 'button', 'class': 'mb-appearance-reset' }, [ _('Reset') ]);

		reset.addEventListener('click', () => {
			this.appState = { theme: 'auto', rail: false, motion: true, login: 'packets' };
			Object.keys(this.appState).forEach((k) => this.applyState(k));
			this.syncAppearance();
		});

		panel.appendChild(reset);

		const setPanel = (open) => {
			panel.hidden = !open;
			btn.classList.toggle('active', open);
		};

		btn.addEventListener('click', (ev) => {
			ev.stopPropagation();
			setPanel(panel.hidden);
		});

		document.addEventListener('click', (ev) => {
			if (!panel.hidden && !panel.contains(ev.target) && ev.target !== btn)
				setPanel(false);
		});

		document.addEventListener('keydown', (ev) => {
			if (ev.key === 'Escape' && !panel.hidden)
				setPanel(false);
		});

		const hook = document.querySelector('.mb-sidebar-foot') || document.body;

		hook.insertBefore(panel, hook.firstChild);
		hook.insertBefore(btn, panel);

		this.panel = panel;
		this.appBtn = btn;

		this.syncAppearance();
	},

	applyState(key) {
		const v = this.appState[key];

		if (key === 'theme') this.applyTheme(v);
		else if (key === 'rail') this.applyRail(v);
		else if (key === 'motion') this.applyMotion(v);
		else if (key === 'login') lsSet(K_LOGIN, v);
	},

	syncAppearance() {
		if (!this.panel) return;

		const state = this.appState;

		this.panel.querySelectorAll('.mb-seg-btn').forEach((b) => {
			const key = b.getAttribute('data-key');
			const value = b.getAttribute('data-value');
			let on = false;

			if (key === 'theme') on = (state.theme === value);
			else if (key === 'rail') on = (String(state.rail) === value);
			else if (key === 'motion') on = (String(state.motion) === value);
			else if (key === 'login') on = (state.login === value);

			b.classList.toggle('sel', on);
		});
	},

});
