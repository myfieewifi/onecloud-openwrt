'use strict';
import * as fs from 'fs';
import { cursor } from 'uci';

const ALLOWED_ICONS = {
	'': true,
	auto: true,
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
	'': true,
	auto: true,
	wired: true,
	wifi: true,
	'2.4g': true,
	'5g': true
};

let req = null;
try {
	if (fs.stdin && !fs.stdin.isatty()) {
		let raw = fs.stdin.read(4096);
		if (raw && length(trim(raw)))
			req = json(raw);
	}
} catch (e) {}

if (type(req) != 'object' || type(req.mac) != 'string') {
	print({ ok: false, error: '缺少有效的 MAC 地址' }, '\n');
	exit(0);
}

let mac = lc(trim(req.mac));
if (!match(mac, /^([0-9a-f]{2}:){5}[0-9a-f]{2}$/)) {
	print({ ok: false, error: 'MAC 地址格式不正确' }, '\n');
	exit(0);
}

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

let name = type(req.name) == 'string' ? trim(replace(req.name, /[[:cntrl:]]/g, '')) : '';
name = utf8_truncate(name, 48);

let icon = type(req.icon) == 'string' ? lc(trim(req.icon)) : 'auto';
if (!ALLOWED_ICONS[icon])
	icon = 'auto';

let access = type(req.access) == 'string' ? lc(trim(req.access)) : 'auto';
if (!ALLOWED_ACCESS[access])
	access = 'auto';

let section_id = 'd_' + replace(mac, /:/g, '');
let cfg = cursor();

// Dashboard device names are the same remarks edited on the device-management page
// (/etc/devnotes.db), so the dashboard cards, connection monitor, status overview and
// devmgr page all show one consistent name.
function save_devnote(note_mac, note_text) {
	let lines = [];
	let replaced = false;
	try {
		let raw = fs.readfile('/etc/devnotes.db') ?? '';
		for (let line in split(raw, '\n')) {
			line = trim(line);
			if (!length(line))
				continue;
			let tab = index(line, '\t');
			if (tab <= 0) {
				push(lines, line);
				continue;
			}
			let m = uc(trim(substr(line, 0, tab)));
			if (m == note_mac) {
				if (length(note_text)) {
					push(lines, note_mac + '\t' + note_text);
					replaced = true;
				}
				continue;
			}
			push(lines, line);
		}
	} catch (e) {}
	if (length(note_text) && !replaced)
		push(lines, note_mac + '\t' + note_text);

	let out = length(lines) ? join('\n', lines) + '\n' : '';
	let tmp = '/etc/devnotes.db.tmp';
	if (!fs.writefile(tmp, out)) {
		try { fs.unlink(tmp); } catch (e) {}
		return '写入 /etc/devnotes.db 失败';
	}
	fs.rename(tmp, '/etc/devnotes.db');
	return null;
}

let note_err = null;
	try {
		note_err = save_devnote(uc(mac), name);
	} catch (e) {
		note_err = e;
	}
	if (note_err) {
		print({ ok: false, error: '保存设备备注失败' }, '\n');
		exit(0);
	}

let has_icon = (length(icon) && icon != 'auto');
let has_access = (length(access) && access != 'auto');

// /etc/config/mobai keeps only Mobai-specific icon/access overrides; the name lives
// in /etc/devnotes.db (legacy name options are removed on save).
if (!has_icon && !has_access) {
	cfg.delete('mobai', section_id);
} else {
	cfg.set('mobai', section_id, 'device');
	cfg.set('mobai', section_id, 'mac', mac);
	if (has_icon)
		cfg.set('mobai', section_id, 'icon', icon);
	else
		cfg.delete('mobai', section_id, 'icon');
	if (has_access)
		cfg.set('mobai', section_id, 'access', access);
	else
		cfg.delete('mobai', section_id, 'access');
	cfg.delete('mobai', section_id, 'name');
}

if (!cfg.commit('mobai')) {
	print({ ok: false, error: '保存配置失败' }, '\n');
	exit(0);
}

print({
	ok: true,
	mac,
	name: length(name) ? name : null,
	icon: has_icon ? icon : null,
	access: has_access ? access : null
}, '\n');
