// Small illustrated vignettes. Only locally authored SVG paths enter the markup.
// Conditions and times select scenes, never URLs, markup or SVG attributes.
let serial = 0;
function art(view: string, body: string): SVGSVGElement {
  const source = '<svg xmlns="http://www.w3.org/2000/svg" aria-hidden="true" viewBox="' + view +
    '" preserveAspectRatio="xMidYMid slice">' + body.replaceAll("SKY_ID", "sky" + ++serial) + '</svg>';
  const svg = new DOMParser().parseFromString(source, "image/svg+xml").documentElement;
  return document.importNode(svg, true) as unknown as SVGSVGElement;
}

const skies = {
  clear:["#1775bd","#ffebbe","#76acaa","#387a74","#0e4443"],
  cloud:["#557691","#d7e5ea","#89a3ae","#537787","#214459"],
  rain:["#3c587a","#bdd5d5","#678b9b","#3a6676","#153949"],
  night:["#111a41","#786fa9","#545482","#313353","#131d37"],
  snow:["#60799f","#e6faff","#c1d9ea","#809fbd","#244066"],
  sunset:["#805c93","#ffb675","#c27972","#854b65","#412c50"],
} as const;

function sky(colors: readonly string[]): string {
  return `<defs><linearGradient id="SKY_ID" x2="0" y2="1">
    <stop stop-color="${colors[0]}"/><stop offset="1" stop-color="${colors[1]}"/>
    </linearGradient></defs><rect width="420" height="136" fill="url(#SKY_ID)"/>`;
}

export function forecastArt(icon: string) {
  const wet = ["rain","drizzle","storm"].includes(icon);
  const key = wet ? "rain" : icon==="clear" || icon==="partly" ? "clear" :
    icon==="snow" || icon==="night" ? icon : "cloud";
  const palette = skies[key];
  const [, , far, mid, near] = palette;
  const moon = key==="night";
  const disk = key==="clear" || moon ? `
    <circle fill="#ffedbf" cx="331" cy="48" r="21"/>
    <circle fill="#ffefbf" opacity=".15" cx="331" cy="48" r="30"/>
    ${moon ? '<circle fill="#393967" cx="322" cy="41" r="19"/>' : ""}` : "";
  const clouds = moon || icon==="clear" ? "" : `
    <g class="fv-drift" fill="#edf8ff" opacity=".55">
      <path d="M-36 44Q-6 29 15 34Q47 3 91 30Q116 21 137 40L183 45Z"/>
      <path d="M218 29Q237 19 267 20Q299 -8 328 18Q356 12 372 26L432 30Z" opacity=".7"/>
      <path d="M134 52Q161 40 174 44Q195 24 222 48L269 53Z" opacity=".4"/>
    </g>`;
  const trees = Array.from({length:32},(_,i)=>{
    const x = i<16 ? i*8 : 308+(i-16)*8;
    const h = 11+((i*17)%25)+Math.abs(205-x)/9;
    const y = 120-Math.abs(205-x)/10;
    return `<path transform="translate(${x} ${y}) scale(${h/50})" d="M0 -50L-7 -29H-4L-11 -17H-7L-14 -4H-2V2H2V-4H14L7 -17H11L4 -29H7Z"/>`;
  }).join("");
  const particles = wet || moon || key==="snow" ? Array.from({length:wet?64:38},(_,i)=>{
    const x=(i*113)%435, y=(i*37)%(moon?63:146)-12;
    return wet ? `M${x} ${y}l-4 10` : `M${x} ${y}v.5`;
  }).join("") : "";
  return art("0 0 420 136", sky(palette)+disk+clouds+`
    <path fill="${far}" d="M0 68L68 54 107 66 164 37 199 66 224 51 301 86 355 56 420 76V136H0Z"/>
    <path fill="#f1faff" opacity=".76" d="M132 53L164 37 186 55 168 48 162 54 159 46ZM210 60L224 51 246 61 223 56Z"/>
    <path fill="${mid}" d="M0 51Q110 101 151 82T268 88L420 43V136H0Z"/>
    <path fill="${far}" d="M0 94H420V136H0Z"/>
    <path fill="none" stroke="#fff" opacity=".37" stroke-linecap="round" d="M164 99h40m35 3h72m-179 2h30m27 7h54m14 4h28m-72 4h48m-92 6h35m43 5h79"/>
    <g fill="${near}">${trees}<path d="M0 88L116 102Q127 109 182 115L75 121 231 136H0ZM420 83L300 108 234 111 353 119 269 136H420Z"/></g>
    <path class="${wet || key==="snow" ? "fv-fall" : ""}" d="${particles}" stroke="#fff" opacity=".64" stroke-width="${wet?1:2}" stroke-linecap="round"/>
  `);
}

// Time-of-day illustrations reserve the photo slot while a real image is loading.
export function stopArt(when: string, index: number) {
  const evening = /evening|dusk|sunset|dinner|शाम/i.test(when);
  const night = /night|रात/i.test(when);
  const noon = /noon|lunch|दोपहर/i.test(when);
  const colors = skies[night?"night":evening?"sunset":"clear"];
  const [,,far,mid,near]=colors;
  const buildings = Array.from({length:12},(_,i)=>{
    const h=22+((i+1)*(index+3)*13)%43;
    return `<rect x="${i*15}" y="${112-h}" width="17" height="${h}" />`;
  }).join("");
  const details = [
    '<path fill-rule="evenodd" d="M55 110V55h4v-7h5v7h4v8h43v-8h4v-7h5v7h4v55h-18V91a16 16 0 0 0-32 0v19Z"/><path d="M74 63a16 16 0 1 1 32 0Z"/>',
    '<path d="M20 109V56h6v53M117 109V45h6v64M0 96H176V102H0Z"/><path stroke="currentColor" stroke-width="3" fill="none" d="M0 82L23 55Q72 132 119 45L178 92M42 77v22M65 89v10M88 84v14M105 66v34"/>',
    '<path d="M40 107H95L88 114H50ZM69 59V104H41ZM73 69L92 104H73Z"/>',
  ][index%3];
  return art("0 0 176 136",sky(colors)+`
   <circle cx="${evening?112:51}" cy="${noon?30:evening?67:48}" r="22" fill="#fff1c2"/>
   <path fill="#fff" opacity=".6" d="M10 53Q29 45 31 49Q43 38 54 50L91 54ZM81 30Q124 18 139 26L176 32Z"/>
   <path fill="${far}" d="M0 70L50 58 91 76 176 42V136H0Z"/>
   <g fill="${mid}" opacity=".8">${buildings}</g>
   <path fill="${far}" d="M0 101H176V136H0Z"/>
   <g fill="${near}" color="${near}">${details}</g>
   <path stroke="#fff" opacity=".65" d="M9 117h28m34 6h46m-16-8h41m-121 14h52m45-1h50"/>
  `);
}
