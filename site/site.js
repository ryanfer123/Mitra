const $ = selector => document.querySelector(selector);
const all = selector => document.querySelectorAll(selector);
const reduced = matchMedia('(prefers-reduced-motion: reduce)');
const video = $('#demo video');
const film = $('#film');
const feature = $('#film video');
const voice = $('#voice');
const speechSamples = all('audio:not(#voice)');
const cover = $('.cover');
function showCover(show) {
  cover.hidden = !show;
  video.inert = show;
}
const dialog = $('#access');
const format = t => Math.floor(t / 60) + ':' + String(Math.floor(t % 60)).padStart(2, '0');

// One voice at a time. Leave the movie at its current position when interrupted.
function silenceExcept(active) {
  for (const media of [video, feature, voice, ...speechSamples]) {
    if (media === active || media.paused) continue;
    media.pause();
    if (media !== video && media !== feature) media.currentTime = 0;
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
  $('.time').textContent = playing ? format(t) : '0:08';
  const line = !playing ? prompt : t < 2.5 ? 'Saturn’s rings look solid from here…' :
    t < 5.7 ? 'but they’re made of countless pieces of ice.' : 'Some are as small as grains of sand.';
  if (question.textContent !== line) question.textContent = line;
});

// One recording keeps the reply within the same user gesture on mobile.
const exchange = $('#exchange');
const scene = $('.postcard-scene');
const phraseLabel = $('.phrase-label');
const phraseError = $('.phrase-error');
exchange.addEventListener('play', () => { phraseError.textContent = ''; });
bindSample(exchange, $('.hear-phrase'), phraseError, (playing, t) => {
  const speaker = !playing ? '' : t < 2 ? 'English' : 'Hindi';
  if (scene.dataset.speaker === speaker) return;
  scene.dataset.speaker = speaker;
  phraseLabel.textContent = speaker ? 'Playing ' + speaker : 'Hear the translation';
});

for (const button of all('[data-sample]')) {
  const audio = $('#audio-' + button.dataset.sample);
  audio.addEventListener('play', () => { $('.audio-error').textContent = ''; });
  bindSample(audio, button, $('.audio-error'), playing => {
    button.querySelector('.sr-only').textContent = playing ? 'Stop audio' : 'Play audio';
    if (button.dataset.sample === 'a') $('.hint').textContent = playing ? 'Playing Hindi' : 'Play to listen';
  });
}
const recall = $('.recall');
const translation = $('#translated');
const copyPhrase = $('.copy-phrase');
const feedback = $('.audio-error');
recall.addEventListener('click', () => {
  const shown = recall.getAttribute('aria-expanded') === 'true';
  recall.setAttribute('aria-expanded', String(!shown));
  recall.textContent = shown ? 'Reveal translation' : 'Hide translation';
  translation.setAttribute('aria-hidden', String(shown));
  $('.hint').setAttribute('aria-hidden', String(!shown));
  copyPhrase.disabled = shown;
  feedback.textContent = '';
  if (shown && getSelection()?.containsNode(translation, true)) getSelection().removeAllRanges();
});
async function copyText(element, button, report) {
  const text = element.textContent;
  try {
    await navigator.clipboard.writeText(text);
    if (!button.disabled && text === element.textContent) report(true);
  } catch {
    if (button.disabled || text !== element.textContent) return;
    const range = document.createRange();
    range.selectNodeContents(element);
    const selection = getSelection();
    selection.removeAllRanges();
    selection.addRange(range);
    report(false);
  }
}
copyPhrase.addEventListener('click', () => copyText(translation, copyPhrase, ok => {
  feedback.textContent = ok ? 'Hindi phrase copied' : 'Choose Copy to save the selected phrase.';
}));

function select(button) {
  for (const other of button.parentElement.querySelectorAll('button')) {
    other.setAttribute('aria-pressed', other === button);
  }
}
// Keep links to examples shareable. Only deliberate selections change the URL.
function saveChoice(key, value, initial) {
  const url = new URL(location.href);
  if (value === initial) url.searchParams.delete(key);
  else url.searchParams.set(key, value);
  if (location.href !== url.href) history.replaceState(history.state, '', url);
}
function bindChoice(key, render, travel) {
  const buttons = Array.from(all('[data-' + key + ']'));
  const initial = buttons[0].dataset[key];
  function show(button) {
    select(button);
    render(button.dataset[key]);
  }
  for (const button of buttons) {
    button.addEventListener('click', () => {
      show(button);
      saveChoice(key, button.dataset[key], initial);
      travel?.(buttons.indexOf(button));
    });
  }
  function restore() {
    const chosen = new URLSearchParams(location.search).get(key);
    show(buttons.find(button => button.dataset[key] === chosen) ?? buttons[0]);
  }
  restore();
  window.addEventListener('popstate', restore);
  return {buttons, show};
}

