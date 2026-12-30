'use strict';
import * as fs from 'fs';
import { cursor } from 'uci';

const ALLOWED_ICONS = {
	phone: true,
	laptop: true,
	desktop: true,
	tablet: true,
	tv: true,
	nas: true,
	speaker: true,
	game: true,
	camera: true,
	printer: true,
	ac: true,
	docker: true,
	iot: true,
	router: true,
	devices: true
};

const ALLOWED_ACCESS = {
	wired: true,
	wifi: true,
	'2.4g': true,
	'5g': true
};

let action = ARGV[0] ?? 'export';
let cfg = cursor();

function utf8_truncate(s, max_chars) {
	if (type(s) != 'string' || !length(s))
		return '';
	let len = length(s);
	let i = 0, chars = 0;
	while (i < len && chars < max_chars) {
		let b = ord(s, i);
		let step = (b & 0x80) == 0 ? 1 : ((b & 0xE0) == 0xC0 ? 2 : ((b & 0xF0) == 0xE0 ? 3 : ((b & 0xF8) == 0xF0 ? 4 : 1)));
		if (i + step > len)
			break;
		i += step;
		chars++;
	}
	return substr(s, 0, i);
}

function read_stdin_all(max_bytes) {
	if (!fs.stdin || fs.stdin.isatty())
		return '';
	let out = '';
	while (length(out) < max_bytes) {
		let chunk = fs.stdin.read(min(16384, max_bytes - length(out)));
		if (chunk == null) {
			if (fs.error() == 'Interrupted system call')
				continue;
			break;
		}
		if (!length(chunk))
			break;
		out += chunk;
	}
	return out;
}

function read_settings() {
	let nav_layout = lc(trim('' + (cfg.get('mobai', 'main', 'nav_layout') ?? 'side')));
	let temp_layout = lc(trim('' + (cfg.get('mobai', 'main', 'temp_layout') ?? 'grid')));
	let wallpaper_mode = lc(trim('' + (cfg.get('mobai', 'main', 'wallpaper_mode') ?? 'bing')));
	let wan = trim('' + (cfg.get('mobai', 'main', 'wan') ?? 'auto'));
	let brand_title = trim('' + (cfg.get('mobai', 'main', 'brand_title') ?? ''));
	let update_check = false;
	return {
		wan: length(wan) ? wan : 'auto',
		nav_layout: nav_layout == 'top' ? 'top' : 'side',
		temp_layout: temp_layout == 'stack' ? 'stack' : 'grid',
		brand_title,
		wallpaper_mode: (wallpaper_mode == 'local' || wallpaper_mode == 'gradient') ? wallpaper_mode : 'bing',
		update_check
	};
}

// Device names live in /etc/devnotes.db (same remarks as the device-management page).
function load_devnote_map() {
	let map = {};
	try {
		let raw = fs.readfile('/etc/devnotes.db') ?? '';
		for (let line in split(raw, '\n')) {
			line = trim(line);
			if (!length(line))
				continue;
			let tab = index(line, '\t');
			if (tab <= 0)
				continue;
			let mac = uc(trim(substr(line, 0, tab)));
			let note = trim(substr(line, tab + 1));
			if (length(mac) && length(note))
				map[mac] = note;
		}
	} catch (e) {}
	return map;
}

function save_devnote_map(map) {
	let lines = [];
	let macs = keys(map);
	sort(macs);
	for (let mac in macs) {
		if (length(mac) && length(map[mac]))
			push(lines, mac + '\t' + map[mac]);
	}
	let out = length(lines) ? join('\n', lines) + '\n' : '';
	let tmp = '/etc/devnotes.db.tmp';
	if (!fs.writefile(tmp, out)) {
		try { fs.unlink(tmp); } catch (e) {}
		return '写入 /etc/devnotes.db 失败';
	}
	fs.rename(tmp, '/etc/devnotes.db');
	return null;
}

