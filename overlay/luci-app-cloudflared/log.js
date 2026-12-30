'use strict';
'require view';
'require fs';
'require poll';

/* onecloud-fix: 上游实现把日志写进 textarea.innerHTML，textarea 只认 .value，
   所以页面永远空白。这里改成读文件后直接赋 value，并且读不到时给出明确提示。 */

var LOGFILE = '/var/log/cloudflared.log';

function parseLines(raw) {
	var out = [];

	(raw || '').split('\n').forEach(function(line) {
		line = line.trim();
		if (!line)
			return;

		var obj = null;
		try { obj = JSON.parse(line); } catch (e) { obj = null; }

		if (obj && obj.level) {
			out.push({
				level: String(obj.level).toLowerCase(),
				text: '[' + (obj.time || '') + '] [' + obj.level + '] ' + (obj.message || '') +
					(obj.tunnelID ? ' ID: ' + obj.tunnelID : '') +
					(obj.error ? ' Error: ' + obj.error : '') +
					(obj.ip ? ' IP: ' + obj.ip : '')
			});
		}
		else {
			out.push({ level: 'raw', text: line });
		}
	});

	return out;
}

function fill(box) {
	return fs.read(LOGFILE).then(function(raw) {
		raw = raw || '';

		if (!raw.trim()) {
			box.value = '（' + LOGFILE + ' 暂时是空的：cloudflared 还没写入日志，或刚重启过）';
			return;
		}

		var lvlEl = document.getElementById('filter-level');
		var dirEl = document.getElementById('log-direction');
		var lvl = (lvlEl && lvlEl.value) || 'all';
		var dir = (dirEl && dirEl.value) || 'down';

		var rows = parseLines(raw).filter(function(r) {
			return (lvl === 'all') || (r.level.indexOf(lvl) >= 0);
		});

		if (dir === 'up')
			rows.reverse();

		box.value = rows.length ? rows.map(function(r) { return r.text; }).join('\n') : '（没有符合过滤条件的日志）';
	}).catch(function(err) {
		box.value = '读取 ' + LOGFILE + ' 失败：' + (err && err.message ? err.message : String(err));
	});
}

return view.extend({
	handleSave: null,
	handleSaveApply: null,
	handleReset: null,

	load: function() {
		return Promise.resolve(null);
	},

	render: function() {
		var box = E('textarea', {
			'id': 'syslog',
			'class': 'cbi-input-textarea',
			'style': 'height: 500px; overflow-y: scroll; font-family: monospace;',
			'readonly': 'readonly',
			'wrap': 'off',
			'rows': 1
		}, '正在读取…');

		function refresh() {
			return fill(box);
		}

		var filterEl = E('select', { 'id': 'filter-level', 'class': 'cbi-input-select', 'style': 'margin-right: 8px;' }, [
			E('option', { 'value': 'all', 'selected': 'selected' }, _('All')),
			E('option', { 'value': 'info' }, _('Info')),
			E('option', { 'value': 'warn' }, _('Warn')),
			E('option', { 'value': 'error' }, _('Error'))
		]);

		var dirEl = E('select', { 'id': 'log-direction', 'class': 'cbi-input-select', 'style': 'margin-right: 8px;' }, [
			E('option', { 'value': 'down', 'selected': 'selected' }, '最新在下'),
			E('option', { 'value': 'up' }, '最新在上')
		]);

		filterEl.addEventListener('change', refresh);
		dirEl.addEventListener('change', refresh);

		setTimeout(refresh, 0);

		poll.add(function() {
			return fill(box);
		}, 5);

		return E([], [
			E('h2', { 'class': 'section-title' }, _('Log')),
			E('div', { 'id': 'logs' }, [
				E('label', { 'for': 'filter-level', 'style': 'margin-right: 8px;' }, _('Filter Level:')),
				filterEl,
				E('label', { 'for': 'log-direction', 'style': 'margin-right: 8px;' }, '排序：'),
				dirEl,
				E('button', {
					'class': 'cbi-button cbi-button-action',
					'style': 'margin-right: 8px;',
					'click': function() {
						return refresh();
					}
				}, '刷新'),
				E('button', {
					'class': 'cbi-button cbi-button-save',
					'style': 'margin-bottom: 8px;',
					'click': function() {
						var blob = new Blob([ box.value ], { 'type': 'text/plain' });
						var link = document.createElement('a');
						link.href = window.URL.createObjectURL(blob);
						link.download = 'cloudflared.log';
						link.click();
						return false;
					}
				}, '下载日志'),
				box
			])
		]);
	}
});
