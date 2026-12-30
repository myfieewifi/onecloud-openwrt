/*
 * luci-theme-mobai - 登录页背景：沿网格线跑的数据包
 * Licensed to the public under the Apache License 2.0.
 *
 * 只是一层 canvas：网格 + 少量沿横竖线移动的点。
 * 尊重两件事：偏好里的「动效关闭」（html[data-motion="off"]）与系统的
 * prefers-reduced-motion（画一帧静止图）。偏好由 header.ut / menu-mobai.js 写入。
 */
(function () {
	'use strict';

	var root = document.documentElement;
	var motion = root.getAttribute('data-motion') !== 'off';
	var loginbg = 'packets';

	try { loginbg = localStorage.getItem('mobai.login') || 'packets'; } catch (e) {}

	if (!motion || loginbg === 'none')
		return;

	var canvas = document.createElement('canvas');
	var ctx = canvas.getContext && canvas.getContext('2d');

	if (!ctx)
		return;

	canvas.className = 'mb-login-sky';
	canvas.setAttribute('aria-hidden', 'true');
	document.body.insertBefore(canvas, document.body.firstChild);

	var still = !!(window.matchMedia && matchMedia('(prefers-reduced-motion: reduce)').matches);
	var GAP = 46, dots = [], w = 0, h = 0, dpr = 1, raf = 0, last = 0, speed = 1, running = true;

	function dark() {
		return root.getAttribute('data-darkmode') === 'true';
	}

	function resize() {
		dpr = Math.min(window.devicePixelRatio || 1, 2);
		w = canvas.clientWidth || window.innerWidth;
		h = canvas.clientHeight || window.innerHeight;

		canvas.width = Math.round(w * dpr);
		canvas.height = Math.round(h * dpr);
		ctx.setTransform(dpr, 0, 0, dpr, 0, 0);

		seed();
	}

	function seed() {
		var cols = Math.ceil(w / GAP) + 1;
		var rows = Math.ceil(h / GAP) + 1;
		var count = Math.max(14, Math.min(46, Math.round((w * h) / 34000)));

		dots = [];

		for (var i = 0; i < count; i++) {
			var horiz = Math.random() < 0.5;

			dots.push({
				horiz: horiz,
				line: horiz ? Math.floor(Math.random() * rows) : Math.floor(Math.random() * cols),
				pos: Math.random() * (horiz ? w : h),
				len: 10 + Math.random() * 22,
				vel: (26 + Math.random() * 58) * (Math.random() < 0.5 ? 1 : -1)
			});
		}
	}

	function paint() {
		var ink = dark() ? '255, 255, 255' : '17, 17, 20';
		var cols = Math.ceil(w / GAP) + 1;
		var rows = Math.ceil(h / GAP) + 1;

		ctx.clearRect(0, 0, w, h);

		ctx.lineWidth = 1;
		ctx.strokeStyle = 'rgba(' + ink + ', ' + (dark() ? 0.1 : 0.05) + ')';
		ctx.beginPath();

		for (var c = 0; c < cols; c++) {
			var x = c * GAP + 0.5;
			ctx.moveTo(x, 0);
			ctx.lineTo(x, h);
		}

		for (var r = 0; r < rows; r++) {
			var y = r * GAP + 0.5;
			ctx.moveTo(0, y);
			ctx.lineTo(w, y);
		}

		ctx.stroke();

		for (var i = 0; i < dots.length; i++) {
			var d = dots[i];
			var linePos = d.line * GAP + 0.5;
			var tail = Math.max(0, d.pos - d.vel * 0.2);
			var grad = null;

			if (d.horiz) {
				grad = ctx.createLinearGradient(tail, 0, d.pos, 0);
				grad.addColorStop(0, 'rgba(' + ink + ', 0)');
				grad.addColorStop(1, 'rgba(' + ink + ', 0.5)');
				ctx.strokeStyle = grad;
				ctx.beginPath();
				ctx.moveTo(tail, linePos);
				ctx.lineTo(d.pos, linePos);
			}
			else {
				grad = ctx.createLinearGradient(0, tail, 0, d.pos);
				grad.addColorStop(0, 'rgba(' + ink + ', 0)');
				grad.addColorStop(1, 'rgba(' + ink + ', 0.5)');
				ctx.strokeStyle = grad;
				ctx.beginPath();
				ctx.moveTo(linePos, tail);
				ctx.lineTo(linePos, d.pos);
			}

			ctx.lineWidth = 2;
			ctx.lineCap = 'round';
			ctx.stroke();

			ctx.fillStyle = 'rgba(' + ink + ', 0.62)';
			ctx.beginPath();
			ctx.arc(d.horiz ? d.pos : linePos, d.horiz ? linePos : d.pos, 1.7, 0, Math.PI * 2);
			ctx.fill();
		}
	}

	function step(ts) {
		if (!running)
			return;

		if (still) {
			paint();
			return;
		}

		if (ts - last < 32) {
			raf = requestAnimationFrame(step);
			return;
		}

		var dt = Math.min(64, ts - last) / 1000;

		last = ts;

		for (var i = 0; i < dots.length; i++) {
			var d = dots[i];
			var max = d.horiz ? w : h;

			d.pos += d.vel * dt * speed;

			if (d.pos < -40) d.pos = max + 40;
			if (d.pos > max + 40) d.pos = -40;
		}

		paint();
		raf = requestAnimationFrame(step);
	}

	function stop() {
		running = false;
		if (raf) cancelAnimationFrame(raf);
		raf = 0;
	}

	function start() {
		if (running) return;
		running = true;
		last = 0;
		raf = requestAnimationFrame(step);
	}

	window.addEventListener('resize', function () {
		resize();
		paint();
	});

	document.addEventListener('visibilitychange', function () {
		if (document.hidden) stop();
		else start();
	});

	/* 提交时加速，像流量在跑 */
	var form = document.querySelector('form');

	if (form)
		form.addEventListener('submit', function () { speed = 3.2; });

	resize();
	paint();

	if (!still)
		raf = requestAnimationFrame(step);
})();
