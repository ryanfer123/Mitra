// Only standalone process questions can bypass tools and conversation history.
export function explicitProcess(question:string): boolean {
  return /^(?:please )?(?:explain visually how|visually explain how|show me visually how) [\p{L}\p{M} -]{3,110}[.!?]*$/iu.test(question) &&
    !/\b(?:this|that|it|these|those|my|your|website|app|screen|computer|today|current|web|research|search|send|save|open|run|file|install|download|latest)\b/i.test(question);
}

export function stageInstructions(language?:string) {
  return [
    "Explain the process accurately for a beginner. Write a short title on line one.",
    "Next write 3 to 5 lines, one per stage, in order. Each line must have three fields separated by |",
    "Stage name | One clear sentence explaining what happens in under 18 words. | icon",
    "Pick one English icon key per line from light, water, split, reflect, energy, plant, heat, cloud, input, output, compute, data, time, result.",
    "Use plain text. No headings, markdown, numbering, introduction or extra commentary.",
    language ? "Use "+language+" for the title, stage names and explanations." : "",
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
