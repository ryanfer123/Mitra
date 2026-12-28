// Fixed symbols for model-suggested concepts. An unrecognised key stays a numbered step.
const paths = {
  light:"M12 1v3m0 16v3M1 12h3m16 0h3M4 4l2 2m12 12 2 2M4 20l2-2M18 6l2-2M18 12a6 6 0 1 1-12 0 6 6 0 1 1 12 0",
  water:"M12 2C9 7 4 12 5 16a7 7 0 0 0 14 0c1-4-4-9-7-14ZM8 15q0 3 3 3",
  cool:"M12 2v20M3 7l18 10M3 17 21 7M9 4l3 3 3-3M9 20l3-3 3 3M3 11l4-2-1-4m12 0-1 4 4 2M3 13l4 2-1 4m12 0-1-4 4-2",
  droplets:"M12 2Q5 11 12 11Q19 11 12 2ZM6 11Q-2 22 6 22Q14 22 6 11ZM18 11Q10 22 18 22Q26 22 18 11Z",
  split:"M2 10h5L12 3l7 14H5l2-4m6-4 9-3m-9 5h9m-8 2 8 2",
  reflect:"M2 19h20M3 6l9 10 9-10m-6 0h6v6M12 4v3m0 3v2",
  energy:"M14 1 4 14h7l-1 9 10-13h-7z",
  plant:"M4 21q4-9 12-13M6 16C3 5 13 6 21 2c0 12-3 18-13 16M12 12V9m-2 5h5",
  heat:"M12 2q2 6-3 10Q8 8 5 8C-1 28 27 24 18 7q0 3-2 4 2-6-4-9ZM10 21q-3-3 2-7 5 6 1 7",
  cloud:"M7 18a5 5 0 1 1-1-10 6 6 0 0 1 12 2 4 4 0 1 1 0 8Z",
  input:"M1 12h13m-5-5 5 5-5 5M13 3h8v18h-8",
  output:"M10 12h13m-5-5 5 5-5 5M12 3H3v18h9",
  compute:"M5 5h14v14H5zM9 9h6v6H9zM9 2v3m6-3v3M9 19v3m6-3v3M2 9h3m-3 6h3m14-6h3m-3 6h3",
  data:"M3 6a9 3 0 1 1 18 0A9 3 0 1 1 3 6Zm0 0v12a9 3 0 0 0 18 0V6m-18 6a9 3 0 0 0 18 0",
  time:"M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0M12 6v6l4 2",
  result:"M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0M7 12l4 4 6-7",
};
const ns="http://www.w3.org/2000/svg";
export function stageArt(name:string, icon:string) {
  const key = /cooling|ठंडा/i.test(name) ? "cool" : /condensation|संघनन/i.test(name) ? "droplets" :
    Object.hasOwn(paths,icon) ? icon :
    /refract|अपवर्तन/i.test(name) ? "water" : /dispers|विक्षेपण/i.test(name) ? "split" :
    /reflect|परावर्तन/i.test(name) ? "reflect" : /emergence|निर्गमन/i.test(name) ? "output" : "";
  if(!key) return;
  const svg=document.createElementNS(ns,"svg");
  svg.setAttribute("viewBox","0 0 24 24");
  svg.setAttribute("aria-hidden","true");
  const path=document.createElementNS(ns,"path");
  path.setAttribute("d",paths[key as keyof typeof paths]);
  svg.append(path);
  return svg;
}

// Schematic of sunlight entering, reflecting and leaving a water droplet.
// Colour separation is exaggerated so it remains readable in a narrow tile.
export function rainbowArt() {
  const colors=["#ff795d","#ffb45b","#ffff9e","#6af6b6","#6dd5ff","#bf98f7"];
  const rays=colors.map((color,i)=>
    `<path stroke="${color}" pathLength="1" d="M214 31L${306-i} ${60+i*2} L${229-i*2} ${120-i*1.7} L${30+i*8} ${144-i*7}"/>`
  ).join("");
  const source=`<svg xmlns="${ns}" viewBox="0 0 388 148" aria-hidden="true">
    <rect width="388" height="148" rx="12" fill="#15273c"/>
    <circle cx="252" cy="73" r="55" fill="#29577a" stroke="#75bbdf" stroke-width="1.5"/>
    <path d="M228 32Q254 16 280 35" stroke="#adddf7" stroke-width="4" opacity=".45" fill="none" stroke-linecap="round"/>
    <circle cx="39" cy="31" r="25" fill="#ffda78" opacity=".14"/>
    <circle cx="39" cy="31" r="17" fill="#ffda78"/>
    <path stroke="#fff5d2" stroke-width="3" d="M56 31H214M125 26l7 5-7 5" fill="none"/>
    <g fill="none" stroke-width="2.4" stroke-linejoin="round">${rays}</g>
  </svg>`;
  return document.importNode(new DOMParser().parseFromString(source,"image/svg+xml").documentElement,true);
}

