export const TUNING = {
  gap: 14,            // px between slides while they move
  snapOmega: 14,      // rad/s, critically damped spring after a user release
  autoOmega: 7.5,     // rad/s, softer glide for auto-advance
  autoDelay: 6000,    // ms between auto-advances
  slop: 6,            // px a press must travel before it becomes a drag
  flickVelocity: 0.3, // px/ms that carries a release to the next slide
  wheelIdleMin: 60,   // ms of trackpad silence that ends a brisk swipe
  wheelIdleMax: 240,  // ms of trackpad silence that ends a slow, sparse one
  wheelReach: 0.15,   // s of travel at the fingers' speed used to pick the wheel target
  wheelOmega: 10,     // rad/s, gentler spring once the trackpad goes quiet
  wheelCommit: 0.12,  // slides short of the neighbour where a moving swipe is left to the spring
};

/** Exact step of a critically damped spring. Returns [x, v] after dt seconds. */
export function springStep(x, v, target, omega, dt) {
  const a = x - target;
  const b = v + omega * a;
  const e = Math.exp(-omega * dt);
  return [target + (a + b * dt) * e, (b - omega * (a + b * dt)) * e];
}

/** Signed distance of slide i from track position pos on a ring of n slides, in [-n/2, n/2). */
export function wrapOffset(i, pos, n) {
  const half = n / 2;
  return ((((i - pos + half) % n) + n) % n) - half;
}

/** Slide a release at pos with velocity v settles on; flick is the speed that carries it over. */
export function pickTarget(pos, v, flick) {
  if (v > flick) return Math.floor(pos) + 1;
  if (v < -flick) return Math.ceil(pos) - 1;
  return Math.round(pos);
}

export function createVelocityTracker(windowMs = 100) {
  let samples = [];
  return {
    reset() { samples = []; },
    add(t, x) {
      samples.push({ t, x });
      while (samples.length > 2 && t - samples[0].t > windowMs) samples.shift();
    },
    /** Units of x per ms over the recent window; 0 once the input has gone stale. */
    get(now, staleMs = 80) {
      if (samples.length < 2) return 0;
      const first = samples[0];
      const last = samples[samples.length - 1];
      if (now - last.t > staleMs || last.t - first.t < 1) return 0;
      return (last.x - first.x) / (last.t - first.t);
    },
  };
}

const mod = (x, n) => ((x % n) + n) % n;
const clamp = (x, lo, hi) => Math.min(hi, Math.max(lo, x));

/**
 * Groups horizontal wheel deltas into gestures. Wheel events never say whether
 * the fingers are still down, so a gesture only ends on silence, and the silence
 * it waits for grows when the events were already sparse (a slow drag).
 */
export function createWheelGesture(t = TUNING) {
  let active = false, lastT = -Infinity, travelled = 0, gaps = [];
  const tracker = createVelocityTracker(120);
  const limit = () => clamp(3 * Math.max(0, ...gaps) + 30, t.wheelIdleMin, t.wheelIdleMax);
  return {
    get active() { return active; },
    /** Feed a delta; true when it opens a new gesture. */
    push(dx, now) {
      if (active && now - lastT >= limit()) active = false;
      const opened = !active;
      if (opened) {
        active = true; travelled = 0; gaps = [];
        tracker.reset();
      } else {
        gaps.push(Math.min(now - lastT, t.wheelIdleMax));
        if (gaps.length > 6) gaps.shift();
      }
      travelled += dx;
      tracker.add(now, travelled);
      lastT = now;
      return opened;
    },
    /** Call once per frame; true (once) when the fingers have gone quiet. */
    idle(now) {
      if (!active || now - lastT < limit()) return false;
      active = false;
      return true;
    },
    /** px/ms the fingers were moving at when last heard from. */
    intent() { return tracker.get(lastT, Infinity); },
    /** px/ms the track still carries right now; 0 once it has been waiting. */
    velocity(now) { return tracker.get(now); },
    cancel() { active = false; },
  };
}

/**
 * A continuous ring of slides on one track. Pointer, touch and horizontal
 * trackpad input move the track 1:1; releases hand it to a critically damped
 * spring that snaps to the nearest slide. Positions are fractional slide
 * indices, unclamped, so the ring wraps in both directions.
 * @param {HTMLElement} root a [data-fcarousel] element
 */
