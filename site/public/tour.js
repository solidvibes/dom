// Each tour (How it works, At your desk) plays by itself: a step every 5 seconds while it is on screen.
// Hovering, tapping or focusing a step stops it; it starts again after 5 quiet seconds.
const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
for (const tour of still ? [] : document.querySelectorAll('.tour')) {
  const steps = [...tour.querySelectorAll(':scope > input[type="radio"]')];
  let timer = 0;
  let hovered = false;
  let visible = false;

  const stop = () => {
    clearTimeout(timer);
    tour.classList.remove('playing');
  };
  const play = () => {
    stop();
    if (hovered || !visible) return;
    tour.classList.add('playing');
    timer = setTimeout(() => {
      const shown = steps.findIndex((step) => step.checked);
      steps[(shown + 1) % steps.length].checked = true;
      play();
    }, 5000);
  };
  const rest = () => {
    stop();
    timer = setTimeout(play, 5000);
  };

  tour.addEventListener('pointerenter', (event) => {
    if (event.pointerType === 'mouse') { hovered = true; stop(); }
  });
  tour.addEventListener('pointerleave', (event) => {
    if (event.pointerType === 'mouse') { hovered = false; rest(); }
  });
  tour.addEventListener('change', rest);
  tour.addEventListener('focusin', rest);
  new IntersectionObserver(([entry]) => {
    visible = entry.isIntersecting;
    visible ? play() : stop();
  }, { threshold: 0.4 }).observe(tour);
}