// Authored diagrams only. A generated caption can select a scene, never
// provide markup or URLs. Motion is optional and the text remains complete.
export function processArt(subject:string) {
  const clouds = /clouds? (form|are formed)|cloud formation|बादल कैसे|ढग कसे/i.test(subject)
    && /condens|evaporat|संघनन|बाष्पीभवन|वाष्पीकरण/i.test(subject);
  const leaves = /photosynth|प्रकाश संश्लेषण/i.test(subject) && /leaf|leaves|chlorophyll|sunlight|पत्त|सूर्य/i.test(subject);
  if(!clouds && !leaves) return;
  const sky = clouds ? "#8cc7f4" : "#8ed8cf";
  const horizon = clouds ? "#f7efe0" : "#f5f5cd";
  const rays = Array.from({length:10},(_,i)=>
    `<path transform="rotate(${i*36} 49 35)" d="M49 9v5"/>`).join("");
  const landscape = `
    <path fill="#79aec0" d="M123 100L216 48l40 23 46-38 104 56v34H123Z"/>
    <path fill="#f8fbff" d="m272 58 30-25 33 18-25-5-9 7-6-6Z"/>
    <path fill="#527f8b" d="M160 99Q251 81 284 67Q333 46 400 60v58H160Z"/>
    <path fill="#2e6370" d="M235 102Q310 68 392 73v50H234Z"/>
    <path fill="#419cd0" d="M0 85h310l-76 16 80 19H0Z"/>
    <path fill="#145d7f" d="M0 114Q153 102 220 114t180-10v25H0Z"/>
    <path fill="#255c55" d="M400 80 290 98l-32 7 54 15h88Z"/>
    <g stroke="#d5f1ff" stroke-width="1.6" stroke-linecap="round" opacity=".85">
    <path d="M18 94h72m15 12h41m-80-4h25m87-8h55m-190 14h22m193 8h34"/></g>
    <g fill="none" stroke="#fff" stroke-linecap="round" stroke-width="2.3">
      <path class="study-drift" d="M94 90c-14-13 15-19 2-35M124 95c-14-15 17-20 3-40M153 90c-11-12 14-20 4-33"/>
      <path d="m90 61 6-7 7 5m18 2 6-7 7 5m17 4 6-7 7 5"/></g>
    <path fill="#dceafa" d="M113 49a14 14 0 0 1 7-26q6-13 21-7 22-25 45 1 24-5 28 14a10 10 0 0 1-2 18Z"/>
    <path fill="#fff" d="M104 39q-2-15 15-16 9-15 23-7 21-26 44 1 25-5 28 14-17-6-25 3-17-13-35 1-13-10-24 0-11-6-26 4Z"/>`;
  const plant = `
    <path fill="#7cb288" d="M0 85Q89 56 176 92T400 67v56H0Z"/>
    <path fill="#3d8062" d="M0 74q73 5 130 21 69 18 160-2t110-8v39H0Z"/>
    <path fill="#7c543e" d="M0 104Q150 90 284 99t116-1v24H0Z"/>
    <path fill="#08604b" d="M211 72Q177 19 284 9 277 76 211 72Z"/>
    <path fill="#49a663" d="M211 72Q177 19 284 9Z"/>
    <path fill="#278055" d="M194 81Q122 91 116 37 199 36 194 81Z"/>
    <path fill="#78bd58" d="M194 81Q122 91 116 37Z"/>
    <g stroke="#115840" stroke-width="3" stroke-linecap="round" fill="none"><path d="M196 99q8-44 64-74M200 87q-21-24-63-40"/></g>
    <path d="m197 98-10 13-19 5m29-18 9 15 26 4m-34-17-1 21" fill="none" stroke="#ffe6b4" stroke-width="2"/>
    <g fill="none" stroke="#fffbed" stroke-width="2.4" stroke-linecap="round"><path d="M82 23l49 7-7-7m7 7-8 4M92 49l21 13-3-8m3 8h-9"/>
    <path d="M331 70h-54l8-6m-8 6 8 6M286 34h46l-8 6m8-6-8-6"/></g>
    <g font-size="13" font-weight="600" fill="#164e45"><text x="342" y="38">O₂</text><text x="341" y="75">CO₂</text></g>`;
  const source=`<svg xmlns="${ns}" viewBox="0 0 388 120" aria-hidden="true">
    <defs><linearGradient id="day-${clouds?"sky":"leaf"}" x2="0" y2="1">
      <stop stop-color="${sky}"/><stop offset="1" stop-color="${horizon}"/></linearGradient></defs>
    <rect width="388" height="120" fill="url(#day-${clouds?"sky":"leaf"})"/>
    <circle fill="#fff4ab" opacity=".22" cx="49" cy="35" r="37"/>
    <g stroke="#fff1aa" stroke-width="2.5" stroke-linecap="round">${rays}</g>
    <circle fill="#ffdc70" cx="49" cy="35" r="16"/>${clouds?landscape:plant}</svg>`;
  return document.importNode(new DOMParser().parseFromString(source,"image/svg+xml").documentElement,true);
}