// Recorded Open-Meteo data and seven matching header captures from Mitra.
// Keep the example offline. Its values describe the sample, not current conditions.
function setupForecast() {
  const days = [
    {"day":"Today","high":29,"low":21,"label":"Mumbai, India, 27°C, Mainly clear, Feels like 28°, High 29°, Low 21°, Precip. 0%","temp":[24,24,23,23,23,22,22,21,22,25,27,28,29,29,29,28,27,26,25,25,25,24,24,24],"precip":[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"wind":[2,2,2,1,3,2,1,2,2,1,2,3,4,8,9,10,12,12,10,10,9,8,7,7]},
    {"day":"Sat","high":28,"low":22,"label":"Mumbai, India, Sat, 28°C, Cloudy, Low 22°, Precip. 0%","temp":[23,23,23,23,23,23,22,22,23,25,26,28,28,28,28,27,26,25,24,24,24,24,23,23],"precip":[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"wind":[6,5,7,8,8,8,8,8,10,10,11,10,11,14,16,16,17,16,16,16,15,13,11,10]},
    {"day":"Sun","high":28,"low":21,"label":"Mumbai, India, Sun, 28°C, Clear, Low 21°, Precip. 2%","temp":[23,22,22,22,22,22,22,21,22,24,26,27,28,28,27,27,26,25,24,24,24,24,23,23],"precip":[0,0,0,1,1,2,2,2,2,1,1,0,0,0,0,0,0,0,0,0,0,0,0,0],"wind":[9,10,9,9,11,11,11,11,9,10,12,15,16,18,19,19,18,17,16,13,11,11,12,13]},
    {"day":"Mon","high":29,"low":21,"label":"Mumbai, India, Mon, 29°C, Cloudy, Low 21°, Precip. 0%","temp":[23,22,22,22,22,21,21,21,21,23,25,27,28,29,28,28,27,25,24,24,23,23,23,22],"precip":[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"wind":[13,12,11,11,12,11,11,13,11,10,10,11,13,14,15,15,15,14,13,13,13,13,13,12]},
    {"day":"Tue","high":30,"low":20,"label":"Mumbai, India, Tue, 30°C, Clear, Low 20°, Precip. 0%","temp":[22,22,21,21,21,20,20,20,21,23,26,28,29,30,30,29,27,26,25,25,24,24,24,23],"precip":[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"wind":[12,11,10,9,9,8,8,7,7,7,7,7,8,10,12,12,12,12,12,13,13,12,9,8]},
    {"day":"Wed","high":32,"low":21,"label":"Mumbai, India, Wed, 32°C, Clear, Low 21°, Precip. 0%","temp":[23,23,22,22,22,22,22,22,23,25,29,31,32,32,31,30,29,28,27,26,25,25,25,25],"precip":[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"wind":[7,7,6,5,4,5,5,6,7,6,5,4,5,7,9,10,11,11,11,10,9,7,6,5]},
    {"day":"Thu","high":31,"low":22,"label":"Mumbai, India, Thu, 31°C, Clear, Low 22°, Precip. 0%","temp":[25,24,24,22,22,22,23,25,27,29,30,31,31,31,30,29,28,28,27,26,26,25,25,24],"precip":[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"wind":[4,4,4,4,5,5,4,4,3,3,3,4,4,6,7,8,10,10,10,10,9,8,7,7]}
  ];
  const units = {temp: '°C', precip: '%', wind: ' km/h'};
  const sky = $('.forecast-sky');
  const plot = $('.forecast-plot');
  const slider = plot.querySelector('input');
  const dayList = $('.forecast-days');
  let day = 0, metric = 'temp';
  let points;

  function readHour() {
    const i = slider.valueAsNumber;
    const value = days[day][metric][i];
    const label = String(i).padStart(2,'0') + ':00, ' + value + units[metric];
    plot.style.setProperty('--x', (100 * i / 23) + '%');
    plot.style.setProperty('--y', (100 * points[i] / 76) + '%');
    plot.querySelector('.reading').textContent = label;
    slider.setAttribute('aria-valuetext', label);
  }
  function draw() {
    const values = days[day][metric];
    const min = metric === 'temp' ? Math.min(...values) - 1 : 0;
    const max = metric === 'precip' ? 100 : Math.max(...values) + 1;
    points = values.map(v => 70 - 60 * (v - min) / (max - min));
    const coords = points.map((v,i) => i * 15 + ',' + v).join(' ');
    plot.querySelector('polyline').setAttribute('points', coords);
    plot.querySelector('polygon').setAttribute('points', '0,70 ' + coords + ' 345,70');
    slider.setAttribute('aria-label', days[day].day + ', ' + $('.forecast-metrics [aria-pressed=true]').textContent + ' by local hour');
    readHour();
  }
  slider.oninput = readHour;
  slider.onchange = () => saveChoice('hour', slider.value, slider.defaultValue);
  function restoreHour() {
    const hour = new URLSearchParams(location.search).get('hour');
    slider.value = /^(?:[0-9]|1[0-9]|2[0-3])$/.test(hour) ? hour : slider.defaultValue;
    if (points) readHour();
  }
  restoreHour();
  window.addEventListener('popstate', restoreHour);
  slider.onpointermove = e => {
    if (e.pointerType !== 'mouse' || e.buttons) return;
    const rect = slider.getBoundingClientRect();
    slider.value = Math.round((e.clientX - rect.left) / rect.width * 23);
    readHour();
  };
  days.forEach((entry, i) => {
    const button = document.createElement('button');
    button.type = 'button';
    button.dataset.day = entry.day.toLowerCase();
    button.setAttribute('aria-label', entry.day + ', high ' + entry.high + '°, low ' + entry.low + '°');
    button.textContent = entry.day;
    const high = document.createElement('strong');
    high.textContent = entry.high + '°';
    const low = document.createElement('span');
    low.textContent = entry.low + '°';
    button.append(high,low);
    dayList.append(button);
  });
  bindChoice('unit', value => {
    metric = value;
    draw();
  });
  bindChoice('day', value => {
    const index = days.findIndex(d => d.day.toLowerCase() === value);
    if (index === day) return;
    day = index;
    sky.src = 'mumbai-' + day + '.webp';
    sky.alt = days[day].label;
    draw();
  });
}
setupForecast();

// Mount the same bilingual quiz as the Mac app. Switching examples preserves progress.
const lessonLanguage = $('#lesson-language');
let currentLanguage;
async function showLesson() {
  const { showWaterCycle } = await import('./lesson.js');
  const language = new URLSearchParams(location.search).get('lesson') === 'hi' ? 'hi' : 'en';

  lessonLanguage.value = language;
  if (chooser.value === 'cycle') setRequest(language === 'hi' ? 'Show the water cycle in Hindi' : examples.cycle[0]);
  if (language === currentLanguage) return;
  showWaterCycle($('.lesson .study'), language);
  currentLanguage = language;
}
lessonLanguage.addEventListener('change', () => {
  saveChoice('lesson', lessonLanguage.value, 'en');
  showLesson();
});
const examples = {
  reader: ['Open Sample Reader and select Home.', 'Simulated window. Icon recognition runs on your Mac when you enable it in Cowork settings.'],
  cowork: ['Open Brave and search for monsoon in Mumbai, then open Dictionary and search for monsoon, then put them side by side.', 'This preview uses sample results. Review both searches before Mitra types on your Mac.'],
  workspace: ['Open VS Code and Clock side by side and start a 25-minute focus timer.', 'Interactive preview. In Mitra, follow up with “Swap sides” or “Replace the right app with Calculator.”'],
  weather: ['Show me the weather in Mumbai this week.', 'Sample forecast. Pick a day and compare the hourly chance of rain.'],
  trip: ['Plan two days in Mumbai. Show the stops on a map and group them by day.', 'Sample itinerary for the first day.'],
  reminder: ['Schedule a design review tomorrow at 3 pm and remind me 15 minutes before.', 'Sample schedule. Review both items in Mitra before adding them to Calendar and Reminders.'],
  spending: ['Chart monthly spending in rupees: Groceries 4800, Travel 2200, Meals out 1600', 'Sample chart. Replace the amounts with your own in Mitra.'],
  clock: ['Use my Mac to open Clock and show the stopwatch.', 'Browser preview. On Mac, the blue pointer marks the control Mitra selects when its position is available.'],
  cycle: ['Show the water cycle', 'Sample Mac lesson. Choose a stage, then test yourself in English or Hindi.'],
  rainbow: ['Explain visually how a rainbow forms. Show how light bends and reflects inside a raindrop.', 'Mac screenshot. Light separates into colours as it enters a raindrop.'],
  translate: ['Translate “Where is the nearest station?” into Hindi.', 'Mac screenshot. Mitra pairs the original question with its Hindi translation.'],
  motor: ['Draw a 3D electric motor', 'Mac screenshot. Ask a follow-up about how the rotor turns the shaft.'],
};
const chooser = $('#choose-example');
const moreExamples = $('.more-examples');
const requests = Array.from(all('[data-example]'));
const currentRequest = $('#example-prompt');
const copyRequest = $('.copy-request');
let clearCopy;
function setRequest(text) {
  currentRequest.textContent = text;
  copyRequest.textContent = 'Copy request';
  clearTimeout(clearCopy);
}
copyRequest.addEventListener('click', () => copyText(currentRequest, copyRequest, ok => {
  copyRequest.textContent = ok ? 'Copied' : 'Text selected';
  clearTimeout(clearCopy);
  clearCopy = setTimeout(() => { copyRequest.textContent = 'Copy request'; }, 2200);
}));
function expandRequests(expand) {
  moreExamples.setAttribute('aria-expanded', String(expand));
  const remaining = requests.slice(5).filter(button => button.getAttribute('aria-pressed') !== 'true').length;
  moreExamples.textContent = expand ? 'Show fewer examples' : 'Show ' + remaining + ' more examples';
  requests.slice(5).forEach(button => button.hidden = !expand && button.getAttribute('aria-pressed') !== 'true');
}
moreExamples.addEventListener('click', () => {
  const expand = moreExamples.getAttribute('aria-expanded') !== 'true';
  expandRequests(expand);
  if (expand) requests[5].focus();
});
chooser.addEventListener('change', () => {
  const match = requests.find(button => button.dataset.example === chooser.value);
  match?.click();
});
for (const button of all('[data-shift]')) {
  button.addEventListener('click', () => {
    const index = (chooser.selectedIndex + Number(button.dataset.shift) + requests.length) % requests.length;
    requests[index].click();
  });
}
for (const button of requests) chooser.add(new Option(button.dataset.short, button.dataset.example));
const explainSpending = $('.spending-language');
explainSpending.addEventListener('click', () => {
  const open = $('#spending-hindi').hidden;
  $('#spending-hindi').hidden = !open;
  explainSpending.setAttribute('aria-expanded', String(open));
  explainSpending.textContent = open ? 'Show chart request' : 'Explain the largest expense in Hindi';
  // The chart stays on the Mac. Include the figures in this separate question.
  setRequest(open ? 'Groceries ₹4800, travel ₹2200, meals out ₹1600. Explain my top expense in Hindi.' : examples.spending[0]);
  $('#example-note').textContent = open ? 'Sample follow-up. Mitra sends the amounts to Sarvam if you use it for this question.' : examples.spending[1];
});

// A browser-only preview. It cannot open Clock or run a command on the visitor’s Mac.
const elapsed = $('.elapsed');
const timerToggle = $('.timer-toggle');
const timerReset = $('.timer-reset');
let timer, started, accumulated = 0;
function renderStopwatch() {
  const ticks = Math.floor((accumulated + (timer ? performance.now() - started : 0)) / 100);
  const twoDigits = n => String(n).padStart(2, '0');
  elapsed.textContent = twoDigits(Math.floor(ticks / 600)) + ':' + twoDigits(Math.floor(ticks / 10) % 60) + '.' + ticks % 10;
}
function stopTimer() {
  if (!timer) return;
  accumulated += performance.now() - started;
  clearInterval(timer);
  timer = undefined;
  timerToggle.textContent = 'Resume';
  renderStopwatch();
}
timerToggle.addEventListener('click', () => {
  if (timer) return stopTimer();
  started = performance.now();
  timer = setInterval(renderStopwatch, 100);
  timerToggle.textContent = 'Pause';
  timerReset.disabled = false;
});
timerReset.addEventListener('click', () => {
  stopTimer();
  accumulated = 0;
  timerToggle.textContent = 'Start';
  timerToggle.focus({preventScroll:true});
  timerReset.disabled = true;
  renderStopwatch();
});

const pairDemo = $('.workspace-demo');
const swapApps = $('#swap-apps');
const focusClock = $('.focus-time time');
const focusToggle = $('#focus-toggle');
const focusEnd = $('#focus-end');
const duration = 25 * 60 * 1000;
let focusDemo, focusDeadline, focusRemaining;
function stopFocusDemo() {
  clearInterval(focusDemo);
  focusDemo = undefined;
}
function drawFocus() {
  const seconds = Math.ceil(focusRemaining / 1000);
  focusClock.textContent = Math.floor(seconds / 60) + ':' + String(seconds % 60).padStart(2, '0');
  focusClock.dateTime = 'PT' + seconds + 'S';
  focusToggle.textContent = !seconds ? 'Restart' : focusDemo ? 'Pause' : 'Resume';
  focusEnd.disabled = !seconds;
}
function tickFocus() {
  focusRemaining = Math.max(0, focusDeadline - performance.now());
  if (!focusRemaining) stopFocusDemo();
  drawFocus();
}
function startFocusDemo(ms = duration) {
  stopFocusDemo();
  focusDeadline = performance.now() + ms;
  focusDemo = setInterval(tickFocus, 500);
  tickFocus();
}
focusToggle.addEventListener('click', () => {
  if (!focusDemo) return startFocusDemo(focusRemaining || duration);
  stopFocusDemo();
  tickFocus();
});
focusEnd.addEventListener('click', () => {
  stopFocusDemo();
  focusRemaining = 0;
  drawFocus();
  focusToggle.focus({preventScroll:true});
});
function arrangeDemo(swapped) {
  pairDemo.classList.toggle('swapped', swapped);
  $('#pair-position').textContent = swapped ? 'Clock on the left, VS Code on the right.' : 'VS Code on the left, Clock on the right.';
}
swapApps.addEventListener('click', () => {
  const swapped = !pairDemo.classList.contains('swapped');
  arrangeDemo(swapped);
  setRequest('Swap sides');
  $('#example-note').textContent = 'Try “Replace the right app with Calculator” in Mitra.';
});
// This preview uses only the two sample strings in the page. It never runs a
// command or sends the visitor's text to a search engine.
const cowork = $('.cowork-demo');
const playCowork = $('#play-cowork');
const coworkStatus = cowork.querySelector('[role=status]');
const previewFields = Array.from(cowork.querySelectorAll('.search-preview'), field => ({
  field, query: field.textContent, result: field.nextElementSibling
}));
let previewTimer;
function restoreCowork(finished = false) {
  clearTimeout(previewTimer);
  delete cowork.dataset.step;
  delete cowork.dataset.submit;
  for (const {field, query, result} of previewFields) {
    field.textContent = query;
    field.classList.remove('typing');
    result.classList.remove('pending');
  }
  coworkStatus.textContent = finished ? 'Windows side by side' : 'Cowork preview';
  playCowork.textContent = finished ? 'Replay preview' : 'Play preview';
}
function playSearch(index) {
  const {field, result, query} = previewFields[index];
  cowork.dataset.step = index ? 'lookup' : 'web';
  coworkStatus.textContent = index ? 'Searching Dictionary' : 'Searching in Brave';
  let length = 0;
  function typeLetter() {
    field.classList.add('typing');
    length = reduced.matches ? query.length : length + 1;
    field.textContent = query.slice(0, length);
    if (length < query.length) {
      previewTimer = setTimeout(typeLetter, 58);
      return;
    }
    function revealResult() {
      delete cowork.dataset.submit;
      result.classList.remove('pending');
      previewTimer = setTimeout(() => index ? restoreCowork(true) : playSearch(1), 650);
    }
    previewTimer = setTimeout(() => {
      field.classList.remove('typing');
      if (index) return revealResult();
      cowork.dataset.submit = 'move';
      previewTimer = setTimeout(() => {
        cowork.dataset.submit = 'press';
        previewTimer = setTimeout(revealResult, 230);
      }, reduced.matches ? 0 : 360);
    }, 240);
  }
  previewTimer = setTimeout(typeLetter, reduced.matches ? 0 : 340);
}
playCowork.addEventListener('click', () => {
  if (cowork.dataset.step) return restoreCowork();
  for (const {field, result} of previewFields) {
    field.textContent = '';
    result.classList.add('pending');
  }
  playCowork.textContent = 'Stop preview';
  playSearch(0);
});
const reader = $('.reader-demo');
const readerButton = $('#reader-select');
const sections = Array.from(reader.querySelectorAll('[data-section]'));
const readerActions = {
  home: ['Home', examples.reader[0], 'files'],
  files: ['Files', 'Open Sample Reader and click the folder icon.', 'queue'],
  queue: ['Reading Queue', 'Open Sample Reader and select the Reading Queue tab on the right.', 'library'],
  library: ['Library', 'Open Sample Reader and select Library.', 'home']
};
function showReader(section) {
  const [label, , next] = readerActions[section];
  for (const button of sections) {
    button.setAttribute('aria-pressed', String(button.dataset.section === section));
  }
  reader.dataset.current = section;
  reader.querySelector('.reader-result').textContent = label + ' is selected';
  readerButton.textContent = 'Select ' + readerActions[next][0];
  readerButton.dataset.next = next;
  setRequest(readerActions[next][1]);
}
for (const button of sections) {
  button.addEventListener('click', () => showReader(button.dataset.section));
}
readerButton.addEventListener('click', () => showReader(readerButton.dataset.next));
bindChoice('example', id => {
  if (id === 'reader') showReader('library');
  copyRequest.hidden = id === 'reader';
  stopFocusDemo();
  restoreCowork();
  if (id === 'workspace') {
    arrangeDemo(false);
    startFocusDemo();
  }
  chooser.value = id;
  expandRequests(moreExamples.getAttribute('aria-expanded') === 'true');
  if (id !== 'clock') stopTimer();
  if (!$('#spending-hindi').hidden) explainSpending.click();
  setRequest(examples[id][0]);
  if (id === 'cycle') showLesson().catch(() => {
    if (chooser.value === 'cycle') $('#example-note').textContent = 'The lesson could not load. Reload the page to try again.';
  });
  for (const shot of all('[data-shot]')) shot.hidden = shot.dataset.shot !== id;
  $('#example-note').textContent = examples[id][1];
});
// Scroll-led stories. The section grows and its scene stays pinned while the reader
// rides from stop to stop. The buttons still work, and jump to their stop.
function tellStory(section, key, render, move) {
  let on = false, frame, pos, goal, locked, previous;
  const live = section.querySelector('[aria-live]');
  const {buttons, show} = bindChoice(key, render, index => { if (on) ride(index); });
  const last = buttons.length - 1;
  const shared = buttons.findIndex(button => button.getAttribute('aria-pressed') === 'true');
  const clamp = n => Math.min(1, Math.max(0, n));
  const chosen = () => buttons.findIndex(button => button.getAttribute('aria-pressed') === 'true');
  function track() {
    const box = section.getBoundingClientRect();
    return {top: box.top + scrollY, length: box.height - innerHeight};
  }
  function ride(index, behavior) {
    const {top, length} = track();
    locked = index;
    // Land after the last step has appeared and before the train departs.
    const target = Math.round(top + length * (index + .58) / buttons.length);
    if (Math.abs(scrollY - target) < 2) locked = undefined;
    scrollTo({top: target, behavior});
  }
  function step(now) {
    // Ease by elapsed time, so the ride feels the same at 60 and 120 Hz.
    const elapsed = Math.min(100, now - (previous ?? now - 16));
    previous = now;
    frame = undefined;
    pos += (goal - pos) * (1 - Math.exp(-elapsed / 75));
    if (Math.abs(goal - pos) < .002) pos = goal;
    move(pos, buttons.length, goal);
    if (pos !== goal) frame = requestAnimationFrame(step);
    else previous = undefined;
  }
  function update() {
    if (!on) return;
    const {top, length} = track();
    goal = clamp((scrollY - top) / length) * buttons.length;
    pos ??= goal;
    const index = Math.min(last, Math.floor(goal + .16));
    if (locked === undefined && index !== chosen()) show(buttons[index]);
    frame ??= requestAnimationFrame(step);
  }
  function fit() {
    section.classList.add('scrolls');
    const scene = section.querySelector('.pin > .wrap');
    const fits = !reduced.matches && scene.offsetHeight <= innerHeight - 8;
    section.classList.toggle('scrolls', fits);
    if (fits === on) return;
    on = fits;
    if (on) live.removeAttribute('aria-live');
    else {
      live.setAttribute('aria-live', 'polite');
      cancelAnimationFrame(frame);
      frame = pos = previous = undefined;
      move();
    }
  }
  const unlock = () => { if (locked !== undefined) { locked = undefined; update(); } };
  addEventListener('scroll', update, {passive: true});
  addEventListener('scrollend', unlock);
  for (const name of ['wheel', 'touchstart', 'keydown']) addEventListener(name, unlock, {passive: true});
  let width = innerWidth, height = innerHeight;
  addEventListener('resize', () => {
    // A phone's address bar changes the height slightly while scrolling.
    if (innerWidth !== width || Math.abs(innerHeight - height) > 120) {
      ({innerWidth: width, innerHeight: height} = window);
      fit();
    }
    update();
  });
  reduced.addEventListener('change', () => { fit(); update(); });
  function begin() {
    fit();
    // A shared link such as ?service=voice#integrations opens at its stop.
    if (on && shared > 0 && location.hash === '#' + section.id) {
      show(buttons[shared]);
      ride(shared, 'instant');
    }
    update();
  }
  fit();
  if (document.readyState === 'complete') begin();
  else addEventListener('load', begin);
}
const smooth = t => t * t * (3 - 2 * t);
const ticket = $('.ticket');
tellStory($('#how'), 'route', id => {
  for (const article of all('.ticket article')) article.hidden = article.id !== 'route-' + id;
}, (pos, count, goal) => {
  if (pos === undefined) {
    delete ticket.dataset.lit;
    return;
  }
  // The panel turns over just before each whole number, so count its beat from there.
  const beat = Math.min(1, ((goal + .16) % 1) / .84);
  const ended = goal + .16 >= count;
  const lit = String(ended || beat > .52 ? 3 : beat > .26 ? 2 : 1);
  if (ticket.dataset.lit !== lit) ticket.dataset.lit = lit;
  $('#how').style.setProperty('--beat', ended ? 1 : beat);
  $('#how').style.setProperty('--ride', pos / count);
});
const line = $('.connections');
tellStory($('#integrations'), 'service', id => {
  for (const panel of all('.stops article')) panel.hidden = panel.id !== 'stop-' + id;
  all('.scenery img').forEach((image, i) => {
    image.setAttribute('aria-hidden', String($('.line-map').children[i].dataset.service !== id));
  });
}, pos => {
  if (pos === undefined) return line.style.removeProperty('--pos');
  // Wait at each stop, then pull away over the last third of the stretch.
  const stop = Math.min(3, Math.floor(pos));
  const leaving = stop === 3 ? 0 : smooth(Math.max(0, (pos - stop - .66) / .34));
  line.style.setProperty('--pos', stop + leaving);
});

// Fetch all four scenes before the train reaches the window, not one stop at a time.
if ('IntersectionObserver' in window) {
  new IntersectionObserver(([entry], observer) => {
    if (!entry.isIntersecting) return;
    observer.disconnect();
    for (const image of all('.scenery img')) image.loading = 'eager';
  }, {rootMargin: '150% 0px'}).observe($('#integrations'));
}

// Depth in the paper scene. Layers lean towards the pointer, and the train
// pulls out as the reader leaves the hero.
const postcard = $('.postcard');
let lean = {x: 0, y: 0, go: 0}, aim = {x: 0, y: 0, go: 0}, leaning;
function drawLean() {
  leaning = undefined;
  let moving = false;
  for (const [key, name] of [['x', '--mx'], ['y', '--my'], ['go', '--go']]) {
    lean[key] += (aim[key] - lean[key]) * .11;
    if (Math.abs(aim[key] - lean[key]) < .001) lean[key] = aim[key];
    else moving = true;
    postcard.style.setProperty(name, lean[key].toFixed(4));
  }
  if (moving) leaning = requestAnimationFrame(drawLean);
}
function setLean(next) {
  if (reduced.matches) next = {x: 0, y: 0, go: 0};
  Object.assign(aim, next);
  leaning ??= requestAnimationFrame(drawLean);
}
$('.hero').addEventListener('pointermove', event => {
  if (event.pointerType === 'mouse') setLean({x: event.clientX / innerWidth * 2 - 1, y: event.clientY / innerHeight * 2 - 1});
});
$('.hero').addEventListener('pointerleave', () => setLean({x: 0, y: 0}));
addEventListener('scroll', () => {
  const box = postcard.getBoundingClientRect();
  if (box.bottom < 0) return;
  // Start once the scene begins to leave through the top of the screen.
  const go = Math.min(1, Math.max(0, (60 - box.top) / (box.height * .72)));
  setLean({go: go * go});
}, {passive: true});
if ('IntersectionObserver' in window) {
  new IntersectionObserver(([entry]) => scene.classList.toggle('resting', !entry.isIntersecting)).observe(postcard);
}

bindChoice('tool', id => {
  for (const preview of all('[data-tool-shot]')) preview.hidden = preview.dataset.toolShot !== id;
});

const chapters = [
  [0, 'Design review', 'start'],
  [17.95, 'Cowork', 'cowork'],
  [26.2, 'Focus timer', 'timer'],
  [31.9, 'Calendar', 'calendar'],
  [40.8, 'Dictation', 'dictation']
];
const jumps = chapters.map(([seconds, title, id]) => {
  const button = document.createElement('button');
  const stamp = document.createElement('small');
  stamp.textContent = format(Math.round(seconds));
  button.dataset.start = seconds;
  button.dataset.chapter = id;
  button.append(stamp, ' ' + title);
  $('.chapters').append(button);
  return button;
});
function updateProgress() {
  const time = video.ended ? 0 : video.currentTime;
  jumps.forEach((button, i) => {
    const start = chapters[i][0];
    const end = chapters[i + 1]?.[0] ?? (video.duration || Infinity);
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
  saveChoice('chapter', '', '');
  showCover(true);
  if (focused) cover.focus({preventScroll:true});
  updateProgress();
});
for (const button of all('[data-start]')) {
  button.addEventListener('click', () => {
    silenceExcept(video);
    showCover(false);
    const url = new URL(location.href);
    url.hash = 'demo';
    if (button.dataset.chapter) url.searchParams.set('chapter', button.dataset.chapter);
    else url.searchParams.delete('chapter');
    history.replaceState(history.state, '', url);
    video.scrollIntoView({block:'center'});
    if (!button.closest('.chapters')) video.focus({preventScroll:true});
    video.currentTime = Number(button.dataset.start);
    video.play().catch(() => video.focus({preventScroll:true}));
  });
}
// A shared chapter opens paused. Only an explicit play action should make sound.
function restoreChapter() {
  const id = new URLSearchParams(location.search).get('chapter');
  const chapter = jumps.find(button => button.dataset.chapter === id);
  if (!chapter || location.hash !== '#demo') return;
  showCover(false);
  video.preload = 'metadata';
  video.currentTime = Number(chapter.dataset.start);
}
restoreChapter();
window.addEventListener('popstate', restoreChapter);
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
  silenceExcept();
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


for (const button of all('[data-film]')) {
  button.addEventListener('click', () => {
    silenceExcept(feature);
    film.showModal();
    if (button.dataset.film || feature.ended) {
      feature.currentTime = Number(button.dataset.film);
      syncFilmChapter();
    }
    feature.play().catch(() => feature.focus());
  });
}
const filmChapters = Array.from(film.querySelectorAll('[data-seek]'));
function syncFilmChapter() {
  const active = filmChapters.filter(button => Number(button.dataset.seek) <= feature.currentTime).pop();
  for (const button of filmChapters) {
    if (button === active) button.setAttribute('aria-current', 'time');
    else button.removeAttribute('aria-current');
  }
}
for (const button of filmChapters) {
  button.addEventListener('click', () => {
    feature.currentTime = Number(button.dataset.seek);
    syncFilmChapter();
    feature.play().catch(() => feature.focus());
  });
}
feature.addEventListener('timeupdate', syncFilmChapter);
feature.addEventListener('play', () => silenceExcept(feature));
film.addEventListener('close', () => feature.pause());
film.querySelector('a[href="#languages"]').addEventListener('click', () => film.close());
film.addEventListener('click', event => {
  if (event.target !== film) return;
  const {left, right, top, bottom} = film.getBoundingClientRect();
  if (event.clientX < left || event.clientX > right || event.clientY < top || event.clientY > bottom) film.close();
});
const sample = $('.orbits');
const planet = $('.planet');
sample.addEventListener('pointermove', e => {
  if (reduced.matches || e.pointerType !== 'mouse') return;
  const x = e.clientX / innerWidth - .5;
  planet.style.setProperty('--px', x * 24 + 'px');
  planet.style.setProperty('--tilt', x * 4 + 'deg');
});
sample.addEventListener('pointerleave', () => planet.removeAttribute('style'));
reduced.addEventListener('change', () => planet.removeAttribute('style'));

// A visual guide only. Leave keyboard shortcuts to the Mac and the browser.
const keyRows = [
  ['esc', ...Array.from({length:12}, (_, i) => 'F' + (i + 1)), '◉'],
  [...'`1234567890-=', '⌫'],
  ['Tab', ...'QWERTYUIOP[]', '\\'],
  ['⇪', ..."ASDFGHJKL;'", '↩'],
  ['⇧', ...'ZXCVBNM,./', '⇧'],
  ['fn', '⌃', '⌥', '⌘', 'Space', '⌘', '⌥', '←', '↕', '→']
];
const keyboard = $('.keyboard');
for (const keys of keyRows) {
  const row = document.createElement('div');
  for (const key of keys) {
    const cap = document.createElement('span');
    cap.textContent = key;
    if (['⌫','Tab','⇪','↩','⇧','⌘','Space'].includes(key)) cap.dataset.wide = key;
    row.append(cap);
  }
  keyboard.append(row);
}

const shortcuts = all('[data-keys]');
const tips = all('#key-tip p');
function previewShortcut(button, index) {
  select(button);
  const keys = button.dataset.keys.split(' ');
  for (const cap of keyboard.querySelectorAll('span')) {
    // Show one combination, even when a modifier appears on both sides.
    const match = keys.indexOf(cap.textContent);
    cap.classList.toggle('pressed', match !== -1);
    if (match !== -1) keys.splice(match, 1);
  }
  tips.forEach((tip, i) => tip.hidden = i !== index);
}
shortcuts.forEach((button, i) => button.addEventListener('click', () => previewShortcut(button, i)));
previewShortcut(shortcuts[0], 0);

// Play each entrance once. The content stays visible without JS or an observer.
if (!reduced.matches && 'IntersectionObserver' in window) {
  const entrances = new IntersectionObserver(entries => {
    for (const {target, isIntersecting} of entries) {
      if (!isIntersecting) continue;
      entrances.unobserve(target);
      if (!reduced.matches && !target.matches(':focus-within')) target.classList.add('arrived');
    }
  });
  for (const part of all('#answer, .tour .screen, .ticket, .conversation, .orbits .sample, #tool-preview, .keyboard')) {
    entrances.observe(part);
  }
}
