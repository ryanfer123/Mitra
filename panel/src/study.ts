import {z} from "zod/v4";
import {defineComponent, type Component} from "../vendor/threejs-lang.mjs";
import {el, text} from "./cards.ts";
import {rainbowArt, stageArt} from "./stageArt.ts";
import {actionIcon} from "./icons.ts";

interface StudyView extends Record<string,unknown> { root:HTMLElement; signature:string }
function create(): StudyView {
  return {root:el("section","fv-tile study"), signature:""};
}
const shared = {create, dispose() {}, node:(view:StudyView)=>view.root};
function control(parent:HTMLElement,label:string,action:()=>void) {
  const button=el("button","study-action",parent,label);
  button.type="button";
  button.onclick=action;
  return button;
}
const LanguageSample = defineComponent<StudyView>({
  name:"LanguageSample", description:"A language and its writing system",
  props:z.object({sample:z.string(),language:z.string(),script:z.string(),locale:z.string()}),
  component:{...shared,kind:"html",update(view,p){
    const signature=JSON.stringify(p);
    if (view.signature===signature) return;
    view.signature=signature;
    const {root}=view;
    root.replaceChildren();
    const sample=el("div","study-source script-sample",root,text(p.sample));
    sample.dir="auto";
    if (/^[a-z]{2}-IN$/i.test(text(p.locale))) sample.lang=text(p.locale);
    const result=el("div","script-result",root);
    result.id="writing-"+(++instance);
    el("div","study-title",result,text(p.language));
    el("div","study-detail",result,text(p.script)+" script");
    const toggle=control(root,"Hide answer",()=>{
      const showing=toggle.getAttribute("aria-expanded")==="true";
      result.style.visibility=showing?"hidden":"visible";
      toggle.textContent=showing?"Show answer":"Hide answer";
      toggle.setAttribute("aria-expanded",String(!showing));
    });
    toggle.classList.add("script-toggle");
    toggle.setAttribute("aria-controls",result.id);
    toggle.setAttribute("aria-expanded","true");
  }},
});

const Phrase = defineComponent<StudyView>({
  name:"Phrase", description:"A source phrase and its spoken translation",
  props:z.object({source:z.string(),translation:z.string(),language:z.string(),locale:z.string()}),
  component:{...shared,kind:"html",update(view,p){
    const {root}=view;
    const signature=JSON.stringify(p);
    if (view.signature===signature) return;
    view.signature=signature;
    root.replaceChildren();
    el("div","study-source",root,text(p.source)).dir="auto";
    const region=el("div","study-translation",root);
    el("div","study-kicker",region,text(p.language));
    const slot=el("div","study-slot",region);
    const answer=el("div","study-title",slot,text(p.translation));
    answer.dir="auto";
    if (/^[a-z]{2,3}(-[a-z]{2,4})?(-IN)?$/i.test(text(p.locale))) answer.lang=text(p.locale);
    answer.id="phrase-"+(++instance);
    const hint=el("div","study-hint",slot,"Try saying it from memory");
    hint.hidden=true;
    const practice=control(region,"Hide translation",()=>{
      hint.hidden=!hint.hidden;
      answer.style.visibility=hint.hidden?"visible":"hidden";
      practice.textContent=hint.hidden?"Hide translation":"Reveal translation";
      practice.setAttribute("aria-expanded",String(hint.hidden));
    });
    practice.setAttribute("aria-controls",answer.id);
    practice.setAttribute("aria-expanded","true");
  }},
});

