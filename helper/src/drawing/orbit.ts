// The Moon and its surface markings share one rotating frame, so its near
// side always faces Earth. Distances and angular rates are illustrative.
const english = /^(?:draw|show|render|build|make|animate|explain) (?:me )?(?:(?:a|the) )?(?:(?:3[ -]?d|three[ -]?d) )?(?:model of (?:the )?)?(?:(?:the )?moon orbiting (?:the )?earth|earth(?:[-– ]| and (?:the )?)moon(?: system)?)(?: in 3[ -]?d)?(?: in (?:hindi|english))?$/i;
const hindi = /^(?:मुझे )?(?:पृथ्वी|धरती) (?:और (?:चाँद|चांद|चंद्रमा)|के चारों ओर घूमता (?:हुआ )?(?:चाँद|चांद|चंद्रमा))(?: का मॉडल)?(?: 3d में)? (?:दिखाओ|दिखाइए|बनाओ|समझाओ)$/i;

export function orbitScene(input: string) {
  const prompt = input.trim().replace(/[.!?।]+$/, "").replace(/\s+/g, " ")
    .replace(/how (?:the )?moon orbits (?:the )?earth\b/i, "moon orbiting earth")
    .replace(/, in (hindi|english)$/i, " in $1");
  const native = hindi.test(prompt);
  if (!native && !english.test(prompt)) return;
  const hi = native || /in hindi$/i.test(prompt);
  const earth = hi ? "पृथ्वी" : "Earth";
  const moon = hi ? "चाँद" : "Moon";
  return {
    lines: [
      `root = Figure("${hi ? "पृथ्वी और चाँद · सांकेतिक मॉडल" : "Earth & Moon · Not to scale"}", [earthSpin, orbitPath, travel, lunarOrbit, earthTag, moonTag], {tilt:32,outline:false,shadow:false})`,
      'earth = Sphere(0.83,[0,0,0],"paint:#165BB1")',
      'north = Sphere(0.28,[0,0.77,0],"paint:#E2F7FF",{scale:[1,0.32,1]})',
      'south = Sphere(0.32,[0,-0.76,0],"paint:#E2F7FF",{scale:[1,0.32,1]})',
      'landA = Sphere(0.32,[-0.12,0.19,0.71],"paint:#54BD93",{scale:[1,0.82,0.38],rotate:[-15,-10,0]})',
      'landB = Sphere(0.28,[0.09,-0.16,0.75],"paint:#54BD93",{scale:[0.6,1,0.35],rotate:[12,7,-15]})',
      'landC = Sphere(0.36,[0.72,0.11,-0.15],"paint:#61C59B",{scale:[0.35,0.74,1],rotate:[0,12,9]})',
      'landD = Sphere(0.34,[-0.47,-0.08,-0.58],"paint:#54BD93",{scale:[0.85,1,0.38],rotate:[-6,39,0]})',
      'island = Sphere(0.14,[0.56,-0.36,0.49],"paint:#78C893",{scale:[1,0.76,0.38],rotate:[26,48,15]})',
      'clouds = Sphere(0.20,[0.24,0.42,0.69],"paint:#EDF8FF",{scale:[1,0.25,0.18],rotate:[-31,19,12]})',
      'wisp = Sphere(0.15,[-0.64,-0.19,0.51],"paint:#E5F9FF",{scale:[1,0.23,0.18],rotate:[18,-50,-16]})',
      'earthSpin = Group([earth,north,south,landA,landB,landC,landD,island,clouds,wisp],[0,0,0],{spin:0.65,spinAxis:"y"})',
      'orbitPath = Torus(2.6,0.019,[0,0,0],"paint:#87ACD9",{opacity:0.7})',
      // Positive Y spin carries the Moon toward +X at the front (+Z) of the track.
      'travel = Arrow3D([[-0.98,0,2.408],[-0.5,0,2.551],[0,0,2.6],[0.5,0,2.551]],"paint:#F8BD6D",{r:0.045,curve:true})',
      'moon = Sphere(0.25,[2.6,0,0],"paint:#E0DCD4")',
      'mare = Sphere(0.095,[2.405,0.069,0.084],"paint:#857F80")',
      'crater = Sphere(0.052,[2.40,-0.10,0.07],"paint:#A29994")',
      'basin = Sphere(0.076,[2.65,0.12,0.16],"paint:#938B86")',
      'pit = Sphere(0.045,[2.744,0.036,0.158],"paint:#A9A099")',
      'lunarOrbit = Group([moon,mare,crater,basin,pit],[0,0,0],{spin:0.33,spinAxis:"y"})',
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
