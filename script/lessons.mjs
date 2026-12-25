// Share the exact authored geometry with the Mac's offline player, without starting a model.
import { writeFileSync } from "node:fs";
import { motorScene } from "../helper/src/drawing/motor.ts";
import { moleculeScene } from "../helper/src/drawing/molecule.ts";
import { waterCycle } from "../helper/src/drawing/waterCycle.ts";
import { orbitScene } from "../helper/src/drawing/orbit.ts";

const lessons = [
  ["Electric motor", "विद्युत मोटर", motorScene, "an electric motor"],
  ["Water molecule", "जल का अणु", moleculeScene, "a water molecule"],
  ["Methane molecule", "मीथेन का अणु", moleculeScene, "a methane molecule"],
  ["Carbon dioxide molecule", "कार्बन डाइऑक्साइड का अणु", moleculeScene, "a carbon dioxide molecule"],
  ["Earth and Moon", "पृथ्वी और चाँद", orbitScene, "the Moon orbiting Earth"],
  ["Water cycle", "जल चक्र", waterCycle, "the water cycle"],
].map(([title, hindiTitle, build, subject]) => {
  const render = (lang) => {
    const scene = build("Show " + subject + (lang === "hi" ? " in Hindi" : ""));
    if (!(scene?.lines[0].startsWith("root = Figure(") || (build === waterCycle && scene?.lines[0] === "root = Stack([cycle])")) || !scene.speech.length)
      throw new Error("Invalid lesson " + title + " " + lang);
    return scene;
  };
  return { title, hindiTitle, en: render("en"), hi: render("hi") };
});
writeFileSync(process.argv[2], JSON.stringify(lessons));
