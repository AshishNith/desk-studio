/* Desk Studio website. Plain JavaScript, no libraries, no network requests. */
(function () {
  'use strict';
  var $ = function (s, r) { return (r || document).querySelector(s); };
  var $$ = function (s, r) { return Array.prototype.slice.call((r || document).querySelectorAll(s)); };
  var reduce = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  var clamp = function (v, a, b) { return Math.min(b, Math.max(a, v)); };

  /* ---- live clock, in the same style as the Desk Studio desktop clock ---- */
  function tick() {
    var d = new Date();
    var day = d.toLocaleDateString(undefined, { weekday: 'long' });
    var time = d.toLocaleTimeString(undefined, { hour: 'numeric', minute: '2-digit' });
    var dateShort = d.toLocaleDateString('en-GB').replace(/\//g, '-');
    var set = function (id, v) { var e = document.getElementById(id); if (e) e.textContent = v; };
    set('wall-day', day); set('wall-time', '- ' + time + ' -');
    set('tb-time', time); set('tb-date', dateShort);
  }
  tick(); setInterval(tick, 15000);

  /* ---- nav ---- */
  var nav = $('#nav'), menu = $('#menu');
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

  /* ---- reveal on scroll (also the little accent line that grows on text columns) ---- */
  var rv = $$('.rv, .cols3 > div, .cols4 > div').concat(bl);
  if ('IntersectionObserver' in window && !reduce) {
    var io = new IntersectionObserver(function (es) {
      es.forEach(function (e) { if (e.isIntersecting) { e.target.classList.add('in'); io.unobserve(e.target); } });
    }, { threshold: 0.12, rootMargin: '0px 0px -6% 0px' });
    rv.forEach(function (el) { io.observe(el); });
  } else { rv.forEach(function (el) { el.classList.add('in'); }); }

  /* ---- everything that follows the scroll position, in one frame callback ---- */
  var progress = $('#progress'), hero = $('#top'), stage = $('#stage');
  var story = $('#story'), steps = $$('.step', story || document), shots = $$('.si', story || document);
  var par = $$('[data-speed]'), curStep = -1;
  var raf = 0;

  function frame() {
    raf = 0;
    var y = window.scrollY, vh = window.innerHeight;
    var max = document.documentElement.scrollHeight - vh;
    nav.classList.toggle('scrolled', y > 16);
    if (progress) progress.style.setProperty('--sp', max > 0 ? clamp(y / max, 0, 1).toFixed(4) : 0);
    if (reduce) return;
    if (hero) hero.style.setProperty('--sy', Math.min(y, 700));
    if (stage) {
      var r = stage.getBoundingClientRect();
      stage.style.setProperty('--p', clamp((vh * 0.95 - r.top) / (vh * 0.8), 0, 1).toFixed(3));
    }
    par.forEach(function (el) {
      var b = el.parentElement.getBoundingClientRect();
      if (b.bottom < -200 || b.top > vh + 200) return;
      var off = (b.top + b.height / 2 - vh / 2) * parseFloat(el.dataset.speed);
      el.style.transform = 'translate3d(0,' + off.toFixed(1) + 'px,0)';
    });
    if (story && steps.length && getComputedStyle($('.story-stage', story)).display !== 'none') {
      var best = 0, bd = Infinity;
      steps.forEach(function (s, i) {
        var sb = s.getBoundingClientRect(), d = Math.abs(sb.top + sb.height / 2 - vh / 2);
        if (d < bd) { bd = d; best = i; }
      });
      if (best !== curStep) {
        curStep = best;
        steps.forEach(function (s, i) { s.classList.toggle('on', i === best); });
        shots.forEach(function (s, i) { s.classList.toggle('on', i === best); });
      }
    }
  }
  function queue() { if (!raf) raf = requestAnimationFrame(frame); }
  window.addEventListener('scroll', queue, { passive: true });
  window.addEventListener('resize', queue);
  frame();

  /* ---- wallpaper scenes (real CC0 photographs) ---- */
  var scenes = {
    nightcamp: { src: 'img/scene-nightcamp.webp', alt: 'A tent and campfire under a violet and green aurora sky.' },
    aurora: { src: 'img/photo-aurora.webp', alt: 'Colourful northern lights in the night sky.' },
    lake: { src: 'img/photo-lake.webp', alt: 'Clouds mirrored in a still mountain lake.' },
    sunset: { src: 'img/photo-sunset.webp', alt: 'The sun setting over the ocean behind a rocky headland.' },
    milkyway: { src: 'img/photo-milkyway.webp', alt: 'The Milky Way over a mountain lake at night.' },
    forest: { src: 'img/photo-forest.webp', alt: 'Misty forest at dusk.' }
  };
  var wallImg = $('#wall-img'), wallName = $('#wall-name');
  $$('.chip').forEach(function (btn) {
    btn.addEventListener('click', function () {
      var s = scenes[btn.dataset.scene]; if (!s || btn.getAttribute('aria-pressed') === 'true') return;
      $$('.chip').forEach(function (b) { b.setAttribute('aria-pressed', b === btn ? 'true' : 'false'); });
      var next = new Image();
      next.onload = function () {
        wallImg.classList.add('out');
        setTimeout(function () {
          wallImg.src = s.src; wallImg.alt = s.alt;
          if (wallName) wallName.textContent = btn.textContent;
          wallImg.classList.remove('out');
        }, reduce ? 0 : 260);
      };
      next.src = s.src;
    });
  });

  /* ---- taskbar demo ---- */
  var tbDemo = $('#tb-demo');
  if (tbDemo) {
    var st = { style: 'clear', color: '#1a1a1f', strength: 40 };
    var strength = $('#tb-strength'), strengthV = $('#tb-strength-v');
    var rgb = function (h) { var v = parseInt(h.slice(1), 16); return [(v >> 16) & 255, (v >> 8) & 255, v & 255]; };
    var drawTb = function () {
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
      strength.disabled = st.style === 'clear'; strength.style.opacity = st.style === 'clear' ? 0.4 : 1;
    };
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
