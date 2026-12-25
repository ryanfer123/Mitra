/** A four-stage visual study break. The panel draws the terrain locally in SVG. */
export function waterCycle(input:string) {
  const q = input.trim().replace(/[.!?।]+$/u,"");
  const hi = /^(?:मुझे )?जल चक्र(?: समझाओ| दिखाओ)?$/u.test(q);
  if (!hi && !/^(?:(?:please )?(?:show|draw|illustrate|explain|visuali[sz]e|teach)(?: me)? )?(?:a (?:diagram|picture) of )?(?:the )?water cycle(?: diagram)?(?: in (?:hindi|english))?$/iu.test(q)) return;
  const hindi = hi || /in hindi$/i.test(q);
  return {
    lines:["root = Stack([cycle])", 'cycle = RainCycle("'+(hindi?"hi":"en")+'")'],
    speech:hindi
      ? ["सूरज की गर्मी से पानी भाप बनता है।","ऊपर ठंडी हवा में भाप की बूँदें बनती हैं और बादल बनते हैं।","बारिश का पानी नदियों से समुद्र में लौटता है या ज़मीन में रिस जाता है।"]
      : ["Sunlight warms the ocean and water evaporates.","As moist air cools, water vapour condenses into tiny droplets that form clouds.","Rain falls and water flows back toward the sea or soaks into the ground."],
  };
}
