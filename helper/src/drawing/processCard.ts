// Only standalone process questions can bypass tools and conversation history.
export function explicitProcess(question:string): boolean {
  return /^(?:please )?(?:(?:explain visually how|visually explain how|show me visually how) [\p{L}\p{M} -]{3,110}|(?:explain|show me) how [\p{L}\p{M} -]{3,95} (?:step[ -]by[ -]step|visually|in stages))[.!?]*$/iu.test(question) &&
    !/\b(?:this|that|it|these|those|my|your|website|app|screen|computer|to|map|diagram|table|chart|previous|earlier|again|them|they|today|current|web|research|search|send|save|open|run|file|install|download|latest)\b/i.test(question);
}

// Preserve the causal mechanism across summary length and language changes.
// Only add subject notes on a matching educational request.
export function stageInstructions(language?:string, question = "") {
  const notes = /\b(?:clouds?|condensation|fog)\b/i.test(question)
    ? "Ordinary clouds form as moist air rises, expands and cools to its dew point. Water vapor condenses on tiny particles into droplets. Ice crystals can form in cold clouds. Evaporation needs no boiling. Stop at cloud formation unless asked about rain."
    : /\bphotosynth(?:esis|esize|esise)\b/i.test(question)
    ? "In plants, chlorophyll captures light. Splitting water replaces electrons and releases oxygen. Light reactions supply chemical energy. The Calvin cycle uses that energy to fix carbon dioxide into three-carbon sugars, used to make glucose. Explain without unexplained abbreviations."
    : "";
  return [
    "Teach the actual mechanism to a beginner. Name every essential input and its role, the transformation and the outputs. Check that each step causes the next. Do not replace a scientific explanation with generic labels. Write a short title on line one.",
    notes,
    "Next write 3 to 5 lines, one per stage, in order. Each line must have three fields separated by |",
    "Stage name | One clear sentence explaining what happens in under 20 words. | icon",
    "Pick one English icon key per line from light, water, split, reflect, energy, plant, heat, cloud, input, output, compute, data, time, result.",
    "Choose icons by meaning. Use result for the last stage if unsure. Use plain text. No headings, markdown, numbering, introduction or extra commentary.",
    "Use "+(language ?? "English only")+" for the title, stage names and explanations.",
  ].join("\n");
}

// Never interpret the model response as drawing code. Only Mitra constructs the
// statement. If the response is prose, keep its sentences in their original order.
export function processCard(question:string, response:string) {
  const rows=response.split(/\r?\n/).map(line=>line.replace(/^\s*(?:[-*#]+|\d+[.)])?\s*/,"")
    .replace(/\*\*/g,"").trim()).filter(Boolean);
  if (!rows.length) return;
  const stages=rows.filter(row=>row.includes("|")).map(row=>{
    const [name,detail,icon]=row.replace(/^\||\|$/g,"").split("|").map(s=>s.trim());
    if (!name || !detail || /^[ :\-]+$/.test(detail) || /^(?:stage name|stage|step)$/i.test(name)) return;
    return {name:name.slice(0,64),detail:detail.slice(0,260),icon:icon && /^[a-z]{2,12}$/.test(icon)?icon:""};
  }).filter(x=>x!==undefined).slice(0,5);
  let title=rows[0]!.includes("|") ? question : rows[0]!.replace(/^title:\s*/i,"");
  if(!stages.length){
    title=question;
    for(const sentence of rows.join(" ").split(/(?<=[.!?।])\s+/u).slice(0,5)){
      const [name,...detail]=sentence.split(/:\s+|\s+[-–—]\s+/);
      if (detail.length && name!.length<=64) stages.push({name:name!,detail:detail.join(" ").slice(0,260),icon:""});
      else stages.push({name:"",detail:sentence.slice(0,260),icon:""});
    }
  }
  const speech=stages.map(s=>s.detail);
  const line="flow = Pathway("+JSON.stringify(title.slice(0,110))+", "+JSON.stringify(stages)+")";
  if (line.length > 3900) return;
  return {lines:["root = Stack([flow])",line],speech};
}

// The model sometimes conflates condensation and freezing. Use the same
// mechanism across languages for the introductory cloud-formation lesson.
export function cloudLesson(question: string) {
  const request = /^(?:please )?(?:explain visually how|visually explain how|show me visually how|show me how|explain how) (?:a cloud forms|clouds form)(?: step by step| visually| in stages)?(?:,? in (english|hindi|marathi))?[.?!]*$/i.exec(question.trim());
  if (!request) return;
  const language = request[1]?.toLowerCase();
  const rows = language === "marathi" ? [
    "ढग कसे तयार होतात?",
    "बाष्पीभवन | पाणी न उकळताही त्याची वाफ होऊन हवेत मिसळते. | water",
    "हवा थंड होणे | ओलसर हवा वर जाते तेव्हा कमी दाबामुळे ती प्रसरण पावते आणि थंड होते. | heat",
    "संघनन | दवबिंदू गाठल्यावर वाफेचे सूक्ष्म कणांवर पाण्याचे लहान थेंब तयार होतात. | split",
    "ढग | असे असंख्य थेंब एकत्र दिसतात तेव्हा आपल्याला ढग दिसतो. | cloud",
  ] : language === "hindi" ? [
    "बादल कैसे बनते हैं?",
    "वाष्पीकरण | पानी बिना उबले भी भाप बनकर हवा में मिल जाता है। | water",
    "हवा का ठंडा होना | नम हवा ऊपर उठती है तो दबाव घटता है और हवा फैलकर ठंडी होती है। | heat",
    "संघनन | ओसांक पर जलवाष्प धूल जैसे सूक्ष्म कणों पर छोटी बूंदों में बदलती है। | split",
    "बादल | ऐसी अनगिनत बूंदें एक साथ हमें बादल की तरह दिखाई देती हैं। | cloud",
  ] : [
    "How clouds form",
    "Evaporation | Liquid water can evaporate into the air without boiling. | water",
    "Cooling | Moist air rises into lower pressure, expands and cools. | heat",
    "Condensation | At the dew point, water vapour condenses on tiny particles such as dust. | split",
    "A visible cloud | Countless suspended droplets scatter light. Colder clouds can also contain ice crystals. | cloud",
  ];
  return processCard(question, rows.join("\n"));
}