const Pathway=defineComponent<StudyView>({
  name:"Pathway",description:"Read a process from first step to result",
  props:z.object({title:z.string(),stages:z.array(z.object({name:z.string(),detail:z.string(),icon:z.string().nullish()}))}),
  component:{...shared,kind:"html",update(view,p){
    const {root}=view;
    const signature=JSON.stringify(p);
    if(view.signature===signature) return;
    view.signature=signature;
    root.replaceChildren();
    el("div","study-title",root,text(p.title));
    if(!Array.isArray(p.stages)) return;
    const stages=p.stages.slice(0,6).filter(stage=>stage?.name || stage?.detail);
    // A model may describe refraction as “light bends” or name the step
    // “Sunlight enters”. Match the subject and optical evidence across the card.
    const subject=[text(p.title), ...stages.flatMap(s=>[text(s.name),text(s.detail)])].join(" ");
    if (/rainbow|इंद्रधनुष|इन्द्रधनुष/i.test(subject) &&
        /refract|dispers|sunlight|raindrop|water drop|light bends|reflect|अपवर्तन|विक्षेपण|प्रकाश|बूंद|बूँद|रोशनी/i.test(subject)) {
      el("div","study-rays",root).append(rainbowArt());
    }
    const list=el("ol","study-path",root);
    const steps: HTMLButtonElement[]=[];
    function expand(button:HTMLButtonElement, open:boolean) {
      (button.nextElementSibling as HTMLElement).hidden=!open;
      button.setAttribute("aria-expanded",String(open));
    }
    for (const [i,stage] of stages.entries()) {
      const item=el("li","",list);
      const button=el("button","study-step",item);
      button.type="button";
      const thumb=el("span","study-symbol",button);
      thumb.append(stageArt(text(stage.name),text(stage.icon)) ?? String(i+1));
      el("strong","",button,text(stage.name) || text(stage.detail));
      if (!stage.name || !stage.detail) {
        button.replaceWith(...button.childNodes);
        item.classList.add("study-sentence");
        continue;
      }
      const chevron=actionIcon("chevron",16);
      button.append(chevron);
      const detail=el("div","study-detail",item,text(stage.detail));
      detail.id="stage-detail-"+(++instance);
      button.setAttribute("aria-controls",detail.id);
      button.setAttribute("aria-expanded","true");
      steps.push(button);
      button.onclick=()=>{
        if (current<0) expand(button,!!detail.hidden);
        else focusStep(steps.indexOf(button));
      };
    }
    let current=-1;
    if(steps.length<2) return;
    const hindi=/[ऀ-ॿ]/.test(text(p.title));
    const footer=el("div","study-footer",root);
    const toggle=control(footer,"",()=>focusStep(current<0?0:-1));
    const status=el("span","study-count",footer);
    status.setAttribute("aria-live","polite");
    const next=control(footer,"Next",()=>{
      focusStep(current+1===steps.length?-1:current+1);
      if(current<0) toggle.focus();
    });
    function focusStep(index:number) {
      current=index;
      steps.forEach((button,i)=>expand(button,index<0 || i===index));
      toggle.textContent=index<0?(hindi?"एक-एक चरण":"Step through"):(hindi?"सभी दिखाएँ":"Show all");
      status.textContent=index<0?"":(index+1)+" / "+steps.length;
      next.hidden=index<0;
      toggle.classList.toggle("secondary",index>=0);
      if(index>=0) {
        next.textContent=index===steps.length-1?(hindi?"समाप्त":"Finish"):(hindi?"आगे":"Next");
        next.append(actionIcon("arrow",14));
      }
    }
    focusStep(-1);
  }},
});

