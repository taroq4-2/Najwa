/* Najwa website. No dependencies, no network, nothing stored. The page is complete without this file. */
(() => {
'use strict';
const doc = document, root = doc.documentElement, win = window, passive = { passive: true };
root.classList.add('js');

const calm = win.matchMedia('(prefers-reduced-motion: reduce)');
const all = (sel, from = doc) => [...from.querySelectorAll(sel)];
const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
const rtl = el => getComputedStyle(el).direction === 'rtl';
const box = el => el.getBoundingClientRect();
const noop = () => {};
let ids = 0;
const idOf = el => el.id || (el.id = 'nj-' + ++ids);

// One frame for everything that follows the scroll
const jobs = [];
let queued = false;
const queue = () => {
  if (queued) return;
  queued = true;
  requestAnimationFrame(() => { queued = false; jobs.forEach(job => job()); });
};
win.addEventListener('scroll', queue, passive);
win.addEventListener('resize', queue, passive);

/* ---- Reveal ---- */
function reveal() {
  if (calm.matches || !win.IntersectionObserver) return;
  // What is already on screen stays as it is, so nothing blinks.
  const waiting = new Set(all('[data-reveal]').filter(el => box(el).top >= win.innerHeight));
  const show = (el, order = 0) => {
    if (!waiting.delete(el)) return;
    watch.unobserve(el);
    el.style.setProperty('--nj-delay', Math.min(order, 5) * 0.07 + 's');
    el.classList.replace('nj-wait', 'nj-in');
    el.addEventListener('animationend', function done(e) {
      if (e.target !== el) return;
      el.removeEventListener('animationend', done);
      el.classList.remove('nj-in');
      el.style.removeProperty('--nj-delay');
    });
  };
  const showAll = () => waiting.forEach(el => show(el));
  const watch = new IntersectionObserver(seen => {
    seen.filter(e => e.isIntersecting).forEach((e, i) => show(e.target, i));
  }, { rootMargin: '0px 0px -6% 0px' });
  waiting.forEach(el => { el.classList.add('nj-wait'); watch.observe(el); });

  // Focus never lands on something unseen, and the last lines of the page always appear.
  doc.addEventListener('focusin', e => { const el = e.target.closest('.nj-wait'); if (el) show(el); });
  jobs.push(() => { if (win.scrollY + win.innerHeight >= root.scrollHeight - 2) showAll(); });
  win.addEventListener('beforeprint', showAll);
  calm.addEventListener('change', showAll);
}

/* ---- A day with Najwa ---- */
function day(el) {
  const steps = all('[data-step]', el), screens = all('[data-screen]', el);
  if (!steps.length || !screens.length) return;
  const stack = screens[0].parentNode;
  let now = -1, held = null;
  stack.scrollLeft = 0;
  stack.classList.add('nj-stack');
  el.classList.add('nj-live');

  const pick = i => {
    if (i === now) return;
    now = i;
    steps.forEach((s, n) => {
      s.classList.toggle('is-on', n === i);
      if (n === i) s.setAttribute('aria-current', 'step'); else s.removeAttribute('aria-current');
    });
    screens.forEach(s => s.classList.toggle('is-on', s.dataset.screen === steps[i].dataset.step));
    el.style.setProperty('--day', i / Math.max(1, steps.length - 1));
  };
  const follow = () => {
    const high = win.innerHeight, area = box(el);
    if (now >= 0 && (area.bottom < 0 || area.top > high)) return;
    // After a tap the chosen screen stays until the reader really scrolls on.
    if (held !== null && Math.abs(win.scrollY - held) < 90) return;
    held = null;
    const phone = box(stack), rects = steps.map(box);
    const stacked = phone.left < rects[0].right && phone.right > rects[0].left;
    const line = stacked ? (clamp(phone.bottom, 0, high) + high) / 2 : high / 2;
    const away = rects.map(r => Math.max(r.top - line, line - r.bottom, 0));
    pick(away.indexOf(Math.min(...away)));
  };
  steps.forEach((s, i) => s.addEventListener('click', () => { held = win.scrollY; pick(i); }));
  jobs.push(follow);
  follow();
}

/* ---- Hero phones ---- */
function hero() {
  const fine = win.matchMedia('(hover: hover) and (pointer: fine)'), scenes = new Map();
  all('[data-tilt]').forEach(el => {
    const area = el.closest('[data-tilt-scene]') || el.closest('section, header') || el.parentNode;
    const number = (name, other) => { const n = parseFloat(el.dataset[name]); return isNaN(n) ? other : n; };
    if (!scenes.has(area)) scenes.set(area, []);
    scenes.get(area).push({ el, deg: number('tilt', 5), depth: number('depth', 0.06) });
    if (getComputedStyle(el.parentNode).perspective === 'none') el.parentNode.style.perspective = '1200px';
  });
  scenes.forEach((phones, area) => {
    let x = 0, y = 0, toX = 0, toY = 0, moving = false;
    const turn = () => {
      x += (toX - x) * 0.09;
      y += (toY - y) * 0.09;
      moving = Math.abs(toX - x) + Math.abs(toY - y) > 0.002;
      if (!moving) { x = toX; y = toY; }
      const size = Math.hypot(x, y);
      // one turn around an axis lying in the page; the element's own transform stays free
      phones.forEach(p => {
        p.el.style.rotate = size ? `${(-y).toFixed(4)} ${x.toFixed(4)} 0 ${(size * p.deg).toFixed(3)}deg` : '';
      });
      if (moving) requestAnimationFrame(turn);
    };
    const aim = (ax, ay) => {
      toX = ax; toY = ay;
      if (!moving) { moving = true; requestAnimationFrame(turn); }
    };
    const drift = () => {
      const r = box(area);
      if (r.bottom < 0) return;
      const past = calm.matches ? 0 : Math.max(0, -r.top);
      phones.forEach(p => {
        const by = clamp(past * p.depth, -60, 60);
        p.el.style.translate = by ? `0 ${by.toFixed(1)}px` : '';
      });
    };
    area.addEventListener('pointermove', e => {
      if (calm.matches || !fine.matches || e.pointerType === 'touch') return;
      const r = box(area);
      aim(clamp((e.clientX - r.left) / r.width * 2 - 1, -1, 1), clamp((e.clientY - r.top) / r.height * 2 - 1, -1, 1));
    }, passive);
    area.addEventListener('pointerleave', () => aim(0, 0), passive);
    calm.addEventListener('change', () => { aim(0, 0); drift(); });
    jobs.push(drift);
    drift();
  });
}

/* ---- Accent ---- */
function accent() {
  const dots = all('[data-swatch]');
  const mark = () => dots.forEach(d => d.setAttribute('aria-pressed', d.dataset.swatch === root.dataset.accent));
  dots.forEach(d => d.addEventListener('click', () => {
    const apply = () => { root.dataset.accent = d.dataset.swatch; mark(); };
    if (d.dataset.swatch === root.dataset.accent) return;
    if (!doc.startViewTransition || calm.matches) return apply();
    const vt = doc.startViewTransition(apply);
    // a quick second tap skips the first fade; that is not an error
    vt.ready.catch(noop);
    vt.finished.catch(noop);
  }));
  mark();
}

/* ---- Gallery ---- */
function gallery(el) {
  const tabs = all('[data-tab]', el), panels = all('[data-panel]', el);
  const prev = all('[data-prev]', el), next = all('[data-next]', el), goals = new Map();
  if (!panels.length) return;
  let current = panels[0], timer;

  const trackOf = panel => panel.querySelector('[data-track]') || panel;
  const most = t => t.scrollWidth - t.clientWidth;
  // Going forward makes scrollLeft negative in RTL; the distance from the start is the same in both.
  const at = t => Math.abs(t.scrollLeft);
  const off = (list, is) => list.forEach(b => b.setAttribute('aria-disabled', is));
  const arrows = () => {
    const t = trackOf(current);
    off(prev, at(t) <= 2);
    off(next, at(t) >= most(t) - 2);
  };
  const settle = () => {
    clearTimeout(timer);
    timer = setTimeout(() => { goals.clear(); arrows(); }, 160);
  };
  const move = way => {
    const t = trackOf(current), [a, b] = t.children;
    if (!a) return;
    const one = b ? Math.abs(box(b).left - box(a).left) : box(a).width;
    // Quick taps add up instead of restarting from the middle of a scroll.
    const goal = clamp((goals.has(t) ? goals.get(t) : at(t)) + way * one, 0, most(t));
    goals.set(t, goal);
    settle();
    t.scrollTo({ left: rtl(t) ? -goal : goal, behavior: calm.matches ? 'instant' : 'smooth' });
  };
  // +1 forward, -1 back, 0 for any other key
  const wayOf = e => {
    if (e.altKey || e.ctrlKey || e.metaKey || e.shiftKey) return 0;
    const way = { ArrowRight: 1, ArrowLeft: -1 }[e.key] || 0;
    return rtl(e.currentTarget) ? -way : way;
  };
  const select = (tab, byHand) => {
    const panel = panels.find(p => p.dataset.panel === tab.dataset.tab);
    if (!panel) return;
    current = panel;
    tabs.forEach(t => { t.setAttribute('aria-selected', t === tab); t.tabIndex = t === tab ? 0 : -1; });
    panels.forEach(p => { p.hidden = p !== panel; p.classList.toggle('nj-swap', byHand && p === panel); });
    if (byHand) tab.focus({ preventScroll: true });
    arrows();
  };

  panels.forEach(panel => {
    const t = trackOf(panel);
    t.tabIndex = 0;
    t.addEventListener('scroll', () => { settle(); requestAnimationFrame(arrows); }, passive);
    t.addEventListener('pointerdown', () => goals.clear(), passive);
    t.addEventListener('keydown', e => {
      const way = e.target === t && wayOf(e);
      if (way) { e.preventDefault(); move(way); }
    });
  });
  const press = (list, way) => list.forEach(b => b.addEventListener('click', () => {
    if (b.getAttribute('aria-disabled') !== 'true') move(way);
  }));
  press(prev, -1);
  press(next, 1);

  if (tabs.length > 1) {
    tabs[0].parentNode.setAttribute('role', 'tablist');
    tabs.forEach((t, i) => {
      const panel = panels.find(p => p.dataset.panel === t.dataset.tab), n = tabs.length;
      t.setAttribute('role', 'tab');
      if (panel) {
        panel.setAttribute('role', 'tabpanel');
        panel.setAttribute('aria-labelledby', idOf(t));
        t.setAttribute('aria-controls', idOf(panel));
      }
      t.addEventListener('click', () => select(t, true));
      t.addEventListener('keydown', e => {
        const way = wayOf(e);
        const to = way ? (i + way + n) % n : e.key === 'Home' ? 0 : e.key === 'End' ? n - 1 : -1;
        if (to >= 0) { e.preventDefault(); select(tabs[to], true); }
      });
    });
    select(tabs[0], false);
  }
  jobs.push(arrows);
  arrows();
}

/* ---- Share ---- */
function share(btn) {
  const { title, text, copied, manual } = btn.dataset;
  const url = new URL(btn.dataset.url || '', location.href).href;
  let note = btn.parentNode.querySelector('[data-share-status]'), timer;
  if (!note) {
    note = doc.createElement('p');
    note.dataset.shareStatus = '';
    btn.after(note);
  }
  note.setAttribute('role', 'status');

  const byHand = () => {
    clearTimeout(timer);
    const field = doc.createElement('input');
    field.className = 'nj-field';
    field.readOnly = true;
    field.value = url;
    field.setAttribute('aria-label', manual || url);
    field.addEventListener('focus', () => field.select());
    note.replaceChildren(manual || '', field);
    field.focus();
  };
  const copy = async () => {
    try { await navigator.clipboard.writeText(url); } catch (e) { return byHand(); }
    note.textContent = copied || url;
    clearTimeout(timer);
    timer = setTimeout(() => { note.textContent = ''; }, 6000);
  };
  btn.addEventListener('click', () => {
    if (!navigator.share) return copy();
    // closing the share sheet is a choice, not a failure
    navigator.share({ title, text, url }).catch(err => err.name === 'AbortError' || copy());
  });
}

/* ---- Mobile menu ---- */
function menu(btn) {
  const list = doc.getElementById(btn.getAttribute('aria-controls'));
  if (!list) return;
  const isOpen = () => btn.getAttribute('aria-expanded') === 'true';
  const set = open => {
    btn.setAttribute('aria-expanded', open);
    list.classList.toggle('is-open', open);
    root.classList.toggle('menu-open', open);
  };
  const outside = e => { if (isOpen() && !list.contains(e.target) && !btn.contains(e.target)) set(false); };
  set(false);
  btn.addEventListener('click', () => set(!isOpen()));
  list.addEventListener('click', e => { if (e.target.closest('a')) set(false); });
  doc.addEventListener('keydown', e => { if (e.key === 'Escape' && isOpen()) { set(false); btn.focus(); } });
  doc.addEventListener('click', outside);
  doc.addEventListener('focusin', outside);
  jobs.push(() => { if (isOpen() && !btn.getClientRects().length) set(false); });
}

/* ---- Decorative count: ends on exactly the time that is written ---- */
function countdown(el) {
  const text = el.textContent.trim(), zero = /[٠-٩]/.test(text) ? 0x660 : 48;
  const parts = [...text].map(c => c === ':' ? c : c.charCodeAt(0) - zero).join('').split(':').map(Number);
  if (calm.matches || !win.IntersectionObserver || parts.length < 2 || parts.some(isNaN)) return;
  let left = +el.dataset.countdown || 5;
  const write = () => {
    let rest = parts.reduce((sum, p) => sum * 60 + p, 0) + left;
    // from the last place to the first, keeping the written width
    el.textContent = left > 0 ? text.split(':').reduceRight((out, p, i) => {
      const v = String(i ? rest % 60 : rest).padStart(p.length, '0').replace(/\d/g, d => String.fromCharCode(zero + +d));
      rest = Math.floor(rest / 60);
      return out ? v + ':' + out : v;
    }, '') : text;
  };
  const tick = () => { left = calm.matches ? 0 : left - 1; write(); if (left > 0) setTimeout(tick, 1000); };
  const watch = new IntersectionObserver(seen => {
    if (!seen.some(e => e.isIntersecting)) return;
    watch.disconnect();
    setTimeout(tick, 1000);
  }, { threshold: 0.5 });
  write();
  watch.observe(el);
}

// Each part stands alone: if one fails in an old browser, the others still work.
const attempt = (fn, el) => { try { fn(el); } catch (e) { /* the page stays readable as it is */ } };
Object.entries({ menu, day, gallery, share, countdown }).forEach(([name, fn]) => {
  all(`[data-${name}]`).forEach(el => attempt(fn, el));
});
[accent, hero, reveal].forEach(fn => attempt(fn));
})();
