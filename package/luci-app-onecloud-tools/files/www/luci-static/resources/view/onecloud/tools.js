'use strict';
'require view';
'require fs';
'require ui';

var TOOL = '/usr/sbin/onecloud-tools';

function run(args) {
	return fs.exec(TOOL, args).then(function(r) {
		if (r.code !== 0) {
			var msg = ((r.stderr || '') + (r.stdout || '')).trim();
			throw new Error(msg || ('exit code ' + r.code));
		}
		return (r.stdout || '').trim();
	});
}

function parseKV(raw) {
	var out = {};

	(raw || '').split('\n').forEach(function(line) {
		var i = line.indexOf('=');
		if (i > 0)
			out[line.slice(0, i).trim()] = line.slice(i + 1).trim();
	});

	return out;
}

return view.extend({
	load: function() {
		return run([ 'status' ]);
	},

	render: function(raw) {
		var st = parseKV(raw);

		var memTotal = E('strong', {}, '–');
		var memUsed = E('strong', {}, '–');
		var memAvail = E('strong', {}, '–');
		var curFreq = E('span', {}, '–');
		var govSel = E('select', { 'class': 'cbi-input-select' });
		var maxSel = E('select', { 'class': 'cbi-input-select' });

		function fill(s) {
			memTotal.textContent = (s.mem_total_mb || '–') + ' MB';
			memUsed.textContent = (s.mem_used_mb || '–') + ' MB';
			memAvail.textContent = (s.mem_avail_mb || '–') + ' MB';
			curFreq.textContent = (s.cur_mhz || '–') + ' MHz（硬件范围 '
				+ (s.hw_min_mhz || '?') + ' – ' + (s.hw_max_mhz || '?') + ' MHz）';

			govSel.innerHTML = '';
			(s.governors || '').split(/\s+/).filter(function(g) {
				return g.length;
			}).forEach(function(g) {
				govSel.appendChild(E('option', { 'value': g }, g));
			});
			if (s.governor)
				govSel.value = s.governor;

			var freqs = (s.freqs || '').split(/\s+/).filter(function(f) {
				return f.length;
			}).map(function(f) {
				return parseInt(f, 10);
			}).filter(function(f) {
				return f > 0;
			});

			freqs.sort(function(a, b) { return b - a; });

			maxSel.innerHTML = '';
			freqs.forEach(function(f) {
				maxSel.appendChild(E('option', { 'value': String(f * 1000) }, f + ' MHz'));
			});
			if (s.max_mhz && freqs.indexOf(parseInt(s.max_mhz, 10)) >= 0)
				maxSel.value = String(parseInt(s.max_mhz, 10) * 1000);
		}

		function refresh() {
			return run([ 'status' ]).then(function(t) {
				fill(parseKV(t));
			}).catch(function() {});
		}

		function notify(msg, ok) {
			ui.addNotification(null, E('p', {}, msg), ok ? 'info' : 'danger');
		}

		function mkBtn(cls, text, handler) {
			var b = E('button', {
				'class': 'cbi-button ' + cls,
				'click': function() {
					b.disabled = true;
					return handler().catch(function(e) {
						notify(e.message, false);
					}).finally(function() {
						b.disabled = false;
						return refresh();
					});
				}
			}, text);

			return b;
		}

		var freeBtn = mkBtn('cbi-button-action', '释放内存', function() {
			return run([ 'ramfree' ]).then(function(out) {
				notify(out || '已释放', true);
			});
		});

		var applyBtn = mkBtn('cbi-button-apply', '应用', function() {
			return run([ 'setgov', govSel.value ])
				.then(function() {
					return run([ 'setfreqmax', maxSel.value ]);
				})
				.then(function() {
					notify('已应用：调速器 ' + govSel.value + '，上限 ' + (maxSel.value / 1000) + ' MHz', true);
				});
		});

		function row(label, valueNode) {
			return E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td', 'width': '33%' }, label),
				E('td', { 'class': 'td' }, valueNode)
			]);
		}

		return E('div', { 'class': 'cbi-map' }, [
			E('h2', {}, 'OneCloud 工具'),
			E('div', { 'class': 'cbi-map-descr' },
				'内存释放与 CPU 频率调节。频率由内核 cpufreq + meson8b OPP 表驱动，'
				+ '设置保存在 /etc/config/onecloud-tools，开机自动恢复。'),

			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, '内存'),
				E('table', { 'class': 'table' }, [
					row('物理内存', memTotal),
					row('已使用', memUsed),
					row('可用', memAvail)
				]),
				E('div', { 'class': 'cbi-page-actions' }, freeBtn),
				E('div', { 'class': 'cbi-section-descr' },
					'释放的是 page cache / dentry / inode，正在被进程使用的内存不会被回收，'
					+ '所以可用数字可能只涨一部分。')
			]),

			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, 'CPU 频率'),
				E('p', {}, [ '当前：', curFreq ]),
				E('div', { 'class': 'cbi-value' }, [
					E('label', { 'class': 'cbi-value-title' }, '调速器'),
					E('div', { 'class': 'cbi-value-field' }, govSel)
				]),
				E('div', { 'class': 'cbi-value' }, [
					E('label', { 'class': 'cbi-value-title' }, '频率上限'),
					E('div', { 'class': 'cbi-value-field' }, maxSel)
				]),
				E('div', { 'class': 'cbi-page-actions' }, applyBtn),
				E('div', { 'class': 'cbi-section-descr' },
					'schedutil 按负载自动升降频；ondemand 是老式采样调速器；'
					+ 'performance 会锁死最高频，此时改上限会失败，先换调速器。')
			])
		]);
	},

	handleSave: null,
	handleSaveApply: null,
	handleReset: null
});
