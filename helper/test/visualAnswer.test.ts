import {expect,it,vi} from "vitest";
import {createVisualAssist,needsLayout,translationRequest} from "../src/models/visualAnswer.ts";

const signal=new AbortController().signal;
it("routes only standalone explicit translations and visual requests",()=>{
  expect(translationRequest('Translate “Good morning” into Hindi.')).toEqual({input:"Good morning",code:"hi-IN",language:"Hindi"});
  expect(translationRequest("How do you say thank you in Tamil?")?.code).toBe("ta-IN");
  expect(translationRequest("Translate this into Hindi")).toBeUndefined();
  expect(translationRequest("Translate that into Klingon")).toBeUndefined();
  expect(needsLayout("Explain visually how sunlight creates rainbows")).toBe(true);
  for(const q of ["show me how to use my clipboard","draw a 3D model","explain how this works","Explain my screen","Hi!"]) expect(needsLayout(q)).toBe(false);
});
it("sends only a quoted phrase to Mayura, never a complete instruction or screen",async()=>{
  const send=vi.fn(async (_url:unknown,options?:RequestInit)=>Response.json({translated_text:" नमस्कार! "}));
  const result=await createVisualAssist(()=>"fixture",send)("Translate hello to Marathi",signal);
  expect(send.mock.calls[0]?.[0]).toBe("https://api.sarvam.ai/translate");
  expect(JSON.parse(String(send.mock.calls[0]?.[1]?.body))).toEqual({input:"hello",source_language_code:"auto",target_language_code:"mr-IN",model:"mayura:v1"});
  expect(result?.kind==="translation" && result.speech).toEqual(["नमस्कार!"]);
});
it("selects only a known, high probability layout from Prism",async()=>{
  const q="Explain visually how a bicycle works";
  for(const [choice,score,accepted] of [["spatial",.96,true],["spatial",.7,false],["other",1,false],["unexpected",1,false]] as const){
    const send=vi.fn(async()=>Response.json({answers:{layout:{type:"choice",choice,probabilities:{[choice]:score}}}}));
    const result=await createVisualAssist(()=>"fixture",send)(q,signal);
    expect(result?.kind==="layout").toBe(accepted);
  }
});
it("falls back when offline, aborted, throttled, or returned invalid data",async()=>{
  const q="Explain visually how a bicycle works";
  const send=vi.fn(async()=>new Response(null,{status:429}));
  expect(await createVisualAssist(()=>undefined,send)(q,signal)).toBeUndefined();
  expect(await createVisualAssist(()=>"fixture",send)(q,AbortSignal.abort())).toBeUndefined();
  expect(send).not.toHaveBeenCalled();
  for (const request of [send,async()=>Response.json({}),async()=>{throw new Error("unavailable")}]) {
    expect(await createVisualAssist(()=>"fixture",request)(q,signal)).toBeUndefined();
  }
});

it.each([
  ["en-IN","Latn","English"],["hi-IN","Deva","Hindi"],["mr-IN","Deva","Marathi"],
  ["te-IN","Telu","Telugu"],["ta-IN","Taml","Tamil"],["bn-IN","Beng","Bengali"],
  ["gu-IN","Gujr","Gujarati"],["ml-IN","Mlym","Malayalam"],["kn-IN","Knda","Kannada"],
  ["od-IN","Orya","Odia"],["pa-IN","Guru","Punjabi"]
])("turns %s into a language and script card",async(language_code,script_code,name)=>{
  const send=vi.fn(async(_url:unknown,options?:RequestInit)=>Response.json({language_code,script_code}));
  const answer=await createVisualAssist(()=>"fixture",send)("What language is this: “A sample”",signal);
  expect(send.mock.calls[0]?.[0]).toBe("https://api.sarvam.ai/text-lid");
  expect(JSON.parse(String(send.mock.calls[0]?.[1]?.body))).toEqual({input:"A sample"});
  expect(answer?.kind==="language" && answer.lines[1]).toContain(name);
});

it("avoids guessing missing language or script and ignores contextual commands",async()=>{
  const send=vi.fn(async()=>Response.json({language_code:null,script_code:"Deva"}));
  const identify=createVisualAssist(()=>"fixture",send);
  for(const q of ["What language is this?", "Identify the language of my clipboard", "What language is this on my screen?", "Detect language: https://example.org"]) {
    expect(await identify(q,signal)).toBeUndefined();
  }
  expect(send).not.toHaveBeenCalled();
  expect(await identify("Detect language: नमस्कार",signal)).toBeUndefined();
  expect(send).toHaveBeenCalledTimes(1);
});
