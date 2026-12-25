// Rotate the three atom centers in 3D, then project onto a 680 × 510 stage.
// Distances are illustrative. The two equal bonds meet at 104.5 degrees.
const halfAngle = 52.25 * Math.PI / 180;
const x = 214 * Math.sin(halfAngle);
const y = 214 * Math.cos(halfAngle);
const atoms = [
  {id:'O', x:0, y:-58, radius:98},
  {id:'H', x:-x, y:y - 58, radius:54},
  {id:'H', x, y:y - 58, radius:54},
];

export function waterModel(canvas, reduced) {
  const ctx = canvas.getContext('2d');
  const origin = [0, -.12];
  let [yaw, pitch] = origin;
  let oxygen = '#f45042', lang = 'en', cue = '';
  let drag, frame;

  function project(atom) {
    const depth = -atom.x * Math.sin(yaw);
    const z = atom.y * Math.sin(pitch) + depth * Math.cos(pitch);
    const scale = 960 / (960 - z);
    return {
      id: atom.id, z, radius: atom.radius * scale,
      x: 385 + atom.x * Math.cos(yaw) * scale,
      y: 234 + (atom.y * Math.cos(pitch) - depth * Math.sin(pitch)) * scale
    };
  }

  function glow(x, y, width, height, color) {
    ctx.save();
    ctx.translate(x,y);
    ctx.scale(width,height);
    const light = ctx.createRadialGradient(0,0,0,0,0,1);
    light.addColorStop(0,color);
    light.addColorStop(1,color.slice(0,7) + '00');
    ctx.fillStyle = light;
    ctx.fillRect(-1,-1,2,2);
    ctx.restore();
  }

  function bond(a, b) {
    const distance = Math.hypot(a.x-b.x,a.y-b.y);
    if (distance < Math.max(a.radius, b.radius)) return;
    ctx.save();
    ctx.translate(a.x,a.y);
    ctx.rotate(Math.atan2(b.y-a.y,b.x-a.x));
    const chrome = ctx.createLinearGradient(0,-19,0,19);
    ['#322336','#a2899c','#f3f3ff','#969fc0','#6e6b86','#44364d','#fba794','#faf2ff'].forEach((c,i) => chrome.addColorStop(i/7,c));
    ctx.fillStyle = chrome;
    const behind = a.z <= b.z;
    const inset = (behind ? a : b).radius * Math.min(.96, distance / 214);
    ctx.beginPath();
    ctx.roundRect(behind ? inset : 0, -19, distance-inset, 38, 10);
    ctx.fill();
    ctx.restore();
  }

  function sphere({x,y,id,radius:r}) {
    const isOxygen = id === 'O';
    const tint = isOxygen ? oxygen : '#d4ddff';
    const active = cue === id || cue === 'both';
    glow(x,y,r*1.94,r*1.94,tint + (active ? 'de' : '50'));
    ctx.save();
    ctx.translate(x,y);
    ctx.scale(r,r);
    ctx.beginPath();
    ctx.arc(0,0,1,0,Math.PI*2);
    ctx.fillStyle = tint;
    ctx.fill();
    ctx.clip();

    // Broad studio light, a shaded core and a warm reflected rim.
    const shade = ctx.createRadialGradient(-.41,-.5,.02,-.13,-.2,1.24);
    const dark = isOxygen ? '#17071d' : '#344276';
    const stops = [[0,'#ffffffcd'],[.22,'#ffffff14'],[.5,dark+'50'],[.68,dark+'91'],
      [.79,dark+'46'],[.88,'#ffe6df4d'],[.97,'#ffe7edb2'],[1,'#ffddd288']];
    for (const [offset,color] of stops) shade.addColorStop(offset,color);
    ctx.fillStyle = shade;
    ctx.fillRect(-1,-1,2,2);
    glow(.52,.17,.4,.57,'#778aff66');
    glow(-.1,.85,.76,.19,'#ff9e8088');
    glow(-.53,-.58,.28,.32,'#ffffffaa');
    ctx.lineCap = 'round';
    for (const [r,a,b,w,c] of [
      [.99,0,6.29,.028,'#ffffffbb'],[.95,3.4,5.63,.021,'#ffffffdf'],
      [.79,3.71,4.28,.085,'#ffffffe8'],[.81,4.4,4.6,.035,'#ffffffcf'],
      [.89,.41,1.88,.018,'#ffdecbdf'],[.87,5.8,6.38,.028,'#c5d5ffd4']
    ]) {
      ctx.beginPath();
      ctx.arc(0,0,r,a,b);
      ctx.lineWidth = w;
      ctx.strokeStyle = c;
      ctx.stroke();
    }
    ctx.restore();
    if (active) {
      ctx.beginPath();
      ctx.arc(x,y,r+7,0,Math.PI*2);
      ctx.strokeStyle='#ffeabf';
      ctx.lineWidth=2;
      ctx.stroke();
    }
  }

  function label(atom, top) {
    const originY = top ? 69 : 389;
    const text = lang === 'hi' ? (top ? 'ऑक्सीजन' : 'हाइड्रोजन') : (top ? 'Oxygen' : 'Hydrogen');
    const highlight = cue === atom.id || cue === 'both';
    ctx.fillStyle = highlight ? '#ffd68e' : '#ffffff';
    ctx.font = '550 24px -apple-system, sans-serif';
    ctx.fillText(text + ' (' + atom.id + ')', 12,originY);
    const base = 16 + ctx.measureText(text + ' (' + atom.id + ')').width;
    const angle = Math.atan2(originY - 6 - atom.y, base - atom.x);
    const endX = atom.x + Math.cos(angle) * (atom.radius+4);
    const endY = atom.y + Math.sin(angle) * (atom.radius+4);
    ctx.beginPath();
    ctx.moveTo(base+4, originY-7);
    ctx.lineTo(Math.max(base+8,(base+endX)/2),originY-7);
    ctx.lineTo(endX,endY);
    ctx.strokeStyle = highlight ? '#ffd68e' : '#ffffffab';
    ctx.lineWidth = 1.6;
    ctx.stroke();
    ctx.beginPath();
    ctx.arc(endX,endY,4,0,Math.PI*2);
    ctx.fill();
  }

  function draw() {
    ctx.setTransform(canvas.width/680,0,0,canvas.height/510,0,0);
    ctx.clearRect(0,0,680,510);
    const [o,h1,h2] = atoms.map(project);
    glow(380,425,310,47,'#8d80d666');
    glow(380,425,300,4,'#f5b8df55');
    for (const a of [o,h1,h2]) {
      glow(a.x,425,a.radius*1.3,24,(a.id === 'O' ? oxygen : '#ccccff') + 'b8');
      glow(a.x,425,a.radius*.8,6,'#ffffff7d');
    }
    // Paint a bond just before its nearer atom, so end-on views occlude it.
    for (const atom of [o,h1,h2].sort((a,b) => a.z-b.z)) {
      if (atom === o) {
        if (h1.z < o.z) bond(o,h1);
        if (h2.z < o.z) bond(o,h2);
      } else if (atom.z >= o.z) bond(o,atom);
      sphere(atom);
    }
    label(o,true);
    label(h1.x < h2.x ? h1 : h2,false);
    if (cue === 'angle') {
      ctx.textAlign = 'center';
      ctx.font = '600 28px -apple-system, sans-serif';
      ctx.fillStyle = '#ffe3c7';
      ctx.fillText('∠ H–O–H   104.5°',380,475);
      ctx.textAlign = 'left';
    }
  }

  function reset() {
    cancelAnimationFrame(frame);
    const start = performance.now();
    const angle = Math.atan2(Math.sin(yaw),Math.cos(yaw));
    const tilt = pitch;
    function step(now) {
      const t = reduced.matches ? 1 : Math.min(1,Math.max(0,(now-start)/380));
      const remaining = (1-t)**3;
      yaw = angle*remaining;
      pitch = origin[1] + (tilt-origin[1])*remaining;
      draw();
      if (t < 1) frame = requestAnimationFrame(step);
    }
    step(start);
  }
  function rotate(horizontal,vertical) {
    cancelAnimationFrame(frame);
    yaw += horizontal;
    pitch = Math.max(-1.2,Math.min(1.2,pitch + vertical));
    frame = requestAnimationFrame(draw);
  }
  canvas.addEventListener('pointerdown', e => {
    if (!e.isPrimary || e.button !== 0) return;
    cancelAnimationFrame(frame);
    canvas.setPointerCapture(e.pointerId);
    drag = e;
  });
  canvas.addEventListener('pointermove', e => {
    if (drag?.pointerId !== e.pointerId) return;
    const factor = 6 / canvas.clientWidth;
    rotate((e.clientX-drag.clientX)*factor,(e.clientY-drag.clientY)*factor);
    drag = e;
  });
  canvas.addEventListener('lostpointercapture', () => { drag = null; });
  const directions = {ArrowRight:[.18,0],ArrowLeft:[-.18,0],ArrowDown:[0,.18],ArrowUp:[0,-.18]};
  canvas.addEventListener('keydown', e => {
    if (e.key === 'Home') reset();
    else if (Object.hasOwn(directions,e.key)) rotate(...directions[e.key]);
    else return;
    e.preventDefault();
  });
  draw();
  return {
    reset,
    color(value) { oxygen = value; draw(); },
    language(value) { lang = value; draw(); },
    highlight(value) { if (value !== cue) { cue = value; draw(); } }
  };
}
