/**
 * Drag slides with the pointer, touch, or horizontal trackpad swipe, then settle
 * with a gentle damped deceleration curve. Vertical scrolling and pinch zoom
 * stay native; controls outside the viewport are not draggable.
 * @param {HTMLElement} element
 * @param {() => HTMLElement[]} getSlides
 * @param {(index: number) => void} onChange
 */
export function initSwipe(element, getSlides, onChange) {
  /** @type {{ id: number, x: number, y: number, dragging: boolean, lastX: number, lastT: number, vx: number } | null} */
  let gesture = null;
  /** @type {{ active: HTMLElement, neighbor: HTMLElement, width: number, dx: number, direction: number } | null} */
  let preview = null;
  /** @type {Animation[]} */
  let animations = [];
  /** @type {(() => void) | null} */
  let finishPending = null;
  let revision = 0;
  let suppressClick = false;
  let wheelDx = 0;
  /** @type {ReturnType<typeof setTimeout> | null} */
  let wheelTimer = null;
  element.dataset.swipe = '';

  const DAMPED_EASE = 'cubic-bezier(0.16, 1, 0.3, 1)';
  const GENTLE_EASE = 'cubic-bezier(0.22, 1, 0.36, 1)';

  const clearWheel = () => {
    if (wheelTimer !== null) {
      clearTimeout(wheelTimer);
      wheelTimer = null;
    }
    wheelDx = 0;
  };

  const release = () => {
    const id = gesture?.id;
    gesture = null;
    element.classList.remove('is-dragging');
    if (id !== undefined && element.hasPointerCapture(id)) element.releasePointerCapture(id);
  };
  const hideNeighbor = () => {
    if (!preview) return;
    preview.neighbor.classList.add('hidden');
    preview.neighbor.classList.remove('swipe-neighbor');
    preview.neighbor.style.removeProperty('transform');
    preview.neighbor.style.removeProperty('opacity');
    preview.neighbor.inert = false;
  };
  const reset = () => {
    revision++;
    finishPending = null;
    clearWheel();
    release();
    animations.forEach((animation) => animation.cancel());
    animations = [];
    if (preview) {
      preview.active.style.removeProperty('transform');
      preview.active.style.removeProperty('opacity');
      hideNeighbor();
      preview = null;
    }
  };
  /**
   * @param {number} dx
   * @param {number} direction
   * @param {HTMLElement} [target]
   */
  const drag = (dx, direction = preview?.direction ?? (dx < 0 ? 1 : -1), target) => {
    const slides = getSlides();
    const active = preview?.active ?? slides.find((slide) => !slide.classList.contains('hidden'));
    if (!active || slides.length < 2) return;
    const neighbor = target ?? slides[(slides.indexOf(active) + direction + slides.length) % slides.length];
    if (preview?.neighbor !== neighbor) hideNeighbor();
    const width = preview?.width ?? element.clientWidth;
    // Keep this gesture between its original pair of slides. Reversing past
    // the starting point returns to the active slide without revealing a third.
    dx = direction > 0 ? Math.max(-width, Math.min(0, dx)) : Math.max(0, Math.min(width, dx));
    preview = { active, neighbor, width, dx, direction };
    neighbor.classList.add('swipe-neighbor');
    neighbor.classList.remove('hidden');
    neighbor.inert = true;
    const progress = width > 0 ? Math.min(1, Math.abs(dx) / width) : 0;
    active.style.transform = `translateX(${dx}px)`;
    active.style.opacity = String(1 - progress * 0.14);
    neighbor.style.transform = `translateX(${dx + direction * width}px)`;
    neighbor.style.opacity = String(0.86 + progress * 0.14);
  };
  /**
   * @param {boolean} advance
   * @param {number} [durationOverride]
   * @param {string} [easingOverride]
   */
  const settle = (advance, durationOverride, easingOverride) => {
    release();
    if (!preview) return;
    const { active, neighbor, width, dx, direction } = preview;
    const finish = () => {
      reset();
      if (advance) onChange(getSlides().indexOf(neighbor));
    };
    finishPending = finish;
    if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
      finish();
      return;
    }
    const destination = advance ? -direction * width : 0;
    const remaining = width > 0 ? Math.abs(destination - dx) / width : 1;
    // Dynamic damped duration: longer tail for full slides, softer snap for partial drags.
    const duration = durationOverride ?? Math.round(340 + remaining * 200);
    const easing = easingOverride ?? DAMPED_EASE;
    const startProgress = width > 0 ? Math.min(1, Math.abs(dx) / width) : 0;
    const activeFromOpacity = 1 - startProgress * 0.14;
    const neighborFromOpacity = 0.86 + startProgress * 0.14;
    const options = { duration, easing, fill: /** @type {FillMode} */ ('forwards') };
    animations = [
      active.animate(
        [
          { transform: `translateX(${dx}px)`, opacity: activeFromOpacity },
          { transform: `translateX(${destination}px)`, opacity: advance ? 0.84 : 1 },
        ],
        options,
      ),
      neighbor.animate(
        [
          { transform: `translateX(${dx + direction * width}px)`, opacity: neighborFromOpacity },
          { transform: `translateX(${destination + direction * width}px)`, opacity: advance ? 1 : 0.84 },
        ],
        options,
      ),
    ];
    const currentRevision = ++revision;
    Promise.all(animations.map((animation) => animation.finished)).then(() => {
      if (revision === currentRevision) finish();
    }).catch(() => {}); // Another interaction or image removal cancelled the snap.
  };

  /**
   * Animate directly to a dot's slide, or follow an arrow/auto-advance direction.
   * @param {number} index
   * @param {number} [direction]
   */
  const goTo = (index, direction) => {
    const slides = getSlides();
    const active = preview?.active ?? slides.find((slide) => !slide.classList.contains('hidden'));
    reset();
    if (!active || slides.length < 2) return;
    index = ((index % slides.length) + slides.length) % slides.length;
    if (slides[index] === active) return;
    drag(0, direction ?? Math.sign(index - slides.indexOf(active)), slides[index]);
    settle(true, 620, GENTLE_EASE);
  };
  /** @param {number} direction */
  const move = (direction) => {
    const slides = getSlides();
    const current = animations.length ? preview?.neighbor : preview?.active;
    const active = current ?? slides.find((slide) => !slide.classList.contains('hidden'));
    if (active) goTo(slides.indexOf(active) + direction, direction);
  };

  element.addEventListener('pointerdown', (event) => {
    if (!event.isPrimary) {
      reset();
      return;
    }
    if (event.button !== 0) return;
    suppressClick = false;
    if (event.target instanceof Element && event.target.closest('button')) return;
    clearWheel();
    if (finishPending) finishPending();
    else reset();
    if (getSlides().length < 2) return;
    const now = Date.now();
    gesture = {
      id: event.pointerId,
      x: event.clientX,
      y: event.clientY,
      dragging: false,
      lastX: event.clientX,
      lastT: now,
      vx: 0,
    };
  });
  element.addEventListener('pointermove', (event) => {
    if (!gesture || event.pointerId !== gesture.id) return;
    const dx = event.clientX - gesture.x;
    const dy = event.clientY - gesture.y;
    const now = Date.now();
    const dt = now - gesture.lastT;
    if (dt > 0) {
      const instantVx = (event.clientX - gesture.lastX) / dt;
      gesture.vx = gesture.vx * 0.4 + instantVx * 0.6;
      gesture.lastX = event.clientX;
      gesture.lastT = now;
    }
    if (!gesture.dragging) {
      if (Math.max(Math.abs(dx), Math.abs(dy)) < 6) return;
      if (Math.abs(dy) >= Math.abs(dx)) {
        reset();
        return;
      }
      gesture.dragging = true;
      suppressClick = true;
      element.setPointerCapture(event.pointerId);
      element.classList.add('is-dragging');
    }
    event.preventDefault();
    drag(dx);
  });
  element.addEventListener('pointerup', (event) => {
    if (!gesture || event.pointerId !== gesture.id) return;
    const dx = event.clientX - gesture.x;
    const dy = event.clientY - gesture.y;
    const vx = gesture.vx;
    const wasDragging = gesture.dragging;
    if (wasDragging) drag(dx);
    const displaced = Math.abs(preview?.dx ?? 0);
    const width = preview?.width || element.clientWidth || 400;
    const threshold = Math.min(80, Math.max(40, width * 0.15));
    const flickForward =
      preview &&
      displaced >= 24 &&
      Math.sign(vx) === -preview.direction &&
      Math.abs(vx) >= 0.42;
    settle(wasDragging && Math.abs(dx) > Math.abs(dy) && (displaced >= threshold || !!flickForward));
  });
  element.addEventListener('pointercancel', (event) => {
    if (event.pointerId === gesture?.id) settle(false);
  });
  element.addEventListener('lostpointercapture', (event) => {
    if (event.target === element && event.pointerId === gesture?.id) settle(false);
  });
  element.addEventListener('pointerleave', () => {
    if (gesture && !gesture.dragging) reset();
  });

  // Trackpad horizontal two-finger drag with live resistance & smooth damped snap.
  element.addEventListener(
    'wheel',
    (event) => {
      if (Math.abs(event.deltaX) <= Math.abs(event.deltaY) || Math.abs(event.deltaX) < 1) return;
      if (getSlides().length < 2) return;
      event.preventDefault();
      if (finishPending) finishPending();
      // Slight damping factor so fast trackpad momentum feels controlled and weighty.
      wheelDx -= event.deltaX * 0.72;
      drag(wheelDx);
      if (wheelTimer !== null) clearTimeout(wheelTimer);
      wheelTimer = setTimeout(() => {
        wheelTimer = null;
        const width = preview?.width || element.clientWidth || 400;
        const displaced = Math.abs(preview?.dx ?? 0);
        wheelDx = 0;
        settle(displaced >= Math.min(80, Math.max(36, width * 0.14)));
      }, 135);
    },
    { passive: false },
  );

  element.addEventListener('dragstart', (event) => event.preventDefault());
  element.addEventListener('click', (event) => {
    if (!suppressClick || event.detail === 0) return;
    suppressClick = false;
    event.preventDefault();
    event.stopImmediatePropagation();
  }, true);
  window.addEventListener('resize', reset);
  return { reset, goTo, move };
}
