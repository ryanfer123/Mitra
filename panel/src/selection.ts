// In-widget ink stays in the page. Only a validated reference to an existing
// drawing statement can cross the native bridge. Never send the pixels or text.
type Point = {x:number; y:number};
const valid = /^[a-zA-Z_]\w{0,39}(?:\.\d{1,2})?$/;
export function targetAt(stage: HTMLElement, program: string, start: Point, end: Point) {
  const x=(start.x+end.x)/2, y=(start.y+end.y)/2;
  const candidates: {node:HTMLElement; id:string; score:number}[]=[];
  for (const node of stage.querySelectorAll<HTMLElement>(".oui3-label-tag,.oui3-label-dot,[data-anchor]")) {
    if (node.closest("[hidden]")) continue;
    const r=node.getBoundingClientRect();
    if (!r.width || !r.height || x < r.left-6 || x > r.right+6 || y < r.top-6 || y > r.bottom+6) continue;
    const label=node.closest<HTMLElement>(".oui3-label");
    if (label===node) continue;
    let id=node.dataset.anchor;
    if (label) {
      const text=label.querySelector(".oui3-label-tag")?.textContent?.trim();
      const links=[...program.matchAll(/^\s*(\w+)\s*=\s*Label\(\s*(\w+)\s*,\s*"([^"]+)"/gm)];
      const link=links.find(m=>m[1]===label.dataset.anchor) ?? links.find(m=>m[3]===text);
      id=link?.[2];
    }
    if (!id || id==="root" || !valid.test(id)) continue;
    candidates.push({node,id,score:label ? 0 : r.width*r.height});
  }
  return candidates.sort((a,b)=>a.score-b.score)[0];
}

export function makeSelection(stage:HTMLElement, program:()=>string, post:(id:string)=>void) {
  const ns="http://www.w3.org/2000/svg";
  const layer=document.createElementNS(ns,"svg");
  const stroke=document.createElementNS(ns,"polyline");
  layer.setAttribute("class","mitra-ink");
  layer.setAttribute("viewBox","0 0 1000 1000");
  layer.setAttribute("preserveAspectRatio","none");
  stroke.setAttribute("vector-effect","non-scaling-stroke");
  layer.append(stroke);
  const hint=document.createElement("div");
  hint.className="mitra-target";
  hint.setAttribute("role","status");
  hint.setAttribute("aria-atomic","true");
  hint.hidden=true;
  document.body.append(layer,hint);
  let points:Point[]=[];
  let selected:HTMLElement|undefined;
  let pointer:number|undefined;
  function reset(notify=true) {
    const active=!!selected || !hint.hidden;
    pointer=undefined;
    points=[];
    stroke.removeAttribute("points");
    selected?.classList.remove("mitra-chosen");
    selected=undefined;
    layer.classList.remove("drawing");
    hint.hidden=true;
    if(active && notify) post("");
  }
  function draw(e:PointerEvent) {
    if(pointer!==e.pointerId || points.length>=512) return;
    points.push({x:e.clientX,y:e.clientY});
    stroke.setAttribute("points",points.map(p=>[p.x*1000/innerWidth,p.y*1000/innerHeight].join(",")).join(" "));
  }
  layer.onpointerdown=e=>{
    if(pointer!==undefined || e.button!==0) return;
    e.preventDefault();
    layer.setPointerCapture(e.pointerId);
    pointer=e.pointerId;
    draw(e);
  };
  layer.onpointermove=draw;
  layer.onpointercancel=()=>reset();
  layer.onpointerup=e=>{
    if(pointer!==e.pointerId) return;
    draw(e);
    pointer=undefined;
    const xs=points.map(p=>p.x),ys=points.map(p=>p.y);
    const found=targetAt(stage,program(),{x:Math.min(...xs),y:Math.min(...ys)},{x:Math.max(...xs),y:Math.max(...ys)});
    layer.classList.remove("drawing");
    selected=found?.node;
    if (selected && found) {
      selected.classList.add("mitra-chosen");
      stroke.removeAttribute("points");
      const name=selected.closest(".oui3-label")?.querySelector(".oui3-label-tag")?.textContent || found.id;
      // Let CSS wrap the intact label. Slicing code units can split Indic clusters.
      hint.textContent="Ask about “"+name+"”";
      post(found.id);
    } else {
      hint.textContent="Ink only · Mark a label or card to ask about it";
      post("");
    }
  };
  return (action:string) => {
    if(action==="reset") { reset(false); return; }
    if (!hint.hidden) { reset(); return; }
    hint.textContent="Click or circle a label or card";
    hint.hidden=false;
    layer.classList.add("drawing");
  };
}