// Local artwork only. No HTML, URLs, paths or styles are supplied by the model.
const terrain = `<svg viewBox="0 0 420 176" xmlns="http://www.w3.org/2000/svg" aria-hidden="true">
<defs>
 <linearGradient id="sky" x2="0" y2="1"><stop stop-color="#255081"/><stop offset="1" stop-color="#a9e3eb"/></linearGradient>
 <linearGradient id="ocean" x2=".2" y2="1"><stop stop-color="#39cfdb"/><stop offset="1" stop-color="#1074aa"/></linearGradient>
 <radialGradient id="sun"><stop stop-color="#fffdcb"/><stop offset="1" stop-color="#ffb258"/></radialGradient>
</defs>
<path fill="url(#sky)" d="M0 0H420V176H0Z"/>
<circle cx="48" cy="38" r="38" fill="#ffd187" opacity=".15"/><circle cx="48" cy="38" r="26" fill="#ffd187" opacity=".2"/><circle cx="48" cy="38" r="19" fill="url(#sun)"/>
<path d="M0 110L52 89 96 115 140 89 182 106 240 60 332 123 420 74V176H0Z" fill="#5585a0"/>
<path d="M148 135L248 70 282 88 334 50 420 123V176H148Z" fill="#386580"/>
<path d="M282 88L334 50 420 123 364 104 343 88 334 114Z" fill="#224765"/>
<path d="M292 81L334 50 372 83 344 72 337 81 325 68 313 79 315 71Z" fill="#e0f7fa"/>
<path d="M113 121Q167 90 269 116Q355 135 420 90V176H113Z" fill="#439983"/>
<path d="M154 143Q208 105 275 134T420 107V176H154Z" fill="#19675f"/>
<path d="M0 122Q108 115 179 128T213 176H0Z" fill="url(#ocean)"/>
<path d="M322 103Q284 118 312 126T259 147Q236 148 215 166L177 155Q222 140 258 141T299 130Q278 116 322 103" fill="#8ee3ee"/>
<path d="M28 144h65m-32 9h44m-70-20h19m68 12h24m-14 12h28" stroke="#acffff" stroke-linecap="round" opacity=".7" stroke-width="2"/>
<g fill="#0f4c49"><path d="M390 92l-15 38h10v13h10v-13h10zM361 113l-11 29h8v9h6v-9h8zM218 94l-10 27h7v8h6v-8h7Z"/></g>
<path d="M120 53a15 15 0 0 1 16-16 22 22 0 0 1 42-5 14 14 0 0 1 18 21Z" fill="#e7f7ff"/>
<path d="M222 47a15 15 0 0 1 17-16 25 25 0 0 1 47 1 16 16 0 0 1 24 15Z" fill="#d3edf9"/>
<g fill="none" stroke="#fff" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round">
 <path d="M74 109Q64 60 116 49m-11-5 11 5-7 10M183 25q16-10 40-2m-7-8 7 8-10 4M285 59l-3 36m-8-10 8 10 8-10M276 155l-45 9m8-9-8 9 11 5"/>
 <path class="study-rain" stroke="#b7fafa" stroke-dasharray="4 6" d="M246 55l-6 28m18-28-8 37m19-37-5 26m34-26-4 19"/>
</g>
</svg>`;
const en = {
 title:"The water cycle", stages:["Evaporation","Condensation","Precipitation","Collection"],
 notes:["The Sun warms liquid water. Some escapes into the air as invisible water vapour.",
 "As moist air cools, vapour becomes tiny droplets or ice crystals. Together they form clouds.",
 "Droplets or ice crystals grow heavy enough to fall as rain, snow or hail.",
 "Water gathers in lakes and oceans, flows into rivers or seeps underground. It can evaporate again."],
 question:"Which stage forms clouds?",yes:"Correct. Cooling turns water vapour into droplets.",no:"Try again. Look for the stage where vapour cools.",
};
const hi = {
 title:"जल चक्र", stages:["वाष्पीकरण","संघनन","वर्षण","संग्रहण"],
 notes:["सूरज की गर्मी से पानी भाप बनकर हवा में उठता है।","नम हवा ठंडी होती है। भाप की छोटी बूँदें या बर्फ के कण मिलकर बादल बनाते हैं।","बूँदें या बर्फ के कण भारी होकर बारिश, बर्फ या ओलों के रूप में गिरते हैं।","पानी नदी, झील और समुद्र में इकट्ठा होता है या ज़मीन में रिसता है। फिर यह भाप बन सकता है।"],
 question:"बादल किस चरण में बनते हैं?",yes:"सही जवाब। भाप ठंडी होकर बूँदें बनाती है।",no:"फिर कोशिश करें। भाप किस चरण में ठंडी होती है?",
};