if (action == 'export') {
	let devnotes = load_devnote_map();
	let seen_macs = {};
	let devices = [];
	cfg.foreach('mobai', 'device', (s) => {
		if (type(s.mac) != 'string')
			return;
		let mac = lc(trim(s.mac));
		if (!match(mac, /^([0-9a-f]{2}:){5}[0-9a-f]{2}$/))
			return;
		seen_macs[mac] = true;
		let item = { mac };
		let note = devnotes[uc(mac)];
		if (length(note))
			item.name = note;
		else if (type(s.name) == 'string' && length(trim(s.name)))
			item.name = trim(s.name);
		if (type(s.icon) == 'string' && ALLOWED_ICONS[lc(trim(s.icon))])
			item.icon = lc(trim(s.icon));
		if (type(s.access) == 'string' && ALLOWED_ACCESS[lc(trim(s.access))])
			item.access = lc(trim(s.access));
		if (item.name || item.icon || item.access)
			push(devices, item);
	});
	for (let umac in keys(devnotes)) {
		let mac = lc(umac);
		if (seen_macs[mac] || !match(mac, /^([0-9a-f]{2}:){5}[0-9a-f]{2}$/))
			continue;
		push(devices, { mac, name: devnotes[umac] });
	}
	sort(devices, (a, b) => a.mac < b.mac ? -1 : (a.mac > b.mac ? 1 : 0));

	print({
		ok: true,
		schema: 'mobai-backup-v1',
		exported_at: time(),
		settings: read_settings(),
		devices
	}, '\n');
	exit(0);
}

