// Run from the project root. Uses paid Sarvam requests, synthetic audio and isolated history.
// No microphone, screen, private prompts, response text or audio written to the report.
import {Pacer} from "../panel/src/pacer.ts";
import {spawn} from "node:child_process";
import {createInterface} from "node:readline";
import {mkdtempSync, readFileSync, rmSync} from "node:fs";
import {parseEnv} from "node:util";
import {resolve} from "node:path";
import {tmpdir} from "node:os";
import {setTimeout as wait} from "node:timers/promises";
import {createSarvamVoice} from "../helper/src/speech/sarvamVoice.ts";
const envFile=resolve(".env");
const key=parseEnv(readFileSync(envFile,"utf8")).SARVAM_API_KEY;
if (!key) throw Error("Missing local Sarvam configuration");
const voice=createSarvamVoice({key,voiceId:"ishita"});
const cases=[
 ["fact","What is the capital of Japan?"],
 ["table","Show a table comparing apples and oranges by taste and texture."],
 ["fact","What is the tallest mountain in the world?"],
 ["3d","Draw a three D water molecule with labelled atoms."],
 ["fact","What is the capital of France?"],
 ["table","Show a table comparing tea and coffee by taste and color."],
 ["motor","Draw a three D electric motor."],
 ["generated","Draw a three D bicycle gear assembly."],
];
const dir=mkdtempSync(tmpdir()+"/mitra-time-");
const env={...process.env,MITRA_ENV_FILE:envFile};
for(const part of ["JOBS","HISTORY","MEMORY"])env["MITRA_"+part+"_DIR"]=dir+"/"+part;
const entry=process.argv.includes("--app") ? "build/Mitra.app/Contents/Resources/helper/src/main.mjs" : "helper/src/main.ts";
const child=spawn(process.execPath,[entry],{env,stdio:"pipe"});
let row, start, finish, bytes, pacer;
const elapsed=()=>Math.round(performance.now()-start);
const send=(type,extra={})=>child.stdin.write(JSON.stringify({type,turnId:row.id,...extra})+"\n");
createInterface({input:child.stderr}).on("line",line=>{
 const match=/^helper: (first_text|answer_audio) (\d+) ms/.exec(line);
 if(match&&row)row[match[1]]=Number(match[2])+120;
 if(row&&line.includes("Mac's voice took over"))row.fallback=true;
});
createInterface({input:child.stdout}).on("line",line=>{
 const msg=JSON.parse(line);
 if(!row||msg.turnId!==row.id)return;
 const t=elapsed();
 if(msg.type==="turn.transcribed")row.stt=t;
 if(msg.type==="turn.speech"){
   row.audio??=t;
   bytes+=Buffer.byteLength(msg.pcm,"base64");
   if(bytes>=7200)row.playable??=t;
 }
 if(msg.type==="turn.speechEnd"&&bytes)row.playable??=t;
 if(msg.type==="turn.drawing"){
   row.draw??=t;
   if(msg.code.includes("Label("))row.labels=true;
   if(msg.code.includes("paint:#"))row.paint=true;
   pacer.draw(msg.line,msg.code);
   if(pacer.preview()) row.preview=t;
   row.parts??=[];
   row.parts.push(msg.code.match(/=\s*(\w+)/)?.[1]??"other");
   if(/=\s*Table\s*\(/.test(msg.code))row.table??=t;
 }
 if(["turn.done","turn.failed","turn.empty"].includes(msg.type)){
   row.status=msg.type;row.done=t;finish();
 }
});
try{
 for(const [index,[kind,text]] of cases.entries()){
   const parts=[];
   for await(const chunk of voice.speak(text,AbortSignal.timeout(15000)))parts.push(Buffer.from(chunk));
   const pcm=Buffer.concat(parts);
   const down=Buffer.alloc(Math.floor(pcm.length/6)*4);
   for(let i=0;i<down.length/2;i++)down.writeInt16LE(pcm.readInt16LE(Math.floor(i*1.5)*2),2*i);
   pacer=new Pacer(()=>{});
   row={id:"bench"+index,kind};bytes=0;
   const done=new Promise(r=>finish=r);
   send("session.reset");send("turn.start");
   for(let i=0;i<down.length;i+=3200){
     const piece=down.subarray(i,i+3200);
     send("turn.audio",{pcm:piece.toString("base64")});await wait(piece.length/32);
   }
   start=performance.now();await wait(120);send("turn.end");send("turn.screen",{status:"off",images:[]});
   const timer=setTimeout(finish,35000);
   await done;clearTimeout(timer);
   console.log(JSON.stringify(row));
   if(!row.status)break;
 }
}finally{child.kill();rmSync(dir,{recursive:true,force:true})}
