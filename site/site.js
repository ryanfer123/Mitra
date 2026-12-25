import { waterModel } from './molecule.js';

const $ = selector => document.querySelector(selector);
const all = selector => document.querySelectorAll(selector);
const reduced = matchMedia('(prefers-reduced-motion: reduce)');
const water = waterModel($('#water'), reduced);
const video = $('video');
const voice = $('#voice');
const lesson = $('#lesson');
const cover = $('.cover');
function showCover(show) {
  cover.hidden = !show;
  video.inert = show;
}
const dialog = $('#access');
const format = t => Math.floor(t / 60) + ':' + String(Math.floor(t % 60)).padStart(2, '0');

// One voice at a time. Leave the movie at its current position when interrupted.
function silenceExcept(active) {
  for (const media of [video, voice, lesson]) {
    if (media === active || media.paused) continue;
    media.pause();
    if (media !== video) media.currentTime = 0;
  }
}

const bars = [4,5,7,9,13,17,28,52,34,22,12,19,10,15,25,48,76,98,71,35,23,12,9,15,23,36,33,16,10,6,4,4];
for (const wave of all('.wave')) {
  bars.forEach((height, i) => {
    const bar = document.createElement('i');
    bar.style.setProperty('--size', height + '%');
    bar.style.setProperty('--delay', -(i * .37 % 1.7) + 's');
    wave.append(bar);
  });
}

function bindSample(audio, button, output, update) {
  function render() {
    const playing = !audio.paused;
    button.setAttribute('aria-pressed', playing);
    button.querySelector('use').setAttribute('href', playing ? '#stop' : '#play');
    update(playing, audio.currentTime);
  }
  function start() {
    silenceExcept(audio);
    audio.play().catch(error => {
      if (error.name === 'AbortError') return;
      render();
      output.textContent = 'Audio unavailable. Tap to retry.';
    });
  }
  button.addEventListener('click', () => audio.paused ? start() : silenceExcept());
  for (const name of ['play','pause','ended','timeupdate','emptied']) {
    audio.addEventListener(name, render);
  }
  return start;
}

const question = $('.question');
const prompt = question.textContent;
bindSample(voice, $('#listen'), question, (playing, t) => {
  $('#listen').setAttribute('aria-label', (playing ? 'Stop' : 'Play') + ' Mitra’s Saturn answer');
  $('.time').textContent = playing ? format(t) : '0:08';
  const line = !playing ? prompt : t < 2.5 ? 'Saturn’s rings look solid from here…' :
    t < 5.7 ? 'but they’re made of countless pieces of ice.' : 'Some are as small as grains of sand.';
  if (question.textContent !== line) question.textContent = line;
});

// Cues use the timestamps of the two prerecorded explanations.
const cues = {
  en: [
    [0, 'O', 'That’s oxygen.'],
    [1.77, 'H', 'The two smaller ones are hydrogen.']
  ],
  hi: [
    [0, 'both', 'पानी के एक अणु में'],
    [1.55, 'H', 'दो हाइड्रोजन'],
    [2.65, 'O', 'और एक ऑक्सीजन परमाणु होते हैं।'],
    [5.2, 'angle', 'इनके बीच का कोण लगभग १०४.५ डिग्री है।']
  ]
};
let language = 'en';
const caption = $('.caption');
const startLesson = bindSample(lesson, $('#explain'), caption, (playing, t) => {
  const [, atom, line] = cues[language].findLast(([at]) => t >= at) ?? cues[language][0];
  const text = playing ? line : '';
  if (caption.textContent !== text) caption.textContent = text;
  $('.audio-title').textContent = playing ? 'Stop explanation' : 'Play explanation';
  water.highlight(playing ? atom : '');
});

function select(button) {
  for (const other of button.parentElement.querySelectorAll('button')) {
    other.setAttribute('aria-pressed', other === button);
  }
}
const examples = {
  cycle: 'Pick a stage, then test yourself in English or Hindi.',
  rainbow: 'Follow a light ray and expand each step to read more.',
  translate: 'Read both phrases together while Mitra speaks the translation.',
  motor: 'Rotate the model to see the shaft, rotor and stator.',
  trip: 'Open a stop for directions or follow the numbered route on the map.',
};
const chooser = $('#choose-example');
chooser.addEventListener('change', () => {
  const match = Array.from(all('[data-example]')).find(button => button.dataset.example === chooser.value);
  match?.click();
});
for (const button of all('[data-example]')) {
  chooser.add(new Option(button.textContent, button.dataset.example));
  button.addEventListener('click', () => {
    const id = button.dataset.example;
    if (button.getAttribute('aria-pressed') === 'true') return;
    select(button);
    chooser.value = id;
    for (const img of all('[data-shot]')) img.hidden = img.dataset.shot !== id;
    $('#answer figcaption').textContent = examples[id];
  });
}

