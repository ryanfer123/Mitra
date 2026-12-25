// Fixed symbols for model-suggested concepts. An unrecognised key stays a numbered step.
const paths = {
  light:"M12 1v3m0 16v3M1 12h3m16 0h3M4 4l2 2m12 12 2 2M4 20l2-2M18 6l2-2M18 12a6 6 0 1 1-12 0 6 6 0 1 1 12 0",
  water:"M12 2C9 7 4 12 5 16a7 7 0 0 0 14 0c1-4-4-9-7-14ZM8 15q0 3 3 3",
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
  const key = Object.hasOwn(paths,icon) ? icon :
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
