// Ball-and-stick geometry from the bond angle, in display units, not atomic radii.
// https://openstax.org/books/chemistry-2e/pages/7-6-molecular-structure-and-polarity
type Point = [number, number, number];
const waterDegrees = 104.5;
const methaneDegrees = Math.acos(-1 / 3) * 180 / Math.PI;
const waterAngle = waterDegrees * Math.PI / 360;
const x = Math.sin(waterAngle) * 1.5;
const y = -Math.cos(waterAngle) * 1.5;
const u = 1.5 / Math.sqrt(3);
const positions: Record<string, Point[]> = {
  water: [[-x,y,0],[x,y,0]],
  "carbon dioxide": [[-1.5,0,0],[1.5,0,0]],
  methane: [[u,u,u],[u,-u,-u],[-u,u,-u],[-u,-u,u]],
};

export function moleculeScene(request: string) {
  const prompt = request.trim().replace(/\s+/g, " ")
    .replace(/\bH[2₂]O(?: molecule)?(?= |[.!?]|$)/i, "water molecule")
    .replace(/\bCO[2₂](?: molecule)?(?= |[.!?]|$)/i, "carbon dioxide molecule")
    .replace(/\bCH[4₄](?: molecule)?(?= |[.!?]|$)/i, "methane molecule");
  const name = /^(?:draw|show|render|make|build) (?:me )?(?:a |an |the )?(?:(?:3[ -]?d|three[ -]?d|three dimensional) )?(?:model of (?:a |the )?)?(water|carbon dioxide|methane) molecule(?: with (?:labelled atoms|labeled atoms|labels|(?:the )?bond angle))?(?: in 3[ -]?d)?(?: in (?:hindi|english))?[.!?]*$/i.exec(prompt)?.[1]?.toLowerCase();
  if (!name) return;
  const hindi = /in hindi/i.test(prompt);
  const atoms = positions[name]!;
  const water = name === "water", double = name === "carbon dioxide";
  const center = water ? (hindi ? "ऑक्सीजन" : "Oxygen") : (hindi ? "कार्बन" : "Carbon");
  const outer = double ? (hindi ? "ऑक्सीजन" : "Oxygen") : (hindi ? "हाइड्रोजन" : "Hydrogen");
  const title = water ? (hindi ? "H₂O · जल" : "H₂O · Water")
    : double ? (hindi ? "CO₂ · कार्बन डाइऑक्साइड" : "CO₂ · Carbon dioxide")
    : (hindi ? "CH₄ · मीथेन" : "CH₄ · Methane");
  const degrees = water ? waterDegrees : double ? 180 : methaneDegrees;
  const speech = hindi
    ? water
      ? ["पानी में एक ऑक्सीजन परमाणु से दो हाइड्रोजन परमाणु जुड़े हैं।", "ऑक्सीजन के दो एकाकी इलेक्ट्रॉन युग्मों के कारण इन बंधों का कोण लगभग 104.5 डिग्री होता है।"]
      : double
        ? ["कार्बन डाइऑक्साइड में कार्बन दोनों तरफ एक ऑक्सीजन परमाणु से दोहरा बंध बनाता है।", "तीनों परमाणु एक सीधी रेखा में हैं, इसलिए कोण 180 डिग्री है।"]
        : ["मीथेन में चार हाइड्रोजन परमाणु एक कार्बन परमाणु से जुड़े हैं।", "ये चार बंध लगभग 109.5 डिग्री के कोण पर एक चतुष्फलक बनाते हैं।"]
    : water
      ? ["One oxygen atom connects to two hydrogen atoms.", "Two lone pairs on oxygen push the bonds together, giving water a bent shape with a 104.5 degree angle."]
      : double
        ? ["One carbon atom forms a double bond with each of two oxygen atoms.", "The bonds point in opposite directions, making a straight line at 180 degrees."]
        : ["Four hydrogen atoms surround one carbon atom.", "The bonds point toward the corners of a tetrahedron, about 109.5 degrees apart."];
  const parts = new Map<string,string>();
  parts.set("center", 'Sphere(0.52, [0,0,0], "paint:' + (water ? "#E14242" : "#34445C") + '")');
  for (const [i, point] of atoms.entries()) {
    for (const offset of double ? [-0.09,0.09] : [0]) {
      const end = [point[0],point[1]+offset,point[2]];
      parts.set("bond"+parts.size, 'Tube('+JSON.stringify([[0,offset,0],end])+', '+(double ? 0.055 : 0.072)+', [0,0,0], "steel")');
    }
    parts.set("atom"+i, 'Sphere('+(double ? 0.46 : 0.32)+', '+JSON.stringify(point)+', "paint:'+(double ? "#E14242" : "#DFEFFF")+'")');
  }
  // A Z-axis torus sweeps clockwise from +X. Rotate the arc into the plane
  // of the two measured bonds so the guide stays attached during rotation.
  const start = water ? degrees/2 - 90 : double ? 0 : degrees/2;
  const tilt = water || double ? 0 : 45;
  parts.set("angle", `Torus(0.80,0.018,[0,${double ? -0.09 : 0},0],"paint:#F5B45B",{axis:"z",arc:${+degrees.toFixed(4)},rotate:[${tilt},0,${+start.toFixed(4)}],outline:false})`);
  parts.set("mainLabel", 'Label(center, "'+center+'", {side:"above", tone:"peach"})');
  parts.set("outerLabel", 'Label(atom0, "'+outer+'", {side:"'+(water || double ? "left" : "right")+'", tone:"sky"})');
  return {
    speech,
    lines: ['root = Figure("'+title+' · '+Number(degrees.toFixed(1))+'°", ['+[...parts.keys()].join(", ")+'], {outline:false})', ...Array.from(parts, ([id,part]) => id+" = "+part)],
  };
}