for (const button of all('[data-tool]')) {
  button.addEventListener('click', () => {
    select(button);
    for (const preview of all('[data-tool-shot]')) {
      preview.hidden = preview.dataset.toolShot !== button.dataset.tool;
    }
  });
}

for (const button of all('[data-color]')) {
  const color = button.dataset.color;
  button.style.setProperty('--swatch', color);
  button.addEventListener('click', () => {
    select(button);
    water.color(color);
  });
}
$('#reset').addEventListener('click', water.reset);
for (const button of all('[data-lang]')) {
  button.addEventListener('click', () => {
    if (button.dataset.lang === language) return;
    const resume = !lesson.paused;
    select(button);
    language = button.dataset.lang;
    water.language(language);
    caption.lang = language;
    lesson.src = 'water-' + language + '.m4a';
    if (resume) startLesson();
  });
}

const chapters = [[0, 'Plan a trip'], [15, 'Edit in 3D'], [28, 'Run two tasks'], [39, 'Find a setting'], [51, 'Ask in Hindi']];
const jumps = chapters.map(([seconds, title]) => {
  const button = document.createElement('button');
  const stamp = document.createElement('small');
  stamp.textContent = format(seconds);
  button.dataset.start = seconds;
  button.append(stamp, ' ' + title);
  $('.chapters').append(button);
  return button;
});
function updateProgress() {
  const time = video.ended ? 0 : video.currentTime;
  jumps.forEach((button, i) => {
    const start = chapters[i][0];
    const end = chapters[i + 1]?.[0] ?? (video.duration || 72);
    if (start <= time && time < end) button.setAttribute('aria-current','time');
    else button.removeAttribute('aria-current');
    button.style.setProperty('--progress', Math.min(1, Math.max(0, (time - start) / (end - start))));
  });
}
video.addEventListener('timeupdate', updateProgress);
video.addEventListener('play', () => {
  silenceExcept(video);
  showCover(false);
});
video.addEventListener('ended', () => {
  const focused = document.activeElement === video;
  showCover(true);
  if (focused) cover.focus({preventScroll:true});
  updateProgress();
});
for (const button of all('[data-start]')) {
  button.addEventListener('click', () => {
    silenceExcept(video);
    showCover(false);
    video.scrollIntoView({block:'center'});
    if (!button.closest('.chapters')) video.focus({preventScroll:true});
    video.currentTime = Number(button.dataset.start);
    video.play().catch(() => video.focus({preventScroll:true}));
  });
}
updateProgress();

const menu = $('.menu');
const nav = $('#links');
function showMenu(open) {
  menu.setAttribute('aria-expanded', open);
  nav.classList.toggle('open', open);
}
menu.addEventListener('click', () => {
  showMenu(!nav.classList.contains('open'));
  if (nav.classList.contains('open')) nav.querySelector('a').focus({preventScroll:true});
});
document.addEventListener('click', e => {
  if (!menu.contains(e.target)) showMenu(false);
});
document.addEventListener('focusin', e => {
  if (!nav.contains(e.target) && e.target !== menu) showMenu(false);
});
document.addEventListener('keydown', e => {
  if (e.key !== 'Escape') return;
  if (nav.classList.contains('open')) {
    showMenu(false);
    menu.focus();
  }
  if (!voice.paused || !lesson.paused) silenceExcept();
});
for (const button of all('[data-download]')) {
  button.addEventListener('click', () => {
    silenceExcept();
    dialog.showModal();
  });
}
dialog.addEventListener('click', e => {
  if (e.target !== dialog) return;
  const r = dialog.getBoundingClientRect();
  if (e.clientX < r.left || e.clientX > r.right || e.clientY < r.top || e.clientY > r.bottom) dialog.close();
});

const hero = $('.hero');
const planet = $('.planet');
const observer = new IntersectionObserver(entries => {
  for (const entry of entries) {
    if (entry.target === hero) hero.classList.toggle('away', !entry.isIntersecting);
    else if (entry.isIntersecting) {
      entry.target.classList.add('reveal');
      observer.unobserve(entry.target);
    }
  }
});
observer.observe(hero);
all('[data-reveal]').forEach(el => observer.observe(el));

hero.addEventListener('pointermove', e => {
  if (reduced.matches || e.pointerType !== 'mouse') return;
  const x = e.clientX / innerWidth - .5;
  planet.style.setProperty('--px', x * 24 + 'px');
  planet.style.setProperty('--py', (e.clientY / innerHeight - .5) * 20 + 'px');
  planet.style.setProperty('--tilt', x * 4 + 'deg');
});
hero.addEventListener('pointerleave', () => planet.removeAttribute('style'));
window.addEventListener('scroll', () => {
  if (!reduced.matches && !hero.classList.contains('away')) {
    hero.style.setProperty('--drift', Math.min(12, scrollY * .025) + 'px');
  }
}, {passive:true});
reduced.addEventListener('change', () => {
  hero.style.removeProperty('--drift');
  planet.removeAttribute('style');
});