const RainCycle=defineComponent<StudyView>({
  name:"RainCycle",description:"Explore the water cycle and check your understanding",
  props:z.object({locale:z.string()}),
  component:{...shared,kind:"html",update(view,p){
    const {root}=view;
    const lang=/^hi(?:-IN)?$/i.test(text(p.locale))?"hi":"en";
    if(view.signature===lang) return;
    view.signature=lang;
    root.replaceChildren();
    root.lang=lang;
    const copy=lang==="hi"?hi:en;
    el("div","study-title",root,copy.title);
    const status=el("div","study-kicker",root);
    const question=el("div","study-question",root);
    question.setAttribute("aria-live","polite");
    const image=el("div","study-terrain",root);
    const art=new DOMParser().parseFromString(terrain,"image/svg+xml").documentElement;
    // Multiple panels can coexist in one page. Paint servers belong to this one.
    const prefix="rain"+(++instance)+"-";
    for(const stop of art.querySelectorAll("[id]")) stop.id=prefix+stop.id;
    for(const shape of art.querySelectorAll('[fill^="url"]')) shape.setAttribute("fill",shape.getAttribute("fill")!.replace("#","#"+prefix));
    image.append(art);
    const markers=[[22,53],[48,29],[77,35],[45,82]].map(([x,y],i)=>{
      const marker=el("button","study-marker",image,String(i+1));
      marker.type="button";
      marker.setAttribute("aria-label",copy.stages[i]!);
      marker.title=copy.stages[i]!;
      marker.onclick=()=>select(i);
      marker.style.left=x+"%"; marker.style.top=y+"%";
      return marker;
    });
    const choices=el("div","study-choices",root);
    const note=el("div","study-detail study-note",root);
    note.setAttribute("aria-live","polite");
    const footer=el("div","study-footer",root);
    const quiz=el("button","study-quiz",footer);
    quiz.type="button";
    const questions=lang==="hi"?[
      copy.question,"पानी किस चरण में भाप बनता है?","पानी किस चरण में झीलों और समुद्रों में जमा होता है?","बारिश या बर्फ किस चरण में गिरती है?",
    ]:[copy.question,"When does water become vapour?","When does water gather in lakes and oceans?","When does rain or snow fall?"];
    const answers=[1,0,3,2];
    let testing=false, lesson=0, round=0, solved=false;
    const advance=control(footer,"",()=>{
      if (!testing) select((lesson+1)%4);
      else if (++round===questions.length) {testing=false;mode();}
      else {select(-1);buttons[0]!.focus();}
    });
    function select(index:number){
      if(testing && solved && index>=0) return;
      if(!testing) lesson=index;
      solved=testing && index===answers[round];
      status.hidden=question.hidden=!testing;
      status.textContent=testing?(lang==="hi"?"सवाल ":"Question ")+(round+1)+" / "+questions.length:"";
      question.textContent=testing?questions[round]!:"";
      advance.hidden=testing && !solved;
      advance.textContent=testing?(round===questions.length-1?(lang==="hi"?"समाप्त":"Finish"):(lang==="hi"?"अगला सवाल":"Next question")):
        (lesson===3?(lang==="hi"?"फिर से":"Start over"):(lang==="hi"?"अगला चरण":"Next stage"));
      advance.append(actionIcon("arrow",14));
      buttons.forEach((button,i)=>{
        button.setAttribute("aria-pressed",String(i===index));
        markers[i]!.classList.toggle("current",i===index);
        markers[i]!.setAttribute("aria-pressed",String(i===index));
      });
      for (const button of [...buttons,...markers]) button.setAttribute("aria-disabled",String(solved));
      if(!testing) note.textContent=copy.notes[index]!;
      else if(index<0) note.textContent=lang==="hi"?"चित्र में अंक या नीचे चरण चुनें।":"Choose a number on the diagram or a stage below.";
      else if(solved) note.textContent=round===0?copy.yes:(lang==="hi"?"सही जवाब। ":"Correct. ")+copy.notes[index]!;
      else note.textContent=round===0?copy.no:(lang==="hi"?"फिर कोशिश करें। ":"Try again. ")+copy.notes[index]!;
      note.classList.toggle("correct",solved);
      if(solved) note.prepend(actionIcon("check"));
    }
    const buttons=copy.stages.map((stage,i)=>{
      const button=el("button","",choices,stage);
      button.type="button";
      button.onclick=()=>select(i);
      return button;
    });
    function mode(){
      quiz.textContent=testing?(lang==="hi"?"पाठ पर लौटें":"Back to lesson"):(lang==="hi"?"खुद को परखें":"Test yourself");
      quiz.classList.toggle("return",testing);
      if (testing) quiz.prepend(actionIcon("arrow"));
      round=0;
      select(testing?-1:lesson);
    }
    quiz.onclick=()=>{
      testing=!testing;
      mode();
      if(testing) buttons[0]!.focus();
    };
    mode();
  }},
});
let instance=0;
export const studyComponents:Component[]=[Pathway,Phrase,LanguageSample,RainCycle];
