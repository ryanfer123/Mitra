const $ = selector => document.querySelector(selector);
const video = $('video');
const audio = $('#voice');
const sample = $('#listen');
const question = $('.question');
const initial = question.textContent;
const access = $('#access');
const chapters = [[0, 'Plan a trip'], [15, 'Edit in 3D'], [28, 'Run two tasks'], [39, 'Find a setting'], [51, 'Ask in Hindi']];
const formatTime = seconds => Math.floor(seconds / 60) + ':' + String(Math.floor(seconds % 60)).padStart(2,'0');

[4,5,7,9,13,17,28,52,34,22,12,19,10,15,25,48,76,98,71,35,23,12,9,15,23,36,33,16,10,6,4,4].forEach((n,i) => {
  const bar = document.createElement('i');
  bar.style.setProperty('--size', n + '%');
  bar.style.setProperty('--delay', -(i * .37 % 1.7) + 's');
  $('.wave').append(bar);
});

function showSample(playing) {
  sample.setAttribute('aria-pressed', String(playing));
  sample.setAttribute('aria-label', (playing ? 'Stop' : 'Play') + ' Mitra’s Saturn answer');
  if (!playing) question.textContent = initial;
}
function stopVoice() {
  audio.pause();
  audio.currentTime = 0;
  showSample(false);
}
sample.addEventListener('click', async () => {
  if (!audio.paused) return stopVoice();
  video.pause();
  try {
    await audio.play();
    showSample(true);
  } catch {
    showSample(false);
    question.textContent = 'Tap to retry audio';
  }
});
audio.addEventListener('timeupdate', () => {
  if (!audio.paused) question.textContent = audio.currentTime < 2.5 ? 'Saturn’s rings look solid from here…' :
    audio.currentTime < 5.7 ? 'but they’re made of countless pieces of ice.' :
    'Some are as small as grains of sand.';
});
audio.addEventListener('ended', () => showSample(false));
document.addEventListener('keydown', e => {
  if (e.key === 'Escape' && !audio.paused) stopVoice();
});

const jumps = chapters.map(([seconds, title]) => {
  const b = document.createElement('button');
  const stamp = document.createElement('small');
  stamp.textContent = formatTime(seconds);
  b.dataset.start = seconds;
  b.append(stamp, title);
  $('.chapters').append(b);
  return b;
});
function update() {
  const i = chapters.findLastIndex(([start]) => start <= video.currentTime);
  jumps.forEach((b,j) => {
    if (j === i) b.setAttribute('aria-current','time');
    else b.removeAttribute('aria-current');
  });
  if (Number.isFinite(video.duration)) $('.duration').textContent = formatTime(Math.round(video.duration));
}
video.addEventListener('timeupdate',update);
video.addEventListener('loadedmetadata',update);
video.addEventListener('play', () => {
  stopVoice();
  $('.bigplay').hidden = true;
});
video.addEventListener('ended', () => { $('.bigplay').hidden = false; });
document.querySelectorAll('[data-start]').forEach(b => b.addEventListener('click', () => {
  if (access.open) access.close();
  video.scrollIntoView({block:'center'});
  video.focus({preventScroll:true});
  video.currentTime = Number(b.dataset.start);
  video.play().catch(() => { $('.bigplay').hidden = true; });
}));
document.querySelectorAll('[data-beta]').forEach(b => b.addEventListener('click', () => {
  stopVoice();
  video.pause();
  access.showModal();
}));
access.addEventListener('click', event => {
  if(event.target === access && !access.matches(':hover')) access.close();
});
update();
