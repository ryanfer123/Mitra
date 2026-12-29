// Generated from the Mac helper by node script/sync-clock.mjs.
const zones = {
  "Asia/Kolkata": ["Mumbai","Delhi","New Delhi","Kolkata","Chennai","Hyderabad","Bengaluru","Bangalore","Pune","Ahmedabad","Jaipur","Kochi","Goa","Lucknow","Vellore","India"],
  "Asia/Kathmandu":["Kathmandu","Nepal"], "Asia/Dhaka":["Dhaka"], "Asia/Karachi":["Karachi","Lahore"],
  "Asia/Colombo":["Colombo"],"Asia/Dubai":["Dubai","Abu Dhabi"],"Asia/Singapore":["Singapore"],
  "Asia/Hong_Kong":["Hong Kong"],"Asia/Shanghai":["Beijing","Shanghai"],"Asia/Tokyo":["Tokyo","Japan"],
  "Asia/Bangkok":["Bangkok"],"Asia/Seoul":["Seoul"],"Asia/Manila":["Manila"],"Asia/Jakarta":["Jakarta"],
  "Asia/Kuala_Lumpur":["Kuala Lumpur"], "Asia/Riyadh":["Riyadh"], "Asia/Qatar":["Doha"],
  "Europe/London":["London","Edinburgh"],"Europe/Dublin":["Dublin"],"Europe/Paris":["Paris"],
  "Europe/Berlin":["Berlin","Munich"],"Europe/Rome":["Rome","Milan"],"Europe/Amsterdam":["Amsterdam"],
  "Europe/Madrid":["Madrid","Barcelona"],"Europe/Zurich":["Zurich"],"Europe/Lisbon":["Lisbon"],
  "Europe/Stockholm":["Stockholm"],"Europe/Istanbul":["Istanbul"],"Europe/Moscow":["Moscow"],
  "America/New_York":["New York","New York City","NYC","Boston","Washington DC","Miami"],
  "America/Chicago":["Chicago","Dallas","Austin"],"America/Denver":["Denver"],"America/Phoenix":["Phoenix"],
  "America/Los_Angeles":["Los Angeles","Seattle","San Francisco","San Jose","LA","SF","California"],
  "America/Toronto":["Toronto","Ottawa","Montreal"],"America/Vancouver":["Vancouver"],
  "America/Sao_Paulo":["São Paulo","Sao Paulo"],"America/Mexico_City":["Mexico City"],
  "Australia/Sydney":["Sydney"],"Australia/Melbourne":["Melbourne"],"Australia/Perth":["Perth"],
  "Australia/Brisbane":["Brisbane"],"Pacific/Auckland":["Auckland"],"Pacific/Honolulu":["Honolulu"],
  "Africa/Cairo":["Cairo"],"Africa/Nairobi":["Nairobi"],"Africa/Lagos":["Lagos"],
  "Africa/Johannesburg":["Johannesburg","Cape Town"],"UTC":["UTC","GMT"],
};

const defaults = ['Mumbai', 'London', 'New York'];
const places = new Map();
for (const [zone, names] of Object.entries(zones)) {
  // Skip time zones this browser's Intl data doesn't support.
  try {
    const time = new Intl.DateTimeFormat('en-GB', {timeZone: zone, hour: '2-digit', minute: '2-digit', hourCycle: 'h23'});
    const date = new Intl.DateTimeFormat('en-GB', {timeZone: zone, weekday: 'short', day: 'numeric', month: 'short'});
    for (const name of names) places.set(name, {time, date});
  } catch {}
}

// Phase icons. The dial turns dark from 6 pm to 6 am, local time.
const sun = 'M12 7a5 5 0 1 0 0 10 5 5 0 0 0 0-10Zm-1-6h2v3h-2Zm0 19h2v3h-2ZM1 11h3v2H1Zm19 0h3v2h-3ZM3.5 4.9l1.4-1.4L7 5.6 5.6 7ZM17 18.4l1.4-1.4 2.1 2.1-1.4 1.4ZM3.5 19.1 5.6 17 7 18.4l-2.1 2.1ZM17 5.6l2.1-2.1 1.4 1.4L18.4 7Z';
const moon = 'M20.5 14.6A9 9 0 0 1 9.4 3.5a9 9 0 1 0 11.1 11.1Z';

const slot = document.getElementById('practice-slot');
if (slot && defaults.every(name => places.has(name))) setupClock(slot);