if (action == 'import') {
	let req = null;
	try {
		let raw = read_stdin_all(262144);
		if (raw && length(trim(raw)))
			req = json(raw);
	} catch (e) {}

	if (type(req) != 'object') {
		print({ ok: false, error: '无效的导入请求' }, '\n');
		exit(0);
	}

	let data = null;
	if (type(req.payload) == 'string') {
		try { data = json(req.payload); } catch (e) {}
	} else if (type(req.payload) == 'object') {
		data = req.payload;
	} else if (type(req.devices) == 'array' || type(req.settings) == 'object') {
		data = req;
	}

	if (type(data) != 'object' || (type(data.devices) != 'array' && type(data.settings) != 'object')) {
		print({ ok: false, error: '备份 JSON 格式不正确，缺少 devices 或 settings 字段' }, '\n');
		exit(0);
	}

	let imported_devices = 0;
	let updated_settings = false;
	let need_collector_restart = false;
	let wan_changed = false;

	if (type(data.settings) == 'object') {
		let st = data.settings;
		let prev_wan = trim('' + (cfg.get('mobai', 'main', 'wan') ?? 'auto'));
		let prev_wp = lc(trim('' + (cfg.get('mobai', 'main', 'wallpaper_mode') ?? 'bing')));
		if (!cfg.get('mobai', 'main'))
			cfg.set('mobai', 'main', 'main');

		if (type(st.wan) == 'string') {
			let raw_wan = trim(replace(st.wan, /[[:cntrl:]]/g, ''));
			let wan_val = null;
			if (!length(raw_wan) || lc(raw_wan) == 'auto') {
				wan_val = 'auto';
			} else {
				let parts = split(raw_wan, /[ \t\r\n,]+/);
				let clean = [];
				let seen = {};
				let ok_wan = true;
				for (let p in parts) {
					if (!length(p))
						continue;
					if (!match(p, /^[A-Za-z0-9_-]{1,32}$/)) {
						ok_wan = false;
						break;
					}
					if (!seen[p]) {
						seen[p] = true;
						push(clean, p);
					}
				}
				if (ok_wan && length(clean) > 0 && length(clean) <= 8)
					wan_val = join(',', clean);
			}
			if (wan_val != null) {
				cfg.set('mobai', 'main', 'wan', wan_val);
				if (wan_val != prev_wan) {
					need_collector_restart = true;
					wan_changed = true;
				}
				updated_settings = true;
			}
		}
		if (st.nav_layout == 'top' || st.nav_layout == 'side') {
			cfg.set('mobai', 'main', 'nav_layout', st.nav_layout);
			updated_settings = true;
		}
		if (st.temp_layout == 'stack' || st.temp_layout == 'grid') {
			cfg.set('mobai', 'main', 'temp_layout', st.temp_layout);
			updated_settings = true;
		}
		if (type(st.brand_title) == 'string') {
			let bt = trim(replace(st.brand_title, /[[:cntrl:]<>]/g, ''));
			bt = utf8_truncate(bt, 48);
			if (length(bt)) cfg.set('mobai', 'main', 'brand_title', bt);
			else cfg.delete('mobai', 'main', 'brand_title');
			updated_settings = true;
		}
		if (st.wallpaper_mode == 'bing' || st.wallpaper_mode == 'local' || st.wallpaper_mode == 'gradient') {
			cfg.set('mobai', 'main', 'wallpaper_mode', st.wallpaper_mode);
			if (st.wallpaper_mode != prev_wp) need_collector_restart = true;
			updated_settings = true;
		}
		if (type(st.update_check) == 'bool') {
			cfg.set('mobai', 'main', 'update_check', '0');
			updated_settings = true;
		}
	}

	if (type(data.devices) == 'array') {
		let count = 0;
		let devnotes = load_devnote_map();
		let notes_changed = false;
		for (let item in data.devices) {
			if (count >= 256)
				break;
			if (type(item) != 'object' || type(item.mac) != 'string')
				continue;
			let mac = lc(trim(item.mac));
			if (!match(mac, /^([0-9a-f]{2}:){5}[0-9a-f]{2}$/))
				continue;
			let name = type(item.name) == 'string' ? trim(replace(item.name, /[[:cntrl:]]/g, '')) : '';
			name = utf8_truncate(name, 48);
			let icon = type(item.icon) == 'string' ? lc(trim(item.icon)) : '';
			if (!ALLOWED_ICONS[icon])
				icon = '';
			let access = type(item.access) == 'string' ? lc(trim(item.access)) : '';
			if (!ALLOWED_ACCESS[access])
				access = '';
			if (!length(name) && !length(icon) && !length(access))
				continue;

			if (length(name)) {
				if (devnotes[uc(mac)] != name) {
					devnotes[uc(mac)] = name;
					notes_changed = true;
				}
			}

			let sid = 'd_' + replace(mac, /:/g, '');
			if (length(icon) || length(access)) {
				cfg.set('mobai', sid, 'device');
				cfg.set('mobai', sid, 'mac', mac);
				if (length(icon)) cfg.set('mobai', sid, 'icon', icon);
				else cfg.delete('mobai', sid, 'icon');
				if (length(access)) cfg.set('mobai', sid, 'access', access);
				else cfg.delete('mobai', sid, 'access');
				cfg.delete('mobai', sid, 'name');
			} else {
				cfg.delete('mobai', sid);
			}

			imported_devices++;
			count++;
		}
		if (notes_changed) {
			let note_err = save_devnote_map(devnotes);
			if (note_err) {
				print({ ok: false, error: '写入设备名称失败' }, '\n');
				exit(0);
			}
		}
	}

	if (!cfg.commit('mobai')) {
		print({ ok: false, error: '写入配置失败' }, '\n');
		exit(0);
	}

	if (wan_changed) {
		try { fs.unlink('/tmp/mobai-nat.json'); } catch (e) {}
	}
	if (need_collector_restart)
		system('/bin/sh -c \'(/etc/init.d/mobai-collector restart >/dev/null 2>&1) </dev/null >/dev/null 2>&1 &\'');

	print({
		ok: true,
		imported_devices,
		updated_settings,
		settings: updated_settings ? read_settings() : null
	}, '\n');
	exit(0);
}

print({ ok: false, error: '未知操作' }, '\n');
