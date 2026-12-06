/* Desk Studio website. Plain JavaScript, no libraries, no network requests. */
(function () {
  'use strict';
  var $ = function (s, r) { return (r || document).querySelector(s); };
  var $$ = function (s, r) { return Array.prototype.slice.call((r || document).querySelectorAll(s)); };
  var reduce = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  /* ---- live clock, in the same style as the Desk Studio desktop clock ---- */
  function tick() {
    var d = new Date();
    var day = d.toLocaleDateString(undefined, { weekday: 'long' });
    var time = d.toLocaleTimeString(undefined, { hour: 'numeric', minute: '2-digit' });
    var dateShort = d.toLocaleDateString('en-GB').replace(/\//g, '-');
    var set = function (id, v) { var e = document.getElementById(id); if (e) e.textContent = v; };
    set('live-day', day); set('live-time', '- ' + time + ' -');
    set('wall-day', day); set('wall-time', '- ' + time + ' -');
    set('tb-time', time); set('tb-date', dateShort);
  }
  tick(); setInterval(tick, 15000);

  /* ---- nav ---- */
  var nav = $('#nav'), menu = $('#menu');
  function onScroll() { nav.classList.toggle('scrolled', window.scrollY > 16); }
  onScroll(); window.addEventListener('scroll', onScroll, { passive: true });
  if (menu) {
    menu.addEventListener('click', function () {
      var open = nav.classList.toggle('open'); menu.setAttribute('aria-expanded', open ? 'true' : 'false');
    });
    $$('#links a').forEach(function (a) { a.addEventListener('click', function () { nav.classList.remove('open'); menu.setAttribute('aria-expanded', 'false'); }); });
  }

  /* ---- headlines: wrap every word so it can sharpen into place ---- */
  var bl = $$('.bl');
  if (!reduce) {
    var n = 0;
    var split = function (node) {
      Array.prototype.slice.call(node.childNodes).forEach(function (c) {
        if (c.nodeType === 3) {
          var frag = document.createDocumentFragment();
          c.nodeValue.split(/(\s+)/).forEach(function (part) {
            if (!part) return;
            if (/^\s+$/.test(part)) { frag.appendChild(document.createTextNode(' ')); return; }
            var s = document.createElement('span'); s.className = 'w'; s.style.setProperty('--i', n++); s.textContent = part; frag.appendChild(s);
          });
          node.replaceChild(frag, c);
        } else if (c.nodeType === 1) { split(c); }
      });
    };
    bl.forEach(function (h) { n = 0; split(h); });
  }

  /* ---- reveal on scroll ---- */
  var rv = $$('.rv').concat(bl);
  if ('IntersectionObserver' in window && !reduce) {
    var io = new IntersectionObserver(function (es) {
      es.forEach(function (e) { if (e.isIntersecting) { e.target.classList.add('in'); io.unobserve(e.target); } });
    }, { threshold: 0.12, rootMargin: '0px 0px -6% 0px' });
    rv.forEach(function (el) { io.observe(el); });
  } else { rv.forEach(function (el) { el.classList.add('in'); }); }

  /* ---- hero: a gentle tilt that follows the pointer ---- */
  var stage = $('#stage'), device = $('#device');
  if (stage && device && !reduce && window.matchMedia('(hover: hover) and (pointer: fine)').matches) {
    stage.addEventListener('pointermove', function (e) {
      var r = stage.getBoundingClientRect();
      var x = (e.clientX - r.left) / r.width - 0.5, y = (e.clientY - r.top) / r.height - 0.5;
      device.style.transform = 'rotateY(' + (x * 5).toFixed(2) + 'deg) rotateX(' + (-y * 4).toFixed(2) + 'deg)';
    });
    stage.addEventListener('pointerleave', function () { device.style.transform = ''; });
  }

  /* ---- hero tiles drift away as you scroll ---- */
  var hero = $('#top');
  if (hero && !reduce) {
    var raf = 0;
    window.addEventListener('scroll', function () {
      if (raf) return;
      raf = requestAnimationFrame(function () { raf = 0; hero.style.setProperty('--sy', Math.min(window.scrollY, 700)); });
    }, { passive: true });
  }

  /* ---- the five parts, as tilted tiles ---- */
  var fan = $('#fan');
  if (fan) {
    var tiles = $$('.ft', fan), cap = $('#fan-cap'), fname = $('#fan-name'), fdesc = $('#fan-desc');
    var cur = 2, paused = false, timer = 0;
    var show = function (i) {
      cur = i;
      tiles.forEach(function (t, k) { t.setAttribute('aria-pressed', k === i ? 'true' : 'false'); });
      cap.classList.add('swap');
      setTimeout(function () { fname.textContent = tiles[i].dataset.name; fdesc.textContent = tiles[i].dataset.desc; cap.classList.remove('swap'); }, reduce ? 0 : 220);
    };
    tiles.forEach(function (t, k) {
      t.addEventListener('click', function () { if (k !== cur) show(k); });
      t.addEventListener('mouseenter', function () { paused = true; });
      t.addEventListener('mouseleave', function () { paused = false; });
      t.addEventListener('focus', function () { paused = true; });
      t.addEventListener('blur', function () { paused = false; });
    });
    if (!reduce && 'IntersectionObserver' in window) {
      new IntersectionObserver(function (es) {
        es.forEach(function (e) {
          clearInterval(timer);
          if (e.isIntersecting) timer = setInterval(function () { if (!paused && !document.hidden) show((cur + 1) % tiles.length); }, 3200);
        });
      }, { threshold: 0.4 }).observe(fan);
    }
  }

  /* ---- wallpaper scenes ---- */
  var scenes = {
    nightcamp: { src: 'img/scene-nightcamp.webp', name: 'Night Camp', alt: 'Night Camp scene: aurora over a pine forest, a tent and a campfire.' },
    midnight: { src: 'img/scene-flow-midnight.webp', name: 'Flow · Midnight', alt: 'Flow scene in Midnight colours: soft drifting dark blue and violet.' },
    aurora: { src: 'img/scene-flow-aurora.webp', name: 'Flow · Aurora', alt: 'Flow scene in Aurora colours: soft drifting green and blue.' },
    ocean: { src: 'img/scene-flow-ocean.webp', name: 'Flow · Ocean', alt: 'Flow scene in Ocean colours: soft drifting teal and blue.' },
    sunset: { src: 'img/scene-flow-sunset.webp', name: 'Flow · Sunset', alt: 'Flow scene in Sunset colours: soft drifting orange and pink.' },
    mono: { src: 'img/scene-flow-mono.webp', name: 'Flow · Mono', alt: 'Flow scene in Mono: soft drifting greys.' }
  };
  var wallImg = $('#wall-img'), wallName = $('#wall-name');
  $$('.chip').forEach(function (btn) {
    btn.addEventListener('click', function () {
      var s = scenes[btn.dataset.scene]; if (!s || btn.getAttribute('aria-pressed') === 'true') return;
      $$('.chip').forEach(function (b) { b.setAttribute('aria-pressed', b === btn ? 'true' : 'false'); });
      var next = new Image();
      next.onload = function () {
        wallImg.classList.add('out');
        setTimeout(function () { wallImg.src = s.src; wallImg.alt = s.alt; wallName.textContent = s.name; wallImg.classList.remove('out'); }, reduce ? 0 : 260);
      };
      next.src = s.src;
    });
  });

  /* ---- taskbar demo ---- */
  var tbDemo = $('#tb-demo');
  if (tbDemo) {
    var st = { style: 'clear', color: '#1a1a1f', strength: 40 };
    var strength = $('#tb-strength'), strengthV = $('#tb-strength-v');
    var rgb = function (h) { var n = parseInt(h.slice(1), 16); return [(n >> 16) & 255, (n >> 8) & 255, n & 255]; };
    function drawTb() {
      var c = rgb(st.color), a = st.strength / 100, bg = 'transparent', blur = 'none', noise = 0;
      if (st.style === 'tinted') { bg = 'rgba(' + c.join(',') + ',' + (0.08 + a * 0.84).toFixed(3) + ')'; }
      if (st.style === 'frosted') { bg = 'rgba(' + c.join(',') + ',' + (0.04 + a * 0.46).toFixed(3) + ')'; blur = 'blur(22px) saturate(1.35)'; }
      if (st.style === 'acrylic') { bg = 'rgba(' + c.join(',') + ',' + (0.06 + a * 0.72).toFixed(3) + ')'; blur = 'blur(36px) saturate(1.7)'; noise = 0.35; }
      var lum = (0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]) / 255, strong = st.style !== 'clear' && (st.style === 'tinted' ? a > 0.45 : a > 0.6);
      tbDemo.style.setProperty('--tb-bg', bg);
      tbDemo.style.setProperty('--tb-blur', blur);
      tbDemo.style.setProperty('--tb-noise', noise);
      var tray = $('.tray', tbDemo); tray.style.color = (lum > 0.6 && strong) ? '#0a0a0c' : '#fff'; tray.style.textShadow = (lum > 0.6 && strong) ? 'none' : '';
      strengthV.textContent = st.strength + '%'; strength.style.setProperty('--p', st.strength + '%');
      strength.disabled = st.style === 'clear'; strength.style.opacity = st.style === 'clear' ? .4 : 1;
    }
    $$('#tb-style button').forEach(function (b) {
      b.addEventListener('click', function () { st.style = b.dataset.style; $$('#tb-style button').forEach(function (x) { x.setAttribute('aria-pressed', x === b ? 'true' : 'false'); }); drawTb(); });
    });
    $$('#tb-colors .sw').forEach(function (b) {
      b.addEventListener('click', function () {
        st.color = b.dataset.c; $$('#tb-colors .sw').forEach(function (x) { x.setAttribute('aria-pressed', x === b ? 'true' : 'false'); });
        if (st.style === 'clear') { st.style = 'acrylic'; $$('#tb-style button').forEach(function (x) { x.setAttribute('aria-pressed', x.dataset.style === 'acrylic' ? 'true' : 'false'); }); }
        drawTb();
      });
    });
    strength.addEventListener('input', function () { st.strength = +strength.value; drawTb(); });
    drawTb();
  }

  /* ---- "only runs what you pick" toggles ---- */
  $$('#toggles .tg').forEach(function (b) {
    b.addEventListener('click', function () { b.setAttribute('aria-checked', b.getAttribute('aria-checked') === 'true' ? 'false' : 'true'); });
  });

  /* ---- copy button ---- */
  var copy = $('#copy');
  if (copy) {
    copy.addEventListener('click', function () {
      var text = ['git clone https://github.com/AshishNith/desk-studio.git', 'cd desk-studio', 'powershell -ExecutionPolicy Bypass -File build.ps1'].join('\n');
      var done = function () { copy.textContent = 'Copied'; setTimeout(function () { copy.textContent = 'Copy'; }, 1800); };
      if (navigator.clipboard && navigator.clipboard.writeText) { navigator.clipboard.writeText(text).then(done, done); } else { done(); }
    });
  }
})();
