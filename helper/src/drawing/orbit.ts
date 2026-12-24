// The Moon and its surface markings share one rotating frame, so its near
// side always faces Earth. Distances and angular rates are illustrative.
const english = /^(?:draw|show|render|build|make|animate|explain) (?:me )?(?:(?:a|the) )?(?:(?:3[ -]?d|three[ -]?d) )?(?:model of (?:the )?)?(?:(?:the )?moon orbiting (?:the )?earth|earth(?:[-– ]| and (?:the )?)moon(?: system)?)(?: in 3[ -]?d)?(?: in (?:hindi|english))?$/i;
const hindi = /^(?:मुझे )?(?:पृथ्वी|धरती) (?:और (?:चाँद|चांद|चंद्रमा)|के चारों ओर घूमता (?:हुआ )?(?:चाँद|चांद|चंद्रमा))(?: का मॉडल)?(?: 3d में)? (?:दिखाओ|दिखाइए|बनाओ|समझाओ)$/i;

export function orbitScene(input: string) {
  const prompt = input.trim().replace(/[.!?।]+$/, "").replace(/\s+/g, " ");
  const native = hindi.test(prompt);
  if (!native && !english.test(prompt)) return;
  const hi = native || /in hindi$/i.test(prompt);
  const earth = hi ? "पृथ्वी" : "Earth";
  const moon = hi ? "चाँद" : "Moon";
  return {
    lines: [
      `root = Figure("${hi ? "पृथ्वी और चाँद · सांकेतिक मॉडल" : "Earth & Moon · Not to scale"}", [earthSpin, orbitPath, lunarOrbit, earthTag, moonTag], {tilt:32,outline:false,shadow:false})`,
      'earth = Sphere(0.83,[0,0,0],"paint:#2377CA")',
      'north = Sphere(0.28,[0,0.77,0],"paint:#E2F7FF",{scale:[1,0.32,1]})',
      'south = Sphere(0.32,[0,-0.76,0],"paint:#E2F7FF",{scale:[1,0.32,1]})',
      'landA = Sphere(0.32,[-0.12,0.19,0.71],"paint:#54BD93",{scale:[1,0.82,0.38],rotate:[-15,-10,0]})',
      'landB = Sphere(0.28,[0.09,-0.16,0.75],"paint:#54BD93",{scale:[0.6,1,0.35],rotate:[12,7,-15]})',
      'landC = Sphere(0.36,[0.72,0.11,-0.15],"paint:#61C59B",{scale:[0.35,0.74,1],rotate:[0,12,9]})',
      'landD = Sphere(0.34,[-0.47,-0.08,-0.58],"paint:#54BD93",{scale:[0.85,1,0.38],rotate:[-6,39,0]})',
      'earthSpin = Group([earth,north,south,landA,landB,landC,landD],[0,0,0],{spin:0.65,spinAxis:"y"})',
      'orbitPath = Torus(2.6,0.015,[0,0,0],"paint:#87ACD9",{opacity:0.65})',
      'moon = Sphere(0.25,[2.6,0,0],"paint:#E0DCD4")',
      'mare = Sphere(0.085,[2.405,0.069,0.084],"paint:#A39D99")',
      'crater = Sphere(0.047,[2.40,-0.10,0.07],"paint:#B1ABA4")',
      'lunarOrbit = Group([moon,mare,crater],[0,0,0],{spin:0.33,spinAxis:"y"})',
      `earthTag = Label(earth,"${earth}",{side:"above",tone:"sky"})`,
      `moonTag = Label(moon,"${moon}",{side:"auto",tone:"peach"})`,
    ],
    speech: hi ? [
      "पृथ्वी अपनी धुरी पर घूमती है और चाँद पृथ्वी की परिक्रमा करता है।",
      "एक परिक्रमा में चाँद अपनी धुरी पर भी एक बार घूमता है। इसलिए हमें उसका लगभग वही हिस्सा दिखाई देता है।",
    ] : [
      "Earth spins on its axis while the Moon orbits Earth.",
      "Watch the dark spots. The Moon turns once per orbit, so nearly the same side always faces Earth.",
    ],
  };
}