function setupClock(container) {
  container.innerHTML = `
    <section id="practice" class="wrap" aria-labelledby="practice-title">
      <div class="clock-intro">
        <h2 id="practice-title">Compare time zones</h2>
        <p>Try “Compare times in Mumbai, London and New York.” Change the cities and move the slider to plan a call.</p>
        <p class="note clock-key"><span>Light dial: day, 6 am to 6 pm</span><span>Dark dial: night</span></p>
        <p class="note">This clock runs locally in your browser.</p>
      </div>
      <div>
        <div class="clock-places"></div>
        <div class="clock-controls">
          <span class="clock-delta" aria-hidden="true"></span>
          <input type="range" min="-48" max="48" step="1" value="0" aria-label="Compare times in 15-minute steps">
          <button type="button" title="Return to current time">Now</button>
        </div>
        <div class="clock-origin note"></div>
      </div>
    </section>`;
  const slider = container.querySelector('input');
  const reset = container.querySelector('button');
  const delta = container.querySelector('.clock-delta');
  const names = [...places.keys()].sort((a, b) => a.localeCompare(b, 'en'));
  const rows = defaults.map((_, index) => {
    const row = document.createElement('div');
    row.className = 'clock-place';
    row.innerHTML = `
      <select aria-label="Place ${index + 1}"></select>
      <svg viewBox="0 0 100 100" aria-hidden="true">
        <circle cx="50" cy="50" r="49" fill="var(--dial)"/>
        <g stroke="currentColor" stroke-linecap="round">
          ${Array.from({length:12}, (_,i) => `<path transform="rotate(${i*30} 50 50)" stroke-width="2" d="M50 8v${i%3?3:6}"/>`).join('')}
          <path class="hours" stroke-width="5" d="M50 50V26"/>
          <path class="minutes" stroke-width="3" d="M50 50V15"/>
        </g>
        <circle cx="50" cy="50" r="3" fill="currentColor"/>
      </svg>
      <div class="clock-city" aria-hidden="true"></div>
      <time></time>
      <div class="clock-day">
        <svg class="phase" viewBox="0 0 24 24" aria-hidden="true"><path fill="currentColor"/></svg>
        <span class="clock-phase"></span><span class="clock-date"></span>
      </div>`;
    const select = row.querySelector('select');
    for (const name of names) select.add(new Option(name, name));
    select.addEventListener('change', () => { updatePlaces(); save(); });
    container.querySelector('.clock-places').append(row);
    return {row, select, city: row.querySelector('.clock-city'), time: row.querySelector('time'),
      date: row.querySelector('.clock-date'), phase: row.querySelector('.clock-phase'), sky: row.querySelector('.phase path'), hours: row.querySelector('.hours'), minutes: row.querySelector('.minutes')};
  });
  let base, timer, pinned;
  const origin = container.querySelector('.clock-origin');

  function updatePlaces() {
    const selected = rows.map(({select}) => select.value);
    for (const {city, select} of rows) {
      city.textContent = select.value;
      for (const opt of select.options) opt.disabled = !opt.selected && selected.includes(opt.value);
    }
    paint();
  }

  // Same behaviour as panel/src/clock.ts. Freeze the base time during a
  // comparison. Sampling the clock again on zero avoids gradual drift.
  function paint() {
    clearTimeout(timer);
    const offset = slider.valueAsNumber * 15;
    if (!offset && !pinned) {
      base = Date.now();
      timer = setTimeout(paint, 60020 - base % 60000);
    }
    const date = new Date(base + offset * 60000);
    const hours = Math.floor(Math.abs(offset) / 60);
    const minutes = Math.abs(offset) % 60;
    delta.textContent = (offset < 0 ? '−' : offset ? '+' : '') + hours + ':' + String(minutes).padStart(2, '0');
    const duration = [hours && hours + (hours === 1 ? ' hour' : ' hours'), minutes && minutes + ' minutes'].filter(Boolean).join(' ');
    origin.textContent = pinned ? 'Saved comparison from ' + new Date(base).toLocaleString('en-GB', {dateStyle:'medium',timeStyle:'short'}) + ' local time' : '';
    const summary = [origin.textContent, offset ? duration + (offset < 0 ? ' earlier' : ' later') : pinned ? 'Original time' : 'Now'].filter(Boolean);
    for (const item of rows) {
      const name = item.select.value;
      const format = places.get(name);
      item.time.textContent = format.time.format(date);
      item.time.dateTime = date.toISOString();
      item.date.textContent = format.date.format(date);
      const [h, m] = item.time.textContent.split(':').map(Number);
      const night = h < 6 || h >= 18;
      item.row.classList.toggle('night', night);
      item.phase.textContent = night ? 'Night' : 'Day';
      item.sky.setAttribute('d', night ? moon : sun);
      item.hours.setAttribute('transform', `rotate(${h * 30 + m / 2} 50 50)`);
      item.minutes.setAttribute('transform', `rotate(${m * 6} 50 50)`);
      summary.push(name, item.time.textContent, item.phase.textContent, item.date.textContent);
    }
    slider.setAttribute('aria-valuetext', summary.join(', '));
    reset.disabled = !offset && !pinned;
  }

  function save() {
    const url = new URL(location.href);
    const cities = rows.map(({select}) => select.value).join(',');
    if (cities === defaults.join(',')) url.searchParams.delete('cities');
    else url.searchParams.set('cities', cities);
    if (slider.valueAsNumber || pinned) {
      url.searchParams.set('offset', slider.value);
      url.searchParams.set('at', String(Math.floor(base / 60000)));
    } else {
      url.searchParams.delete('offset');
      url.searchParams.delete('at');
    }
    if (url.href !== location.href) history.replaceState(history.state, '', url);
  }

  function restore() {
    const params = new URLSearchParams(location.search);
    const cities = (params.get('cities') || '').split(',');
    const valid = cities.length === rows.length && new Set(cities).size === rows.length && cities.every(name => places.has(name));
    rows.forEach(({select}, i) => { select.value = valid ? cities[i] : defaults[i]; });
    const offset = Number(params.get('offset'));
    const at = Number(params.get('at'));
    base = Number.isInteger(at) && at > 0 && at < 1e8 ? at * 60000 : Date.now();
    slider.value = Number.isInteger(offset) && Math.abs(offset) <= 48 ? String(offset) : '0';
    pinned = params.has('offset') && Number.isInteger(offset) && Math.abs(offset) <= 48 && Math.abs(Date.now() - base) >= 60000;
    updatePlaces();
  }
  slider.addEventListener('input', paint);
  slider.addEventListener('change', save);
  reset.addEventListener('click', () => {
    pinned = false;
    slider.value = '0';
    paint();
    save();
    slider.focus({preventScroll: true});
  });
  window.addEventListener('popstate', restore);
  window.addEventListener('pageshow', event => { if (event.persisted) restore(); });
  restore();
}
