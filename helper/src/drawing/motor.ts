// A cutaway permanent-magnet motor. Display units are schematic. Coaxial
// bearings, shaft and rotor share the X axis. The shaft turns with the rotor.
const request = /^(?:draw|show|render|build|make|explain) (?:me )?(?:(?:a|an|the) )?(?:(?:3[ -]?d|three[ -]?d|three dimensional) )?(?:cutaway (?:of (?:an? )?)?)?(?:model of (?:an? )?)?(?:electric|brushless) motor(?: with (?:labels|labelled parts|labeled parts))?(?: in (?:3d|hindi|english))?[.!?]*$/i;
export function motorScene(input:string) {
  if (!request.test(input.trim())) return;
  const hi=/in hindi/i.test(input);
  const names=hi ? ["शाफ़्ट","रोटर","कुंडली","स्टेटर","बेयरिंग"] : ["Shaft","Rotor","Winding","Stator","Bearing"];
  const parts = new Map<string,string>();
  const cylinder=(id:string,r:number,len:number,x:number,mat:string,extra="")=>
    parts.set(id, 'Cyl('+r+', '+len+', ['+x+',0,0], "'+mat+'", {axis:"x"'+extra+'})');
  // Give the exposed output shaft a distinct label anchor. Its hidden
  // extension meets it inside the bearing rather than under the rotor tag.
  cylinder("spindle",.14,4.35,-.545,"steel");
  cylinder("shaft",.14,1.45,2.355,"steel");
  cylinder("rotor",.66,2.6,0,"paint:#355783",", inner:0.14");
  const moving=["rotor"];
  for (let i=0;i<6;i++) {
    const a=i*Math.PI/3;
    const position=[0,+(.7*Math.cos(a)).toFixed(4),+(.7*Math.sin(a)).toFixed(4)];
    const id="magnet"+i;
    parts.set(id,'Box([2.42,0.12,0.43], '+JSON.stringify(position)+', "paint:'+(i%2?"#F67555":"#45BEE4")+'", {rotate:['+(60*i)+',0,0],bevel:0.03})');
    moving.push(id);
  }
  // A drive key on the output end makes shaft rotation visible, including
  // when the user reverses or slows the motor.
  parts.set("driveKey",'Box([0.73,0.06,0.085], [2.57,0.145,0], "paint:#F2AE55", {bevel:0.012})');
  moving.push("spindle", "shaft", "driveKey");
  parts.set("rotating",'Group(['+moving.join(", ") + '], [0,0,0], {spin:2.5,spinAxis:"x"})');
  cylinder("statorShell",1.52,3,0,"paint:#557E95",", inner:1.35,arc:195");
  // Attach the leader at a rib of the split housing, away from the rotor axis.
  parts.set("stator",'Box([2.94,0.08,0.15], [0,-1.50,0.075], "paint:#557E95", {bevel:0.025})');
  for (let i=0;i<3;i++) {
    const y=1.1-i*1.1;
    const z=i===1?-1.1:0;
    const axis=i===1?"z":"y";
    const loc=JSON.stringify([0,y,z]);
    parts.set("pole"+i,'Box('+(i===1?'[0.5,0.5,0.53]':'[0.5,0.53,0.5]')+', '+loc+', "steel")');
    parts.set(i===0?"winding":"winding"+i,'Helix(0.39, 0.44, 6, 0.036, '+loc+', "paint:#DD742C", {axis:"'+axis+'"})');
  }
  // Lightweight annular cooling fins respect the same cutaway as the shell.
  for (const x of [-1.15,-0.75,0.75,1.15]) {
    cylinder("fin"+parts.size,1.59,.075,x,"paint:#6F98A9",", inner:1.51,arc:195,segments:32");
  }
  for (const sign of [-1,1]) {
    const side=sign<0?"Left":"Right";
    cylinder("cap"+side,1.47,.16,sign*1.61,"paint:#385675",", inner:0.43,arc:260");
    cylinder("bearing"+side,.43,.36,sign*1.63,"steel",", inner:0.14");
    cylinder("seal"+side,.31,.07,sign*1.83,"paint:#ED9448",", inner:0.14");
    cylinder("race"+side,.44,.04,sign*1.82,"paint:#24374A",", inner:0.335");
  }
  const labels=["shaft","rotor","winding","stator","bearingRight"];
  labels.forEach((name,i)=>parts.set("tag"+i,'Label('+name+', "'+names[i]+'", {side:"'+["right","left","above","left","right"][i]+'",tone:"'+["sky","peach","lemon","mint","sky"][i]+'"})'));
  const children=[...parts.keys()].filter(id=>!moving.includes(id));
  return {
    lines:['root = Figure("'+(hi?"विद्युत मोटर":"Electric motor · Cutaway")+'", ['+children.join(", ")+'], {tilt:16,outline:false})',
      ...Array.from(parts,([id,part])=>id+" = "+part)],
    speech:hi ? ["मोटर विद्युत ऊर्जा को घूर्णन गति में बदलती है।","स्टेटर की कुंडलियों में बदलती धारा एक घूमता हुआ चुंबकीय क्षेत्र बनाती है।","रोटर के चुंबक इस क्षेत्र के साथ घूमते हैं और शाफ़्ट को घुमाते हैं।"] :
      ["An electric motor turns electrical energy into rotation.",
       "Switching current through the stator windings creates a rotating magnetic field.",
       "The rotor magnets follow that field, turning the shaft inside the bearings."],
  };
}

// A follow-up touches only the rotating group. Preserve previous paint edits.
export function motorMotion(input:string, lines:string[]) {
  const part=lines.find(s=>s.startsWith("rotating = Group([rotor, magnet0, "));
  if (!part) return;
  const action=/^(?:please )?(pause|stop|resume|start|slow down|speed up|reverse|slow (?:it|the motor) down|speed (?:it|the motor) up|make (?:it|the motor) (?:spin |rotate )?(?:faster|slower))(?: (?:the )?(?:motor|rotation|rotor|spin|spinning|it))?[.!?]*$/i.exec(input.trim())?.[1]?.toLowerCase();
  if (!action) return;
  const speed=Number(/spin:([-\d.]+)/.exec(part)?.[1]) || 2.5;
  const rate=action==="pause"||action==="stop"?0:action==="reverse"?-speed:
    /down$|slower$/.test(action)?Math.sign(speed)*Math.max(.25,Math.abs(speed)/2):
    /up$|faster$/.test(action)?Math.sign(speed)*Math.min(10,Math.abs(speed)*2):2.5;
  return [part.replace(/spin:[-\d.]+/,"spin:"+rate)];
}
