import { control } from "./elements.ts";
import { showWaterCycle } from "./waterCycle.ts";
import {z} from "zod/v4";
import {defineComponent, type Component} from "../vendor/threejs-lang.mjs";
import {el, text} from "./cards.ts";
import {rainbowArt, stageArt, processArt} from "./stageArt.ts";
import {actionIcon} from "./icons.ts";

interface StudyView extends Record<string,unknown> { root:HTMLElement; signature:string }
function create(): StudyView {
  return {root:el("section","fv-tile study"), signature:""};
}
const shared = {create, dispose() {}, node:(view:StudyView)=>view.root};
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
    else {
      const scene=processArt(subject);
      if(scene) el("div","study-scene",root).append(scene);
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
      item.style.setProperty("--stage-index",String(i));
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
      steps.forEach((button,i)=>{
        expand(button,index<0 || i===index);
        button.parentElement?.classList.toggle("current-step",index===i);
        if(i===index) button.setAttribute("aria-current","step");
        else button.removeAttribute("aria-current");
      });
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

const RainCycle=defineComponent<StudyView>({
  name:"RainCycle",description:"Explore the water cycle and check your understanding",
  props:z.object({locale:z.string()}),
  component:{...shared,kind:"html",update(view,p){
    const {root}=view;
    const lang=/^hi(?:-IN)?$/i.test(text(p.locale))?"hi":"en";
    if(view.signature===lang) return;
    view.signature=lang;
    showWaterCycle(root,lang);
  }},
});
let instance=0;
export const studyComponents:Component[]=[Pathway,Phrase,LanguageSample,RainCycle];
