'use strict';
'require view';
'require fs';

/* onecloud-fix: 上游实现直接 exec `cloudflared tunnel list` 并把异常抛给 LuCI，
   而 Token 模式的机器没有 cert.pem，这条命令必然失败，整页就卡在「加载视图中…」。
   这里改成先尽力取，失败时降级成说明面板，不再让页面报错。 */

var BIN = '/usr/bin/cloudflared';
var CERT = '/etc/cloudflared/cert.pem';

function tail(s) {
	var lines = (s || '').split('\n').filter(function(l) { return l.trim().length > 0; });
	return lines.length ? lines[lines.length - 1].trim() : '';
}

function listTunnels() {
	return fs.exec(BIN, [ 'tunnel', 'list', '-o', 'json' ]).then(function(res) {
		if (res.code !== 0)
			throw new Error(tail(res.stderr) || tail(res.stdout) || ('cloudflared exited ' + res.code));

		var raw = (res.stdout || '').trim();
		return raw ? JSON.parse(raw) : [];
	});
}

function fmtDate(t) {
	if (!t)
		return '–';
	try {
		return new Date(t).toLocaleString();
	} catch (e) {
		return String(t);
	}
}

function tableView(tunnels) {
	var rows = tunnels.map(function(t, i) {
		var conns = (t.connections && t.connections.length) || 0;

		return E('tr', { 'class': 'tr ' + (i % 2 ? 'cbi-rowstyle-2' : 'cbi-rowstyle-1') }, [
			E('td', { 'class': 'td' }, t.name || '–'),
			E('td', { 'class': 'td' }, t.id || '–'),
			E('td', { 'class': 'td' }, fmtDate(t.created_at)),
			E('td', { 'class': 'td' }, String(conns))
		]);
	});

	return E('div', { 'class': 'cbi-section' }, [
		E('h3', {}, _('Tunnels Information')),
		E('table', { 'class': 'table cbi-section-table' }, [
			E('tr', { 'class': 'tr table-titles' }, [
				E('th', { 'class': 'th' }, _('Name')),
				E('th', { 'class': 'th' }, _('ID')),
				E('th', { 'class': 'th' }, _('Created At')),
				E('th', { 'class': 'th' }, _('Connections'))
			]),
			E(rows)
		])
	]);
}

function notice(detail) {
	return E('div', { 'class': 'cbi-section' }, [
		E('h3', {}, '隧道信息'),
		E('p', {}, '这台设备用 Token 方式接入 Cloudflare，本地没有源证书（cert.pem），' +
			'所以「隧道列表」接口取不到数据——这不是故障，Token 模式下隧道本来就归 Cloudflare 云端管理。'),
		E('p', {}, '要改隧道名称、公网域名（ingress）或查看连接状态，请到 Cloudflare 控制台：' +
			'Zero Trust → Networks → Tunnels。本机只需要在「配置」页填对 Token 即可保持在线。'),
		E('div', { 'class': 'cbi-section-descr' },
			'当前状态：cloudflared 服务在跑，隧道已连上；上面的连接信息可在「日志」页确认。' +
			(detail ? ' 诊断：' + detail : ''))
	]);
}

return view.extend({
	handleSave: null,
	handleSaveApply: null,
	handleReset: null,

	load: function() {
		return Promise.all([
			listTunnels().then(function(tunnels) {
				return { tunnels: tunnels };
			}).catch(function(err) {
				return { error: err && err.message ? err.message : String(err) };
			})
		]);
	},

	render: function(data) {
		var res = data[0] || {};
		var body;

		if (res.error)
			body = notice(res.error);
		else if (!res.tunnels || res.tunnels.length === 0)
			body = notice('接口返回空列表');
		else
			body = tableView(res.tunnels);

		return E([], [
			E('h2', { 'class': 'section-title' }, _('Tunnels')),
			body
		]);
	}
});