export function initShowcase(root) {
  const viewport = root.querySelector('[data-carousel-viewport]');
  const slides = [...root.querySelectorAll('[data-fslide]')];
  const dots = [...root.querySelectorAll('[data-carousel-dot]')];
  const n = slides.length;
  if (n < 2 || !viewport) return;

  const reduced = () => window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  const ac = new AbortController();
  const { signal } = ac;

  let pos = 0;               // fractional track position in slides, not wrapped
  let vel = 0;               // slides per second
  let target = 0;
  let omega = TUNING.snapOmega;
  let mode = 'rest';         // rest | spring
  let stride = 0;            // measured lazily via ResizeObserver (avoids forced sync layout on mount)
  let cur = -1;
  let suppressClick = false;
  let gesture = null;
  let anchor = 0;
  let committed = 0;
  let rafId = null;
  let lastTs = null;
  let autoTimer = null;
  let resetAuto = () => {};
  const tracker = createVelocityTracker();
  const wheel = createWheelGesture();

  viewport.dataset.swipe = '';
  for (const slide of slides) slide.classList.remove('invisible');

  const dead = () => {
    if (stride <= TUNING.gap) stride = viewport.clientWidth + TUNING.gap;
    return stride <= TUNING.gap;
  };

  const render = () => {
    const moving = mode === 'spring' || Boolean(gesture?.dragging) || wheel.active;
    for (let i = 0; i < n; i++) {
      const off = wrapOffset(i, pos, n);
      const slide = slides[i];
      if (Math.abs(off) < 1) {
        slide.style.visibility = 'visible';
        slide.style.willChange = moving ? 'transform' : '';
        slide.style.transform = `translate3d(${(off * stride).toFixed(2)}px, 0, 0)`;
      } else {
        slide.style.visibility = 'hidden';
        slide.style.willChange = '';
      }
    }
    const next = mod(Math.round(pos), n);
    if (next !== cur) {
      cur = next;
      slides.forEach((slide, i) => { slide.inert = i !== cur; });
      dots.forEach((dot, i) => {
        dot.setAttribute('aria-selected', i === cur ? 'true' : 'false');
      });
      root.toggleAttribute('data-active-dark', slides[cur].hasAttribute('data-dark-slide'));
      root.toggleAttribute('data-active-light', slides[cur].hasAttribute('data-light-slide'));
    }
  };

  const rest = () => {
    pos = target = mod(target, n);
    vel = 0;
    mode = 'rest';
    render();
  };

  const tick = (ts) => {
    rafId = null;
    const dt = lastTs === null ? 1 / 60 : Math.min((ts - lastTs) / 1000, 0.034);
    lastTs = ts;
    if (mode === 'spring') {
      [pos, vel] = springStep(pos, vel, target, omega, dt);
      if (Math.abs(pos - target) * stride < 0.25 && Math.abs(vel) * stride < 8) rest();
      else render();
    }
    if (wheel.idle(ts)) releaseWheel(ts);
    if (mode === 'spring' || wheel.active) {
      rafId = requestAnimationFrame(tick);
    } else {
      lastTs = null;
    }
  };

  const startTicker = () => {
    if (rafId === null) {
      lastTs = null;
      rafId = requestAnimationFrame(tick);
    }
  };

  const settleTo = (to, v, baseOmega = TUNING.snapOmega) => {
    target = to;
    if (reduced() || Math.abs(target - pos) < 1e-4) {
      rest();
      return;
    }
    const dist = Math.abs(target - pos);
    const s = Math.sign(target - pos);
    const toward = s * v;
    omega = Math.min(baseOmega * 2.5, Math.max(baseOmega, toward / dist));
    vel = toward > omega * dist ? s * omega * dist : v;
    mode = 'spring';
    startTicker();
  };
  const settle = (v) => settleTo(pickTarget(pos, v, TUNING.flickVelocity * 1000 / stride), v);
  const releaseWheel = (now) => {
    resetAuto();
    if (committed) {
      committed = 0;
      return;
    }
    const reach = wheel.intent() * 1000 / stride * TUNING.wheelReach;
    settleTo(
      clamp(Math.round(pos + reach), anchor - 1, anchor + 1),
      wheel.velocity(now) * 1000 / stride,
      TUNING.wheelOmega,
    );
  };

  let eagerTimer = null;
  let eagerUsesIdle = false;
  const eagerize = () => {
    eagerTimer = null;
    for (const slide of slides) {
      for (const img of slide.querySelectorAll('img[loading="lazy"]')) {
        img.loading = 'eager';
      }
    }
  };
  const scheduleEagerize = () => {
    // Defer offscreen slide preloading until after View Transition & idle so
    // returning to the home page never triggers a synchronous multi-slide decode burst.
    if ('requestIdleCallback' in window) {
      eagerUsesIdle = true;
      eagerTimer = requestIdleCallback(eagerize, { timeout: 1200 });
    } else {
      eagerUsesIdle = false;
      eagerTimer = setTimeout(eagerize, 600);
    }
  };
  if (document.readyState === 'complete') scheduleEagerize();
  else window.addEventListener('load', scheduleEagerize, { once: true, signal });

  const measure = (entries) => {
    const width = entries?.[0]?.contentRect?.width ?? viewport.clientWidth;
    const nextStride = width + TUNING.gap;
    if (nextStride === stride) return;
    stride = nextStride;
    render();
  };
  let ro = null;
  if (typeof ResizeObserver !== 'undefined') {
    ro = new ResizeObserver(measure);
    ro.observe(viewport);
  } else {
    window.addEventListener('resize', measure, { signal });
  }

  const endGesture = (v) => {
    if (!gesture) return;
    if (gesture.dragging && viewport.hasPointerCapture(gesture.id)) {
      viewport.releasePointerCapture(gesture.id);
    }
    viewport.classList.remove('is-dragging');
    const { dragging, caught } = gesture;
    gesture = null;
    if (dragging) settle(v);
    else if (caught) settle(0);
    resetAuto();
  };

  viewport.addEventListener('pointerdown', (event) => {
    if (dead()) return;
    if (!event.isPrimary) {
      if (gesture?.dragging) endGesture(0);
      return;
    }
    if (event.button !== 0) return;
    suppressClick = mode === 'spring' && Math.abs(pos - target) * stride > 2;
    let caught = false;
    if (mode === 'spring') {
      mode = 'rest';
      vel = 0;
      caught = true;
    }
    wheel.cancel();
    gesture = {
      id: event.pointerId,
      x0: event.clientX,
      y0: event.clientY,
      pos0: pos,
      dragging: false,
      caught,
    };
    tracker.reset();
    tracker.add(event.timeStamp, event.clientX);
  }, { signal });

  viewport.addEventListener('pointermove', (event) => {
    if (!gesture || event.pointerId !== gesture.id) return;
    tracker.add(event.timeStamp, event.clientX);
    const dx = event.clientX - gesture.x0;
    const dy = event.clientY - gesture.y0;
    if (!gesture.dragging) {
      if (Math.max(Math.abs(dx), Math.abs(dy)) < TUNING.slop) return;
      if (Math.abs(dy) >= Math.abs(dx)) {
        const caught = gesture.caught;
        gesture = null;
        if (caught) settle(0);
        return;
      }
      gesture.dragging = true;
      suppressClick = true;
      viewport.setPointerCapture(event.pointerId);
      viewport.classList.add('is-dragging');
      gesture.x0 = event.clientX;
      gesture.pos0 = pos;
      return;
    }
    event.preventDefault();
    pos = gesture.pos0 - (event.clientX - gesture.x0) / stride;
    render();
  }, { signal });

  viewport.addEventListener('pointerup', (event) => {
    if (!gesture || event.pointerId !== gesture.id) return;
    if (gesture.dragging) {
      pos = gesture.pos0 - (event.clientX - gesture.x0) / stride;
      render();
      endGesture(-tracker.get(event.timeStamp) * 1000 / stride);
    } else {
      endGesture(0);
    }
  }, { signal });

  viewport.addEventListener('pointercancel', (event) => {
    if (event.pointerId === gesture?.id) endGesture(0);
  }, { signal });
  viewport.addEventListener('lostpointercapture', (event) => {
    if (event.target === viewport && event.pointerId === gesture?.id) endGesture(0);
  }, { signal });

  viewport.addEventListener('dragstart', (event) => event.preventDefault(), { signal });
  viewport.addEventListener('click', (event) => {
    if (!suppressClick || event.detail === 0) return;
    suppressClick = false;
    event.preventDefault();
    event.stopImmediatePropagation();
  }, { capture: true, signal });

  viewport.addEventListener(
    'wheel',
    (event) => {
      if (event.ctrlKey || dead()) return;
      const dx = event.deltaX * (event.deltaMode ? 16 : 1);
      const dy = event.deltaY * (event.deltaMode ? 16 : 1);
      if (gesture?.dragging) return;
      if (!wheel.active && (Math.abs(dx) <= Math.abs(dy) || Math.abs(dx) < 1)) return;
      event.preventDefault();
      const dir = Math.sign(dx);
      const opened = wheel.push(dx, event.timeStamp);
      // A new gesture, or fingers pulling back against a swipe the spring is finishing.
      if (opened || (committed && dir === -committed)) {
        resetAuto();
        if (mode === 'spring') {
          mode = 'rest';
          vel = 0;
        }
        anchor = Math.round(pos);
        committed = 0;
        startTicker();
      }
      if (committed) return;
      pos = clamp(pos + dx / stride, anchor - 1, anchor + 1);
      render();
      const side = Math.sign(pos - anchor);
      const v = wheel.velocity(event.timeStamp) * 1000 / stride;
      if (
        side && dir === side
        && 1 - Math.abs(pos - anchor) < TUNING.wheelCommit
        && Math.abs(v) > TUNING.flickVelocity * 1000 / stride
      ) {
        committed = side;
        settleTo(anchor + side, v);
      }
    },
    { passive: false, signal },
  );

  // Auto-advance every 5s. Manual sliding resets the 5s countdown rather than
  // permanently stopping playback; each 5s tick checks whether a pointer or
  // active gesture is occupying the showcase and retries on the next 5s tick.
  if (!reduced()) {
    const scheduleAuto = () => {
      if (autoTimer !== null) {
        clearTimeout(autoTimer);
        autoTimer = null;
      }
      autoTimer = setTimeout(() => {
        autoTimer = null;
        const occupied = root.matches(':hover') || Boolean(gesture) || wheel.active;
        if (!document.hidden && !occupied && mode === 'rest' && !dead()) {
          target = Math.round(pos) + 1;
          omega = TUNING.autoOmega;
          vel = 0;
          mode = 'spring';
          startTicker();
        }
        scheduleAuto();
      }, TUNING.autoDelay);
    };
    resetAuto = scheduleAuto;
    root.addEventListener('pointerdown', resetAuto, { signal });
    root.addEventListener('touchstart', resetAuto, { passive: true, signal });
    scheduleAuto();
  }

  const goRelative = (delta) => {
    if (dead()) return;
    wheel.cancel();
    const base = mode === 'spring' ? Math.round(target) : Math.round(pos);
    settleTo(base + delta, 0, TUNING.snapOmega);
    resetAuto();
  };

  for (const dot of dots) {
    const idx = Number(dot.dataset.carouselDot);
    if (!Number.isInteger(idx)) continue;
    dot.addEventListener('click', () => {
      if (dead()) return;
      wheel.cancel();
      const base = Math.round(pos);
      const offset = wrapOffset(idx, mod(base, n), n);
      if (offset === 0 && mode === 'rest') return;
      settleTo(base + offset, 0, TUNING.snapOmega);
      resetAuto();
    }, { signal });
  }

  root.addEventListener('keydown', (event) => {
    if (event.key === 'ArrowLeft') {
      event.preventDefault();
      goRelative(-1);
    } else if (event.key === 'ArrowRight') {
      event.preventDefault();
      goRelative(1);
    }
  }, { signal });

  render();

  return {
    index: () => mod(Math.round(pos), n),
    position: () => pos,
    destroy: () => {
      if (autoTimer !== null) {
        clearTimeout(autoTimer);
        autoTimer = null;
      }
      if (rafId !== null) {
        cancelAnimationFrame(rafId);
        rafId = null;
      }
      if (eagerTimer !== null) {
        if (eagerUsesIdle && 'cancelIdleCallback' in window) cancelIdleCallback(eagerTimer);
        else clearTimeout(eagerTimer);
        eagerTimer = null;
      }
      ac.abort();
      ro?.disconnect();
    },
  };
}
